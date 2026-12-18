package mysqlrepo

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/hall"
)

type Repository struct {
	db *sql.DB
}

func New(db *sql.DB) *Repository {
	return &Repository{db: db}
}

func (r *Repository) ListPublicHabits(ctx context.Context, viewerUserID uint64, day, category, query, sort string, joinedOnly bool) ([]hall.PublicHabitSummary, error) {
	var where []string
	var args []any
	where = append(where, "ph.deleted_at IS NULL", "ph.visibility = 'public'")
	if category != "" {
		where = append(where, "ph.category = ?")
		args = append(args, category)
	}
	if query != "" {
		like := "%" + query + "%"
		where = append(where, "(ph.title LIKE ? OR ph.note LIKE ?)")
		args = append(args, like, like)
	}
	if joinedOnly {
		where = append(where, "EXISTS (SELECT 1 FROM public_habit_members pm WHERE pm.habit_id = ph.id AND pm.user_id = ?)")
		args = append(args, viewerUserID)
	}
	orderBy := "checked_in_today_count DESC, member_count DESC, ph.created_at DESC"
	switch sort {
	case "members":
		orderBy = "member_count DESC, checked_in_today_count DESC, ph.created_at DESC"
	case "newest":
		orderBy = "ph.created_at DESC, member_count DESC"
	}
	return r.querySummaries(ctx, viewerUserID, day, strings.Join(where, " AND "), args, orderBy)
}

func (r *Repository) ListMyHabits(ctx context.Context, userID uint64, day string) ([]hall.PublicHabitSummary, error) {
	where := "ph.deleted_at IS NULL AND EXISTS (SELECT 1 FROM public_habit_members pm WHERE pm.habit_id = ph.id AND pm.user_id = ?)"
	return r.querySummaries(ctx, userID, day, where, []any{userID}, "my_checked_today ASC, ph.created_at DESC")
}

func (r *Repository) querySummaries(ctx context.Context, viewerUserID uint64, day, whereClause string, whereArgs []any, orderBy string) ([]hall.PublicHabitSummary, error) {
	sqlText := fmt.Sprintf(`
SELECT
  ph.id, ph.title, ph.note, ph.category, ph.color, ph.visibility, ph.max_members,
  ph.owner_user_id, u.username, COALESCE(u.nickname, ''),
  (SELECT COUNT(*) FROM public_habit_members m WHERE m.habit_id = ph.id) AS member_count,
  (SELECT COUNT(*) FROM public_habit_checkins c WHERE c.habit_id = ph.id AND c.day = ?) AS checked_in_today_count,
  (SELECT COUNT(*) FROM public_habit_checkins c WHERE c.habit_id = ph.id) AS total_checkins,
  COALESCE((SELECT m.role FROM public_habit_members m WHERE m.habit_id = ph.id AND m.user_id = ? LIMIT 1), '') AS my_role,
  EXISTS(SELECT 1 FROM public_habit_checkins c WHERE c.habit_id = ph.id AND c.user_id = ? AND c.day = ?) AS my_checked_today,
  (SELECT COUNT(*) FROM public_habit_checkins c WHERE c.habit_id = ph.id AND c.user_id = ?) AS my_total_days,
  ph.created_at, ph.updated_at
FROM public_habits ph
JOIN users u ON u.id = ph.owner_user_id
WHERE %s
ORDER BY %s
LIMIT 100`, whereClause, orderBy)

	args := make([]any, 0, 5+len(whereArgs))
	args = append(args, day, viewerUserID, viewerUserID, day, viewerUserID)
	args = append(args, whereArgs...)

	rows, err := r.db.QueryContext(ctx, sqlText, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var list []hall.PublicHabitSummary
	for rows.Next() {
		var item hall.PublicHabitSummary
		var myRole string
		var myChecked int
		if err := rows.Scan(
			&item.ID, &item.Title, &item.Note, &item.Category, &item.Color, &item.Visibility, &item.MaxMembers,
			&item.OwnerUserID, &item.OwnerUsername, &item.OwnerNickname,
			&item.MemberCount, &item.CheckedInTodayCount, &item.TotalCheckins,
			&myRole, &myChecked, &item.MyTotalDays,
			&item.CreatedAt, &item.UpdatedAt,
		); err != nil {
			return nil, err
		}
		item.Joined = myRole != ""
		item.MyRole = myRole
		item.CheckedInToday = myChecked > 0
		list = append(list, item)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return list, nil
}

func (r *Repository) GetHabitDetail(ctx context.Context, viewerUserID uint64, habitID, day string) (hall.PublicHabitDetail, error) {
	items, err := r.querySummaries(ctx, viewerUserID, day, "ph.deleted_at IS NULL AND ph.id = ?", []any{habitID}, "ph.created_at DESC")
	if err != nil {
		return hall.PublicHabitDetail{}, err
	}
	if len(items) == 0 {
		return hall.PublicHabitDetail{}, hall.ErrNotFound
	}
	summary := items[0]
	if summary.Visibility != "public" && !summary.Joined {
		return hall.PublicHabitDetail{}, hall.ErrNotFound
	}

	participants := []hall.TodayParticipant{}
	pRows, err := r.db.QueryContext(ctx, `
SELECT
  c.user_id, u.username, COALESCE(u.nickname, ''), c.created_at,
  (SELECT COUNT(*) FROM public_habit_echoes e WHERE e.habit_id = c.habit_id AND e.target_user_id = c.user_id AND e.day = c.day) AS echo_count,
  EXISTS(SELECT 1 FROM public_habit_echoes e WHERE e.habit_id = c.habit_id AND e.target_user_id = c.user_id AND e.day = c.day AND e.from_user_id = ?) AS echoed_by_me
FROM public_habit_checkins c
JOIN users u ON u.id = c.user_id
WHERE c.habit_id = ? AND c.day = ?
ORDER BY c.created_at DESC
LIMIT 60`, viewerUserID, habitID, day)
	if err != nil {
		return hall.PublicHabitDetail{}, err
	}
	defer pRows.Close()
	for pRows.Next() {
		var p hall.TodayParticipant
		var echoed int
		if err := pRows.Scan(&p.UserID, &p.Username, &p.Nickname, &p.CheckedAt, &p.EchoCount, &echoed); err != nil {
			return hall.PublicHabitDetail{}, err
		}
		p.EchoedByMe = echoed > 0
		participants = append(participants, p)
	}
	if err := pRows.Err(); err != nil {
		return hall.PublicHabitDetail{}, err
	}

	recent := []string{}
	if summary.Joined && viewerUserID > 0 {
		cRows, err := r.db.QueryContext(ctx, `
SELECT DATE_FORMAT(day, '%Y-%m-%d')
FROM public_habit_checkins
WHERE habit_id = ? AND user_id = ?
ORDER BY day DESC
LIMIT 28`, habitID, viewerUserID)
		if err != nil {
			return hall.PublicHabitDetail{}, err
		}
		defer cRows.Close()
		for cRows.Next() {
			var d string
			if err := cRows.Scan(&d); err != nil {
				return hall.PublicHabitDetail{}, err
			}
			recent = append(recent, d)
		}
		if err := cRows.Err(); err != nil {
			return hall.PublicHabitDetail{}, err
		}
	}

	return hall.PublicHabitDetail{
		Habit:             summary,
		Day:               day,
		TodayParticipants: participants,
		MyRecentCheckins:  recent,
	}, nil
}

func (r *Repository) CreateHabit(ctx context.Context, ownerUserID uint64, id, title, note, category, color, visibility string, maxMembers int) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	var joinedCount int
	if err := tx.QueryRowContext(ctx, `
SELECT COUNT(*)
FROM public_habit_members m
JOIN public_habits ph ON ph.id = m.habit_id
WHERE m.user_id = ? AND ph.deleted_at IS NULL`, ownerUserID).Scan(&joinedCount); err != nil {
		return err
	}
	if joinedCount >= hall.MaxJoinedPublicHabits {
		return hall.ErrJoinedLimit
	}

	now := time.Now().UTC()
	if _, err := tx.ExecContext(ctx, `
INSERT INTO public_habits (id, title, note, category, color, visibility, max_members, owner_user_id, created_at, updated_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, title, note, category, color, visibility, maxMembers, ownerUserID, now, now); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `
INSERT INTO public_habit_members (habit_id, user_id, role, joined_at)
VALUES (?, ?, 'owner', ?)`, id, ownerUserID, now); err != nil {
		return err
	}
	return tx.Commit()
}

func (r *Repository) UpdateHabit(ctx context.Context, ownerUserID uint64, habitID string, title, note, category, color, visibility *string, maxMembers *int) error {
	var dbOwner uint64
	err := r.db.QueryRowContext(ctx, `SELECT owner_user_id FROM public_habits WHERE id = ? AND deleted_at IS NULL`, habitID).Scan(&dbOwner)
	if errors.Is(err, sql.ErrNoRows) {
		return hall.ErrNotFound
	}
	if err != nil {
		return err
	}
	if dbOwner != ownerUserID {
		return hall.ErrForbidden
	}

	var sets []string
	var args []any
	if title != nil {
		sets = append(sets, "title = ?")
		args = append(args, *title)
	}
	if note != nil {
		sets = append(sets, "note = ?")
		args = append(args, *note)
	}
	if category != nil {
		sets = append(sets, "category = ?")
		args = append(args, *category)
	}
	if color != nil {
		sets = append(sets, "color = ?")
		args = append(args, *color)
	}
	if visibility != nil {
		sets = append(sets, "visibility = ?")
		args = append(args, *visibility)
	}
	if maxMembers != nil {
		sets = append(sets, "max_members = ?")
		args = append(args, *maxMembers)
	}
	if len(sets) == 0 {
		return nil
	}
	sets = append(sets, "updated_at = ?")
	args = append(args, time.Now().UTC(), habitID)
	_, err = r.db.ExecContext(ctx, fmt.Sprintf("UPDATE public_habits SET %s WHERE id = ? AND deleted_at IS NULL", strings.Join(sets, ", ")), args...)
	return err
}

func (r *Repository) DeleteHabit(ctx context.Context, ownerUserID uint64, habitID string) error {
	var dbOwner uint64
	err := r.db.QueryRowContext(ctx, `SELECT owner_user_id FROM public_habits WHERE id = ? AND deleted_at IS NULL`, habitID).Scan(&dbOwner)
	if errors.Is(err, sql.ErrNoRows) {
		return hall.ErrNotFound
	}
	if err != nil {
		return err
	}
	if dbOwner != ownerUserID {
		return hall.ErrForbidden
	}
	_, err = r.db.ExecContext(ctx, `UPDATE public_habits SET deleted_at = ?, updated_at = ? WHERE id = ?`, time.Now().UTC(), time.Now().UTC(), habitID)
	return err
}

func (r *Repository) JoinHabit(ctx context.Context, userID uint64, habitID string) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	var vis string
	var maxMembers int
	err = tx.QueryRowContext(ctx, `SELECT visibility, max_members FROM public_habits WHERE id = ? AND deleted_at IS NULL FOR UPDATE`, habitID).Scan(&vis, &maxMembers)
	if errors.Is(err, sql.ErrNoRows) {
		return hall.ErrNotFound
	}
	if err != nil {
		return err
	}

	var already int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM public_habit_members WHERE habit_id = ? AND user_id = ?`, habitID, userID).Scan(&already); err != nil {
		return err
	}
	if already > 0 {
		return tx.Commit()
	}

	if vis != "public" {
		return hall.ErrForbidden
	}

	var joinedCount int
	if err := tx.QueryRowContext(ctx, `
SELECT COUNT(*)
FROM public_habit_members m
JOIN public_habits ph ON ph.id = m.habit_id
WHERE m.user_id = ? AND ph.deleted_at IS NULL`, userID).Scan(&joinedCount); err != nil {
		return err
	}
	if joinedCount >= hall.MaxJoinedPublicHabits {
		return hall.ErrJoinedLimit
	}

	if maxMembers > 0 {
		var memberCount int
		if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM public_habit_members WHERE habit_id = ?`, habitID).Scan(&memberCount); err != nil {
			return err
		}
		if memberCount >= maxMembers {
			return hall.ErrHabitFull
		}
	}

	if _, err := tx.ExecContext(ctx, `
INSERT INTO public_habit_members (habit_id, user_id, role, joined_at)
VALUES (?, ?, 'member', ?)`, habitID, userID, time.Now().UTC()); err != nil {
		return err
	}
	return tx.Commit()
}

func (r *Repository) LeaveHabit(ctx context.Context, userID uint64, habitID string) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	var role string
	err = tx.QueryRowContext(ctx, `
SELECT m.role
FROM public_habit_members m
JOIN public_habits ph ON ph.id = m.habit_id
WHERE m.habit_id = ? AND m.user_id = ? AND ph.deleted_at IS NULL`, habitID, userID).Scan(&role)
	if errors.Is(err, sql.ErrNoRows) {
		return hall.ErrNotFound
	}
	if err != nil {
		return err
	}
	if role == "owner" {
		return fmt.Errorf("%w: 发起人不能直接退出，可选择设为不公开或删除该打卡", hall.ErrConflict)
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM public_habit_members WHERE habit_id = ? AND user_id = ?`, habitID, userID); err != nil {
		return err
	}
	return tx.Commit()
}

func (r *Repository) CheckIn(ctx context.Context, userID uint64, habitID, day string) error {
	var joined int
	if err := r.db.QueryRowContext(ctx, `
SELECT COUNT(*)
FROM public_habit_members m
JOIN public_habits ph ON ph.id = m.habit_id
WHERE m.habit_id = ? AND m.user_id = ? AND ph.deleted_at IS NULL`, habitID, userID).Scan(&joined); err != nil {
		return err
	}
	if joined == 0 {
		return hall.ErrNotJoined
	}
	_, err := r.db.ExecContext(ctx, `
INSERT IGNORE INTO public_habit_checkins (habit_id, user_id, day, created_at)
VALUES (?, ?, ?, ?)`, habitID, userID, day, time.Now().UTC())
	return err
}

func (r *Repository) AddEcho(ctx context.Context, fromUserID uint64, habitID string, targetUserID uint64, day string) error {
	var joined int
	if err := r.db.QueryRowContext(ctx, `
SELECT COUNT(*)
FROM public_habit_members m
JOIN public_habits ph ON ph.id = m.habit_id
WHERE m.habit_id = ? AND m.user_id = ? AND ph.deleted_at IS NULL`, habitID, fromUserID).Scan(&joined); err != nil {
		return err
	}
	if joined == 0 {
		return hall.ErrNotJoined
	}
	var targetChecked int
	if err := r.db.QueryRowContext(ctx, `
SELECT COUNT(*) FROM public_habit_checkins
WHERE habit_id = ? AND user_id = ? AND day = ?`, habitID, targetUserID, day).Scan(&targetChecked); err != nil {
		return err
	}
	if targetChecked == 0 {
		return hall.ErrNotFound
	}
	_, err := r.db.ExecContext(ctx, `
INSERT IGNORE INTO public_habit_echoes (habit_id, target_user_id, day, from_user_id, created_at)
VALUES (?, ?, ?, ?, ?)`, habitID, targetUserID, day, fromUserID, time.Now().UTC())
	return err
}
