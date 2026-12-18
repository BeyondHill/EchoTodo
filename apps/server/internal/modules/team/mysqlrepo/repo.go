package mysqlrepo

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	mysqldriver "github.com/go-sql-driver/mysql"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/team"
)

type Repository struct {
	db *sql.DB
}

func New(db *sql.DB) *Repository {
	return &Repository{db: db}
}

type queryer interface {
	QueryContext(ctx context.Context, query string, args ...any) (*sql.Rows, error)
	QueryRowContext(ctx context.Context, query string, args ...any) *sql.Row
	ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error)
}

func isDuplicateKey(err error) bool {
	var me *mysqldriver.MySQLError
	return errors.As(err, &me) && me.Number == 1062
}

func (r *Repository) ListTeams(ctx context.Context, userID uint64, day string) ([]team.TeamSummary, error) {
	rows, err := r.db.QueryContext(ctx, `
		SELECT t.id, t.name, t.motto, t.invite_code, tm.role
		FROM team_members tm
		JOIN teams t ON t.id = tm.team_id
		WHERE tm.user_id = ? AND t.deleted_at IS NULL
		ORDER BY tm.joined_at ASC
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	list := []team.TeamSummary{}
	for rows.Next() {
		var s team.TeamSummary
		if err := rows.Scan(&s.ID, &s.Name, &s.Motto, &s.InviteCode, &s.MyRole); err != nil {
			return nil, err
		}
		list = append(list, s)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	for i := range list {
		if err := r.fillSummaryStats(ctx, r.db, &list[i], day); err != nil {
			return nil, err
		}
	}
	return list, nil
}

func (r *Repository) fillSummaryStats(ctx context.Context, q queryer, s *team.TeamSummary, day string) error {
	if err := q.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_members WHERE team_id = ?`, s.ID).Scan(&s.MemberCount); err != nil {
		return err
	}
	if err := q.QueryRowContext(ctx, `
		SELECT COUNT(DISTINCT c.user_id)
		FROM team_habit_checkins c
		JOIN team_habits h ON h.id = c.habit_id
		WHERE c.team_id = ? AND c.day = ? AND h.deleted_at IS NULL
	`, s.ID, day).Scan(&s.CheckedInTodayCount); err != nil {
		return err
	}
	if err := q.QueryRowContext(ctx, `
		SELECT COUNT(*) FROM team_tasks WHERE team_id = ? AND deleted_at IS NULL AND status = 'todo'
	`, s.ID).Scan(&s.PendingTaskCount); err != nil {
		return err
	}
	rewards, err := r.loadRewards(ctx, q, s.ID)
	if err != nil {
		return err
	}
	unlocked := 0
	for _, rw := range rewards {
		if rw.Status == "active" && rw.Unlocked {
			unlocked++
		}
	}
	s.UnlockedRewardCount = unlocked
	return nil
}

func (r *Repository) ListMyTasks(ctx context.Context, userID uint64, day string) ([]team.MyTeamTaskItem, error) {
	rows, err := r.db.QueryContext(ctx, `
		SELECT
			t.id, t.name,
			tk.id, tk.title, tk.note, tk.status,
			DATE_FORMAT(tk.scheduled_on, '%Y-%m-%d'),
			tk.assignee_user_id, au.nickname, au.username,
			tk.completed_by_user_id, cu.nickname, cu.username,
			tk.completed_at, tk.created_by, tk.version
		FROM team_tasks tk
		JOIN teams t ON t.id = tk.team_id AND t.deleted_at IS NULL
		JOIN team_members tm ON tm.team_id = t.id AND tm.user_id = ?
		LEFT JOIN users au ON au.id = tk.assignee_user_id
		LEFT JOIN users cu ON cu.id = tk.completed_by_user_id
		WHERE tk.deleted_at IS NULL
		  AND tk.assignee_user_id = ?
		  AND (
		      (tk.status = 'todo' AND (tk.scheduled_on IS NULL OR tk.scheduled_on <= ?))
		      OR (tk.status = 'done' AND DATE(tk.completed_at) = ?)
		  )
		ORDER BY tk.status ASC, tk.scheduled_on ASC, tk.created_at ASC
	`, userID, userID, day, day)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := []team.MyTeamTaskItem{}
	for rows.Next() {
		var item team.MyTeamTaskItem
		var sched sql.NullString
		var assigneeID, completedByID sql.NullInt64
		var aNick, aUser, cNick, cUser sql.NullString
		var completedAt sql.NullTime
		var createdBy uint64
		if err := rows.Scan(
			&item.TeamID, &item.TeamName,
			&item.Task.ID, &item.Task.Title, &item.Task.Note, &item.Task.Status,
			&sched,
			&assigneeID, &aNick, &aUser,
			&completedByID, &cNick, &cUser,
			&completedAt, &createdBy, &item.Task.Version,
		); err != nil {
			return nil, err
		}
		item.Task.CreatedBy = strconv.FormatUint(createdBy, 10)
		if sched.Valid {
			v := sched.String
			item.Task.ScheduledOn = &v
		}
		if assigneeID.Valid {
			idStr := strconv.FormatInt(assigneeID.Int64, 10)
			name := team.DisplayName(aNick.String, aUser.String)
			item.Task.AssigneeUserID = &idStr
			item.Task.AssigneeName = &name
		}
		if completedByID.Valid {
			idStr := strconv.FormatInt(completedByID.Int64, 10)
			name := team.DisplayName(cNick.String, cUser.String)
			item.Task.CompletedByUserID = &idStr
			item.Task.CompletedByName = &name
		}
		if completedAt.Valid {
			ts := completedAt.Time.UTC().Format(time.RFC3339)
			item.Task.CompletedAt = &ts
		}
		items = append(items, item)
	}
	return items, rows.Err()
}

func (r *Repository) GetTeamDetail(ctx context.Context, userID uint64, teamID, day string) (team.TeamDetail, error) {
	return r.loadTeamDetail(ctx, r.db, userID, teamID, day)
}

func (r *Repository) loadMemberRole(ctx context.Context, q queryer, teamID string, userID uint64) (string, error) {
	var role string
	err := q.QueryRowContext(ctx, `
		SELECT tm.role
		FROM team_members tm
		JOIN teams t ON t.id = tm.team_id
		WHERE tm.team_id = ? AND tm.user_id = ? AND t.deleted_at IS NULL
	`, teamID, userID).Scan(&role)
	if errors.Is(err, sql.ErrNoRows) {
		return "", team.ErrNotFound
	}
	return role, err
}

func (r *Repository) loadTeamDetail(ctx context.Context, q queryer, userID uint64, teamID, day string) (team.TeamDetail, error) {
	var detail team.TeamDetail
	detail.Day = day
	err := q.QueryRowContext(ctx, `
		SELECT t.id, t.name, t.motto, t.invite_code, tm.role
		FROM teams t
		JOIN team_members tm ON tm.team_id = t.id AND tm.user_id = ?
		WHERE t.id = ? AND t.deleted_at IS NULL
	`, userID, teamID).Scan(&detail.Team.ID, &detail.Team.Name, &detail.Team.Motto, &detail.Team.InviteCode, &detail.Team.MyRole)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}

	// Members
	memberRows, err := q.QueryContext(ctx, `
		SELECT tm.user_id, u.username, u.nickname, tm.role, tm.joined_at
		FROM team_members tm
		JOIN users u ON u.id = tm.user_id
		WHERE tm.team_id = ?
		ORDER BY (tm.role = 'owner') DESC, tm.joined_at ASC
	`, teamID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer memberRows.Close()
	detail.Members = []team.TeamMember{}
	for memberRows.Next() {
		var uid uint64
		var m team.TeamMember
		var joined time.Time
		if err := memberRows.Scan(&uid, &m.Username, &m.Nickname, &m.Role, &joined); err != nil {
			return team.TeamDetail{}, err
		}
		m.UserID = strconv.FormatUint(uid, 10)
		m.JoinedAt = joined.UTC().Format(time.RFC3339)
		detail.Members = append(detail.Members, m)
	}
	if err := memberRows.Err(); err != nil {
		return team.TeamDetail{}, err
	}
	detail.Team.MemberCount = len(detail.Members)

	// Habits
	habits, checkedUsersToday, err := r.loadHabits(ctx, q, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	detail.Habits = habits
	detail.Team.CheckedInTodayCount = checkedUsersToday

	// Tasks
	tasks, pendingCount, err := r.loadTasks(ctx, q, teamID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	detail.Tasks = tasks
	detail.Team.PendingTaskCount = pendingCount

	// Rewards
	rewards, err := r.loadRewards(ctx, q, teamID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	detail.Rewards = rewards
	unlocked := 0
	for _, rw := range rewards {
		if rw.Status == "active" && rw.Unlocked {
			unlocked++
		}
	}
	detail.Team.UnlockedRewardCount = unlocked

	// Echo events
	echoes, err := r.loadEvents(ctx, q, teamID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	detail.Echoes = echoes

	return detail, nil
}

func (r *Repository) loadHabits(ctx context.Context, q queryer, userID uint64, teamID, day string) ([]team.TeamHabit, int, error) {
	rows, err := q.QueryContext(ctx, `
		SELECT id, title, note, color, status, created_by
		FROM team_habits
		WHERE team_id = ? AND deleted_at IS NULL
		ORDER BY created_at ASC
	`, teamID)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()

	habits := []team.TeamHabit{}
	byID := map[string]int{}
	for rows.Next() {
		var h team.TeamHabit
		var createdBy uint64
		if err := rows.Scan(&h.ID, &h.Title, &h.Note, &h.Color, &h.Status, &createdBy); err != nil {
			return nil, 0, err
		}
		h.CreatedBy = strconv.FormatUint(createdBy, 10)
		h.TodayCheckins = []team.TeamHabitCheckin{}
		byID[h.ID] = len(habits)
		habits = append(habits, h)
	}
	if err := rows.Err(); err != nil {
		return nil, 0, err
	}
	if len(habits) == 0 {
		return habits, 0, nil
	}

	// Totals per habit
	totalRows, err := q.QueryContext(ctx, `
		SELECT habit_id, COUNT(*), SUM(CASE WHEN user_id = ? THEN 1 ELSE 0 END)
		FROM team_habit_checkins
		WHERE team_id = ?
		GROUP BY habit_id
	`, userID, teamID)
	if err != nil {
		return nil, 0, err
	}
	defer totalRows.Close()
	for totalRows.Next() {
		var hid string
		var total int
		var myDays sql.NullInt64
		if err := totalRows.Scan(&hid, &total, &myDays); err != nil {
			return nil, 0, err
		}
		if idx, ok := byID[hid]; ok {
			habits[idx].TotalCheckins = total
			if myDays.Valid {
				habits[idx].MyTotalDays = int(myDays.Int64)
			}
		}
	}
	if err := totalRows.Err(); err != nil {
		return nil, 0, err
	}

	// Today checkins + echo counts
	todayRows, err := q.QueryContext(ctx, `
		SELECT
			c.habit_id, c.user_id, u.username, u.nickname,
			COUNT(e.from_user_id) AS echo_count,
			MAX(CASE WHEN e.from_user_id = ? THEN 1 ELSE 0 END) AS echoed_by_me
		FROM team_habit_checkins c
		JOIN users u ON u.id = c.user_id
		LEFT JOIN team_habit_echoes e
			ON e.habit_id = c.habit_id AND e.target_user_id = c.user_id AND e.day = c.day
		WHERE c.team_id = ? AND c.day = ?
		GROUP BY c.habit_id, c.user_id, u.username, u.nickname, c.created_at
		ORDER BY c.created_at ASC
	`, userID, teamID, day)
	if err != nil {
		return nil, 0, err
	}
	defer todayRows.Close()

	checkedUsers := map[uint64]struct{}{}
	for todayRows.Next() {
		var hid string
		var uid uint64
		var username, nickname string
		var echoCount int
		var echoedByMe int
		if err := todayRows.Scan(&hid, &uid, &username, &nickname, &echoCount, &echoedByMe); err != nil {
			return nil, 0, err
		}
		idx, ok := byID[hid]
		if !ok {
			continue
		}
		checkedUsers[uid] = struct{}{}
		if uid == userID {
			habits[idx].MyCheckedToday = true
		}
		habits[idx].TodayCheckins = append(habits[idx].TodayCheckins, team.TeamHabitCheckin{
			UserID:     strconv.FormatUint(uid, 10),
			Username:   username,
			Nickname:   nickname,
			Day:        day,
			EchoCount:  echoCount,
			EchoedByMe: echoedByMe > 0,
		})
	}
	return habits, len(checkedUsers), todayRows.Err()
}

func (r *Repository) loadTasks(ctx context.Context, q queryer, teamID string) ([]team.TeamTask, int, error) {
	rows, err := q.QueryContext(ctx, `
		SELECT
			tk.id, tk.title, tk.note, tk.status,
			DATE_FORMAT(tk.scheduled_on, '%Y-%m-%d'),
			tk.assignee_user_id, au.nickname, au.username,
			tk.completed_by_user_id, cu.nickname, cu.username,
			tk.completed_at, tk.created_by, tk.version
		FROM team_tasks tk
		LEFT JOIN users au ON au.id = tk.assignee_user_id
		LEFT JOIN users cu ON cu.id = tk.completed_by_user_id
		WHERE tk.team_id = ? AND tk.deleted_at IS NULL
		ORDER BY (tk.status = 'done') ASC, tk.scheduled_on IS NULL ASC, tk.scheduled_on ASC, tk.created_at DESC
	`, teamID)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()

	tasks := []team.TeamTask{}
	pending := 0
	for rows.Next() {
		var t team.TeamTask
		var sched sql.NullString
		var assigneeID, completedByID sql.NullInt64
		var aNick, aUser, cNick, cUser sql.NullString
		var completedAt sql.NullTime
		var createdBy uint64
		if err := rows.Scan(
			&t.ID, &t.Title, &t.Note, &t.Status,
			&sched,
			&assigneeID, &aNick, &aUser,
			&completedByID, &cNick, &cUser,
			&completedAt, &createdBy, &t.Version,
		); err != nil {
			return nil, 0, err
		}
		t.CreatedBy = strconv.FormatUint(createdBy, 10)
		if t.Status == "todo" {
			pending++
		}
		if sched.Valid {
			v := sched.String
			t.ScheduledOn = &v
		}
		if assigneeID.Valid {
			idStr := strconv.FormatInt(assigneeID.Int64, 10)
			name := team.DisplayName(aNick.String, aUser.String)
			t.AssigneeUserID = &idStr
			t.AssigneeName = &name
		}
		if completedByID.Valid {
			idStr := strconv.FormatInt(completedByID.Int64, 10)
			name := team.DisplayName(cNick.String, cUser.String)
			t.CompletedByUserID = &idStr
			t.CompletedByName = &name
		}
		if completedAt.Valid {
			ts := completedAt.Time.UTC().Format(time.RFC3339)
			t.CompletedAt = &ts
		}
		tasks = append(tasks, t)
	}
	return tasks, pending, rows.Err()
}

func (r *Repository) loadRewards(ctx context.Context, q queryer, teamID string) ([]team.TeamReward, error) {
	var totalTeamCheckins int
	if err := q.QueryRowContext(ctx, `
		SELECT COUNT(*)
		FROM team_habit_checkins c
		JOIN team_habits h ON h.id = c.habit_id
		WHERE c.team_id = ? AND h.deleted_at IS NULL
	`, teamID).Scan(&totalTeamCheckins); err != nil {
		return nil, err
	}
	var totalTasksDone int
	if err := q.QueryRowContext(ctx, `
		SELECT COUNT(*) FROM team_tasks WHERE team_id = ? AND deleted_at IS NULL AND status = 'done'
	`, teamID).Scan(&totalTasksDone); err != nil {
		return nil, err
	}

	habitTotals := map[string]int{}
	hRows, err := q.QueryContext(ctx, `
		SELECT habit_id, COUNT(*) FROM team_habit_checkins WHERE team_id = ? GROUP BY habit_id
	`, teamID)
	if err != nil {
		return nil, err
	}
	for hRows.Next() {
		var hid string
		var cnt int
		if err := hRows.Scan(&hid, &cnt); err != nil {
			hRows.Close()
			return nil, err
		}
		habitTotals[hid] = cnt
	}
	hRows.Close()
	if err := hRows.Err(); err != nil {
		return nil, err
	}

	rows, err := q.QueryContext(ctx, `
		SELECT
			rw.id, rw.title, rw.note, rw.target_kind, rw.habit_id, rw.target_count,
			rw.status, DATE_FORMAT(rw.redeemed_on, '%Y-%m-%d'),
			ru.nickname, ru.username, rw.created_by
		FROM team_rewards rw
		LEFT JOIN users ru ON ru.id = rw.redeemed_by_user_id
		WHERE rw.team_id = ? AND rw.deleted_at IS NULL
		ORDER BY (rw.status = 'redeemed') ASC, rw.created_at ASC
	`, teamID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	rewards := []team.TeamReward{}
	for rows.Next() {
		var rw team.TeamReward
		var habitID, redeemedOn, rNick, rUser sql.NullString
		var createdBy uint64
		if err := rows.Scan(
			&rw.ID, &rw.Title, &rw.Note, &rw.TargetKind, &habitID, &rw.TargetCount,
			&rw.Status, &redeemedOn, &rNick, &rUser, &createdBy,
		); err != nil {
			return nil, err
		}
		rw.CreatedBy = strconv.FormatUint(createdBy, 10)
		if habitID.Valid {
			v := habitID.String
			rw.HabitID = &v
		}
		if redeemedOn.Valid {
			v := redeemedOn.String
			rw.RedeemedOn = &v
		}
		if rNick.Valid || rUser.Valid {
			name := team.DisplayName(rNick.String, rUser.String)
			if name != "" {
				rw.RedeemedByName = &name
			}
		}
		switch rw.TargetKind {
		case "habit_checkins":
			if rw.HabitID != nil {
				rw.CurrentCount = habitTotals[*rw.HabitID]
			} else {
				rw.CurrentCount = totalTeamCheckins
			}
		case "tasks_done":
			rw.CurrentCount = totalTasksDone
		}
		rw.Unlocked = rw.Status == "redeemed" || rw.CurrentCount >= rw.TargetCount
		rewards = append(rewards, rw)
	}
	return rewards, rows.Err()
}

func (r *Repository) loadEvents(ctx context.Context, q queryer, teamID string) ([]team.TeamEchoEvent, error) {
	rows, err := q.QueryContext(ctx, `
		SELECT e.id, e.kind, e.actor_user_id, u.nickname, u.username, e.message, e.created_at
		FROM team_events e
		JOIN users u ON u.id = e.actor_user_id
		WHERE e.team_id = ?
		ORDER BY e.id DESC
		LIMIT ?
	`, teamID, team.MaxEchoEvents)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	events := []team.TeamEchoEvent{}
	for rows.Next() {
		var eid, actorID uint64
		var kind, nick, uname, msg string
		var created time.Time
		if err := rows.Scan(&eid, &kind, &actorID, &nick, &uname, &msg, &created); err != nil {
			return nil, err
		}
		events = append(events, team.TeamEchoEvent{
			ID:          strconv.FormatUint(eid, 10),
			Kind:        kind,
			ActorUserID: strconv.FormatUint(actorID, 10),
			ActorName:   team.DisplayName(nick, uname),
			Message:     msg,
			CreatedAt:   created.UTC().Format(time.RFC3339),
		})
	}
	return events, rows.Err()
}

func (r *Repository) recordEvent(ctx context.Context, q queryer, teamID, kind string, actorUserID uint64, message string) error {
	_, err := q.ExecContext(ctx, `
		INSERT INTO team_events (team_id, kind, actor_user_id, message) VALUES (?, ?, ?, ?)
	`, teamID, kind, actorUserID, message)
	return err
}

func (r *Repository) countUserTeams(ctx context.Context, q queryer, userID uint64) (int, error) {
	var count int
	err := q.QueryRowContext(ctx, `
		SELECT COUNT(*)
		FROM team_members tm
		JOIN teams t ON t.id = tm.team_id
		WHERE tm.user_id = ? AND t.deleted_at IS NULL
	`, userID).Scan(&count)
	return count, err
}

func (r *Repository) CreateTeam(ctx context.Context, userID uint64, id, name, motto, inviteCode, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	cnt, err := r.countUserTeams(ctx, tx, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if cnt >= team.MaxUserTeams {
		return team.TeamDetail{}, team.ErrTeamLimit
	}

	code := inviteCode
	for attempt := 0; attempt < 5; attempt++ {
		_, err = tx.ExecContext(ctx, `
			INSERT INTO teams (id, name, motto, invite_code, owner_user_id)
			VALUES (?, ?, ?, ?, ?)
		`, id, name, motto, code, userID)
		if err == nil {
			break
		}
		if !isDuplicateKey(err) {
			return team.TeamDetail{}, err
		}
		code, err = team.GenerateInviteCode()
		if err != nil {
			return team.TeamDetail{}, err
		}
	}
	if err != nil {
		return team.TeamDetail{}, err
	}

	if _, err := tx.ExecContext(ctx, `
		INSERT INTO team_members (team_id, user_id, role) VALUES (?, ?, 'owner')
	`, id, userID); err != nil {
		return team.TeamDetail{}, err
	}
	if err := r.recordEvent(ctx, tx, id, "joined", userID, fmt.Sprintf("创建了小队「%s」", name)); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, id, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) JoinTeam(ctx context.Context, userID uint64, inviteCode, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	var teamID, teamName string
	err = tx.QueryRowContext(ctx, `
		SELECT id, name FROM teams WHERE invite_code = ? AND deleted_at IS NULL FOR UPDATE
	`, inviteCode).Scan(&teamID, &teamName)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrInvalidInviteCode
	}
	if err != nil {
		return team.TeamDetail{}, err
	}

	// Already a member -> idempotent return
	var existingRole string
	err = tx.QueryRowContext(ctx, `
		SELECT role FROM team_members WHERE team_id = ? AND user_id = ?
	`, teamID, userID).Scan(&existingRole)
	if err == nil {
		detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
		if err != nil {
			return team.TeamDetail{}, err
		}
		if err := tx.Commit(); err != nil {
			return team.TeamDetail{}, err
		}
		return detail, nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, err
	}

	userTeamCnt, err := r.countUserTeams(ctx, tx, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if userTeamCnt >= team.MaxUserTeams {
		return team.TeamDetail{}, team.ErrTeamLimit
	}

	var memberCount int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_members WHERE team_id = ?`, teamID).Scan(&memberCount); err != nil {
		return team.TeamDetail{}, err
	}
	if memberCount >= team.MaxTeamMembers {
		return team.TeamDetail{}, team.ErrTeamFull
	}

	if _, err := tx.ExecContext(ctx, `
		INSERT INTO team_members (team_id, user_id, role) VALUES (?, ?, 'member')
	`, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	if err := r.recordEvent(ctx, tx, teamID, "joined", userID, fmt.Sprintf("加入了小队「%s」", teamName)); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) UpdateTeam(ctx context.Context, userID uint64, teamID, name, motto, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if role != "owner" {
		return team.TeamDetail{}, team.ErrForbidden
	}
	if _, err := tx.ExecContext(ctx, `UPDATE teams SET name = ?, motto = ? WHERE id = ? AND deleted_at IS NULL`, name, motto, teamID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) RotateInviteCode(ctx context.Context, userID uint64, teamID, newCode, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if role != "owner" {
		return team.TeamDetail{}, team.ErrForbidden
	}
	code := newCode
	for attempt := 0; attempt < 5; attempt++ {
		_, err = tx.ExecContext(ctx, `UPDATE teams SET invite_code = ? WHERE id = ? AND deleted_at IS NULL`, code, teamID)
		if err == nil {
			break
		}
		if !isDuplicateKey(err) {
			return team.TeamDetail{}, err
		}
		code, err = team.GenerateInviteCode()
		if err != nil {
			return team.TeamDetail{}, err
		}
	}
	if err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) LeaveTeam(ctx context.Context, userID uint64, teamID string) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return err
	}
	if role == "owner" {
		var count int
		if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_members WHERE team_id = ?`, teamID).Scan(&count); err != nil {
			return err
		}
		if count > 1 {
			return team.ErrOwnerCannotLeave
		}
		if _, err := tx.ExecContext(ctx, `UPDATE teams SET deleted_at = CURRENT_TIMESTAMP(3) WHERE id = ?`, teamID); err != nil {
			return err
		}
		return tx.Commit()
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM team_members WHERE team_id = ? AND user_id = ?`, teamID, userID); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `UPDATE team_tasks SET assignee_user_id = NULL WHERE team_id = ? AND assignee_user_id = ? AND status = 'todo'`, teamID, userID); err != nil {
		return err
	}
	return tx.Commit()
}

func (r *Repository) DeleteTeam(ctx context.Context, userID uint64, teamID string) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return err
	}
	if role != "owner" {
		return team.ErrForbidden
	}
	if _, err := tx.ExecContext(ctx, `UPDATE teams SET deleted_at = CURRENT_TIMESTAMP(3) WHERE id = ?`, teamID); err != nil {
		return err
	}
	return tx.Commit()
}

func (r *Repository) RemoveMember(ctx context.Context, userID uint64, teamID string, targetUserID uint64, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if role != "owner" {
		return team.TeamDetail{}, team.ErrForbidden
	}
	res, err := tx.ExecContext(ctx, `DELETE FROM team_members WHERE team_id = ? AND user_id = ? AND role <> 'owner'`, teamID, targetUserID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	affected, _ := res.RowsAffected()
	if affected == 0 {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if _, err := tx.ExecContext(ctx, `UPDATE team_tasks SET assignee_user_id = NULL WHERE team_id = ? AND assignee_user_id = ? AND status = 'todo'`, teamID, targetUserID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) CreateHabit(ctx context.Context, userID uint64, teamID, habitID, title, note, color, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var count int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_habits WHERE team_id = ? AND deleted_at IS NULL`, teamID).Scan(&count); err != nil {
		return team.TeamDetail{}, err
	}
	if count >= team.MaxTeamHabits {
		return team.TeamDetail{}, &team.ValidationError{Field: "habits", Reason: "limit", Message: "小队习惯数量已达上限"}
	}
	if _, err := tx.ExecContext(ctx, `
		INSERT INTO team_habits (id, team_id, title, note, color, status, created_by)
		VALUES (?, ?, ?, ?, ?, 'active', ?)
	`, habitID, teamID, title, note, color, userID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) DeleteHabit(ctx context.Context, userID uint64, teamID, habitID, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	var createdBy uint64
	err = tx.QueryRowContext(ctx, `SELECT created_by FROM team_habits WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, habitID, teamID).Scan(&createdBy)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}
	if role != "owner" && createdBy != userID {
		return team.TeamDetail{}, team.ErrForbidden
	}
	if _, err := tx.ExecContext(ctx, `UPDATE team_habits SET deleted_at = CURRENT_TIMESTAMP(3) WHERE id = ? AND team_id = ?`, habitID, teamID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) CheckInHabit(ctx context.Context, userID uint64, teamID, habitID, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var title string
	err = tx.QueryRowContext(ctx, `SELECT title FROM team_habits WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, habitID, teamID).Scan(&title)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}
	res, err := tx.ExecContext(ctx, `
		INSERT IGNORE INTO team_habit_checkins (habit_id, team_id, user_id, day) VALUES (?, ?, ?, ?)
	`, habitID, teamID, userID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if affected, _ := res.RowsAffected(); affected > 0 {
		if err := r.recordEvent(ctx, tx, teamID, "checkin", userID, fmt.Sprintf("点亮了「%s」", title)); err != nil {
			return team.TeamDetail{}, err
		}
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) EchoHabitCheckin(ctx context.Context, userID uint64, teamID, habitID string, targetUserID uint64, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var habitTitle, targetNick, targetUser string
	err = tx.QueryRowContext(ctx, `
		SELECT h.title, u.nickname, u.username
		FROM team_habit_checkins c
		JOIN team_habits h ON h.id = c.habit_id AND h.deleted_at IS NULL
		JOIN users u ON u.id = c.user_id
		WHERE c.team_id = ? AND c.habit_id = ? AND c.user_id = ? AND c.day = ?
	`, teamID, habitID, targetUserID, day).Scan(&habitTitle, &targetNick, &targetUser)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrCheckinNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}
	res, err := tx.ExecContext(ctx, `
		INSERT IGNORE INTO team_habit_echoes (habit_id, target_user_id, day, from_user_id)
		VALUES (?, ?, ?, ?)
	`, habitID, targetUserID, day, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if affected, _ := res.RowsAffected(); affected > 0 {
		targetName := team.DisplayName(targetNick, targetUser)
		if err := r.recordEvent(ctx, tx, teamID, "echo", userID, fmt.Sprintf("给 %s 的「%s」打卡送出了回响", targetName, habitTitle)); err != nil {
			return team.TeamDetail{}, err
		}
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) CreateTask(ctx context.Context, userID uint64, teamID, taskID, title, note string, scheduledOn *string, assignToMe bool, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var count int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_tasks WHERE team_id = ? AND deleted_at IS NULL`, teamID).Scan(&count); err != nil {
		return team.TeamDetail{}, err
	}
	if count >= team.MaxTeamTasks {
		return team.TeamDetail{}, &team.ValidationError{Field: "tasks", Reason: "limit", Message: "小队任务数量已达上限"}
	}
	var assignee any
	if assignToMe {
		assignee = userID
	}
	var sched any
	if scheduledOn != nil {
		sched = *scheduledOn
	}
	if _, err := tx.ExecContext(ctx, `
		INSERT INTO team_tasks (id, team_id, title, note, status, scheduled_on, assignee_user_id, created_by)
		VALUES (?, ?, ?, ?, 'todo', ?, ?, ?)
	`, taskID, teamID, title, note, sched, assignee, userID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) UpdateTask(ctx context.Context, userID uint64, teamID, taskID string, input team.UpdateTaskInput) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var curTitle, curNote, curStatus string
	var curSched sql.NullString
	var curAssignee sql.NullInt64
	err = tx.QueryRowContext(ctx, `
		SELECT title, note, status, DATE_FORMAT(scheduled_on, '%Y-%m-%d'), assignee_user_id
		FROM team_tasks
		WHERE id = ? AND team_id = ? AND deleted_at IS NULL
		FOR UPDATE
	`, taskID, teamID).Scan(&curTitle, &curNote, &curStatus, &curSched, &curAssignee)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}

	nextTitle := curTitle
	if input.Title != nil {
		nextTitle = *input.Title
	}
	nextNote := curNote
	if input.Note != nil {
		nextNote = *input.Note
	}
	var nextSched any
	if curSched.Valid {
		nextSched = curSched.String
	}
	if input.ClearScheduledOn {
		nextSched = nil
	} else if input.ScheduledOn != nil {
		nextSched = *input.ScheduledOn
	}

	var nextAssignee any
	if curAssignee.Valid {
		nextAssignee = curAssignee.Int64
	}
	if input.Claim {
		nextAssignee = userID
	} else if input.Unclaim {
		nextAssignee = nil
	}

	nextStatus := curStatus
	if input.Status != nil {
		nextStatus = *input.Status
	}

	becameDone := curStatus != "done" && nextStatus == "done"
	if nextStatus == "done" {
		if becameDone {
			_, err = tx.ExecContext(ctx, `
				UPDATE team_tasks
				SET title = ?, note = ?, scheduled_on = ?, assignee_user_id = ?,
				    status = 'done', completed_by_user_id = ?, completed_at = CURRENT_TIMESTAMP(3),
				    version = version + 1
				WHERE id = ? AND team_id = ?
			`, nextTitle, nextNote, nextSched, nextAssignee, userID, taskID, teamID)
		} else {
			_, err = tx.ExecContext(ctx, `
				UPDATE team_tasks
				SET title = ?, note = ?, scheduled_on = ?, assignee_user_id = ?, version = version + 1
				WHERE id = ? AND team_id = ?
			`, nextTitle, nextNote, nextSched, nextAssignee, taskID, teamID)
		}
	} else {
		_, err = tx.ExecContext(ctx, `
			UPDATE team_tasks
			SET title = ?, note = ?, scheduled_on = ?, assignee_user_id = ?,
			    status = 'todo', completed_by_user_id = NULL, completed_at = NULL,
			    version = version + 1
			WHERE id = ? AND team_id = ?
		`, nextTitle, nextNote, nextSched, nextAssignee, taskID, teamID)
	}
	if err != nil {
		return team.TeamDetail{}, err
	}

	if becameDone {
		if err := r.recordEvent(ctx, tx, teamID, "task_done", userID, fmt.Sprintf("完成了「%s」", nextTitle)); err != nil {
			return team.TeamDetail{}, err
		}
	}

	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, input.Day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) DeleteTask(ctx context.Context, userID uint64, teamID, taskID, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	var createdBy uint64
	err = tx.QueryRowContext(ctx, `SELECT created_by FROM team_tasks WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, taskID, teamID).Scan(&createdBy)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}
	if role != "owner" && createdBy != userID {
		return team.TeamDetail{}, team.ErrForbidden
	}
	if _, err := tx.ExecContext(ctx, `UPDATE team_tasks SET deleted_at = CURRENT_TIMESTAMP(3) WHERE id = ? AND team_id = ?`, taskID, teamID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) CreateReward(ctx context.Context, userID uint64, teamID, rewardID, title, note, targetKind string, habitID *string, targetCount int, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var count int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_rewards WHERE team_id = ? AND deleted_at IS NULL`, teamID).Scan(&count); err != nil {
		return team.TeamDetail{}, err
	}
	if count >= team.MaxTeamRewards {
		return team.TeamDetail{}, &team.ValidationError{Field: "rewards", Reason: "limit", Message: "小队心愿数量已达上限"}
	}
	var hID any
	if habitID != nil {
		var exists int
		err := tx.QueryRowContext(ctx, `SELECT 1 FROM team_habits WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, *habitID, teamID).Scan(&exists)
		if errors.Is(err, sql.ErrNoRows) {
			return team.TeamDetail{}, &team.ValidationError{Field: "habitId", Reason: "not_found", Message: "关联的小队习惯不存在"}
		}
		if err != nil {
			return team.TeamDetail{}, err
		}
		hID = *habitID
	}
	if _, err := tx.ExecContext(ctx, `
		INSERT INTO team_rewards (id, team_id, title, note, target_kind, habit_id, target_count, status, created_by)
		VALUES (?, ?, ?, ?, ?, ?, ?, 'active', ?)
	`, rewardID, teamID, title, note, targetKind, hID, targetCount, userID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) RedeemReward(ctx context.Context, userID uint64, teamID, rewardID, day string, note *string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	rewards, err := r.loadRewards(ctx, tx, teamID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	var target *team.TeamReward
	for i := range rewards {
		if rewards[i].ID == rewardID {
			target = &rewards[i]
			break
		}
	}
	if target == nil {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if target.Status == "redeemed" {
		return team.TeamDetail{}, team.ErrRewardAlreadyRedeemed
	}
	if !target.Unlocked {
		return team.TeamDetail{}, team.ErrRewardNotUnlocked
	}
	nextNote := target.Note
	if note != nil && strings.TrimSpace(*note) != "" {
		nextNote = strings.TrimSpace(*note)
	}
	res, err := tx.ExecContext(ctx, `
		UPDATE team_rewards
		SET status = 'redeemed', redeemed_on = ?, redeemed_by_user_id = ?, note = ?
		WHERE id = ? AND team_id = ? AND status = 'active' AND deleted_at IS NULL
	`, day, userID, nextNote, rewardID, teamID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if affected, _ := res.RowsAffected(); affected == 0 {
		return team.TeamDetail{}, team.ErrRewardAlreadyRedeemed
	}
	if err := r.recordEvent(ctx, tx, teamID, "reward_redeemed", userID, fmt.Sprintf("全队兑现了心愿「%s」", target.Title)); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}

func (r *Repository) DeleteReward(ctx context.Context, userID uint64, teamID, rewardID, day string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	role, err := r.loadMemberRole(ctx, tx, teamID, userID)
	if err != nil {
		return team.TeamDetail{}, err
	}
	var createdBy uint64
	err = tx.QueryRowContext(ctx, `SELECT created_by FROM team_rewards WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, rewardID, teamID).Scan(&createdBy)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}
	if role != "owner" && createdBy != userID {
		return team.TeamDetail{}, team.ErrForbidden
	}
	if _, err := tx.ExecContext(ctx, `UPDATE team_rewards SET deleted_at = CURRENT_TIMESTAMP(3) WHERE id = ? AND team_id = ?`, rewardID, teamID); err != nil {
		return team.TeamDetail{}, err
	}
	detail, err := r.loadTeamDetail(ctx, tx, userID, teamID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return team.TeamDetail{}, err
	}
	return detail, nil
}
