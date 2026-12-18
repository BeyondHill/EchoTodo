package mysqlrepo

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"sort"
	"strings"
	"time"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/journal"
)

type Repository struct {
	db *sql.DB
}

func New(db *sql.DB) *Repository {
	return &Repository{db: db}
}

func (r *Repository) ListFocusRecords(ctx context.Context, userID uint64, limit int) ([]journal.FocusRecord, error) {
	rows, err := r.db.QueryContext(ctx, `
SELECT id, mode, title, category, task_id, duration_ms, completed_at, activity_by_date
FROM (
  SELECT id, mode, title, category, task_id, duration_ms, completed_at, activity_by_date
  FROM user_focus_sessions
  WHERE user_id = ?
  ORDER BY completed_at DESC
  LIMIT ?
) recent
ORDER BY completed_at ASC`, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := []journal.FocusRecord{}
	for rows.Next() {
		var item journal.FocusRecord
		var taskID sql.NullString
		var byDateRaw sql.NullString
		if err := rows.Scan(
			&item.ID, &item.Mode, &item.Title, &item.Category,
			&taskID, &item.DurationMs, &item.CompletedAt, &byDateRaw,
		); err != nil {
			return nil, err
		}
		if taskID.Valid && taskID.String != "" {
			v := taskID.String
			item.TaskID = &v
		}
		if byDateRaw.Valid && strings.TrimSpace(byDateRaw.String) != "" && byDateRaw.String != "null" {
			var parsed map[string]int
			if err := json.Unmarshal([]byte(byDateRaw.String), &parsed); err == nil && len(parsed) > 0 {
				item.ActivityByDate = parsed
			}
		}
		out = append(out, item)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return out, nil
}

func (r *Repository) MergeFocusRecords(ctx context.Context, userID uint64, records []journal.FocusRecord) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	stmt, err := tx.PrepareContext(ctx, `
INSERT IGNORE INTO user_focus_sessions
  (user_id, id, mode, title, category, task_id, duration_ms, completed_at, activity_by_date)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`)
	if err != nil {
		return err
	}
	defer stmt.Close()

	for _, rec := range records {
		var taskID any
		if rec.TaskID != nil && *rec.TaskID != "" {
			taskID = *rec.TaskID
		}
		var byDateJSON any
		if len(rec.ActivityByDate) > 0 {
			b, err := json.Marshal(rec.ActivityByDate)
			if err != nil {
				return err
			}
			byDateJSON = string(b)
		}
		if _, err := stmt.ExecContext(
			ctx, userID, rec.ID, rec.Mode, rec.Title, rec.Category,
			taskID, rec.DurationMs, rec.CompletedAt.UTC(), byDateJSON,
		); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (r *Repository) ListReviewNotes(ctx context.Context, userID uint64) (map[string]string, error) {
	rows, err := r.db.QueryContext(ctx, `
SELECT DATE_FORMAT(day, '%Y-%m-%d'), note
FROM user_review_notes
WHERE user_id = ?
ORDER BY day DESC
LIMIT 400`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	notes := map[string]string{}
	for rows.Next() {
		var day, note string
		if err := rows.Scan(&day, &note); err != nil {
			return nil, err
		}
		if strings.TrimSpace(note) != "" {
			notes[day] = note
		}
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return notes, nil
}

func (r *Repository) SaveReviewNote(ctx context.Context, userID uint64, day, note string) error {
	if strings.TrimSpace(note) == "" {
		_, err := r.db.ExecContext(ctx, `DELETE FROM user_review_notes WHERE user_id = ? AND day = ?`, userID, day)
		return err
	}
	_, err := r.db.ExecContext(ctx, `
INSERT INTO user_review_notes (user_id, day, note)
VALUES (?, ?, ?)
ON DUPLICATE KEY UPDATE note = VALUES(note), updated_at = CURRENT_TIMESTAMP(3)`, userID, day, note)
	return err
}

func displayName(nick, user string) string {
	n := strings.TrimSpace(nick)
	if n != "" {
		return n
	}
	u := strings.TrimSpace(user)
	if u != "" {
		return "@" + u
	}
	return "伙伴"
}

func (r *Repository) ListEchoInbox(ctx context.Context, userID uint64, day string, limit int) (journal.EchoInbox, error) {
	items := []journal.EchoInboxItem{}
	todayCount := 0

	// 1. Hall echoes received by the current user.
	hallRows, err := r.db.QueryContext(ctx, `
SELECT
  e.habit_id, ph.title, DATE_FORMAT(e.day, '%Y-%m-%d'), e.from_user_id,
  u.username, COALESCE(u.nickname, ''), e.created_at
FROM public_habit_echoes e
JOIN public_habits ph ON ph.id = e.habit_id AND ph.deleted_at IS NULL
JOIN users u ON u.id = e.from_user_id
WHERE e.target_user_id = ? AND e.from_user_id <> ?
ORDER BY e.created_at DESC
LIMIT ?`, userID, userID, limit)
	if err != nil {
		return journal.EchoInbox{}, err
	}
	defer hallRows.Close()

	for hallRows.Next() {
		var habitID, title, echoDay, username, nickname string
		var fromID uint64
		var createdAt time.Time
		if err := hallRows.Scan(&habitID, &title, &echoDay, &fromID, &username, &nickname, &createdAt); err != nil {
			return journal.EchoInbox{}, err
		}
		actor := displayName(nickname, username)
		if echoDay == day {
			todayCount++
		}
		items = append(items, journal.EchoInboxItem{
			ID:        fmt.Sprintf("hall:%s:%s:%d", habitID, echoDay, fromID),
			Source:    "hall_echo",
			Title:     title,
			ActorName: actor,
			Message:   fmt.Sprintf("给你的「%s」打卡送来了一份回响 ✨", title),
			HabitID:   habitID,
			CreatedAt: createdAt.UTC(),
		})
	}
	if err := hallRows.Err(); err != nil {
		return journal.EchoInbox{}, err
	}

	// 2. Team events triggered by teammates in teams the user belongs to.
	teamRows, err := r.db.QueryContext(ctx, `
SELECT
  te.id, te.team_id, t.name, u.username, COALESCE(u.nickname, ''), te.message, te.created_at
FROM team_events te
JOIN team_members tm ON tm.team_id = te.team_id AND tm.user_id = ?
JOIN teams t ON t.id = te.team_id AND t.deleted_at IS NULL
JOIN users u ON u.id = te.actor_user_id
WHERE te.actor_user_id <> ?
ORDER BY te.created_at DESC
LIMIT ?`, userID, userID, limit)
	if err != nil {
		return journal.EchoInbox{}, err
	}
	defer teamRows.Close()

	for teamRows.Next() {
		var evID uint64
		var teamID, teamName, username, nickname, msg string
		var createdAt time.Time
		if err := teamRows.Scan(&evID, &teamID, &teamName, &username, &nickname, &msg, &createdAt); err != nil {
			return journal.EchoInbox{}, err
		}
		actor := displayName(nickname, username)
		if createdAt.UTC().Format("2006-01-02") == day {
			todayCount++
		}
		items = append(items, journal.EchoInboxItem{
			ID:        fmt.Sprintf("team:%d", evID),
			Source:    "team_event",
			Title:     teamName,
			ActorName: actor,
			Message:   msg,
			TeamID:    teamID,
			CreatedAt: createdAt.UTC(),
		})
	}
	if err := teamRows.Err(); err != nil {
		return journal.EchoInbox{}, err
	}

	sort.Slice(items, func(i, j int) bool {
		return items[i].CreatedAt.After(items[j].CreatedAt)
	})
	if len(items) > limit {
		items = items[:limit]
	}

	return journal.EchoInbox{
		TodayReceivedCount: todayCount,
		Items:              items,
	}, nil
}
