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
		SELECT COUNT(*) FROM team_tasks WHERE team_id = ? AND deleted_at IS NULL AND status <> 'done'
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
			tk.id, tk.project_id, tp.title, tk.title, tk.note, tk.stage_title, tk.status,
			DATE_FORMAT(tk.scheduled_on, '%Y-%m-%d'),
			DATE_FORMAT(tk.due_on, '%Y-%m-%d'),
			tk.assignee_user_id, au.nickname, au.username,
			tk.completed_by_user_id, cu.nickname, cu.username,
			tk.completed_at, tk.created_by, tk.version
		FROM team_tasks tk
		JOIN teams t ON t.id = tk.team_id AND t.deleted_at IS NULL
		JOIN team_members tm ON tm.team_id = t.id AND tm.user_id = ?
		LEFT JOIN team_projects tp ON tp.id = tk.project_id AND tp.deleted_at IS NULL
		LEFT JOIN users au ON au.id = tk.assignee_user_id
		LEFT JOIN users cu ON cu.id = tk.completed_by_user_id
		WHERE tk.deleted_at IS NULL
		  AND tk.assignee_user_id = ?
		  AND (
		      (tk.status IN ('todo','doing') AND (tk.scheduled_on IS NULL OR tk.scheduled_on <= ?))
		      OR (tk.status = 'done' AND tk.completed_at >= DATE_SUB(?, INTERVAL 14 HOUR) AND tk.completed_at < DATE_ADD(?, INTERVAL 38 HOUR))
		  )
		ORDER BY (tk.status = 'done') ASC, (tk.status = 'doing') DESC, tk.scheduled_on ASC, tk.created_at ASC
	`, userID, userID, day, day, day)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := []team.MyTeamTaskItem{}
	for rows.Next() {
		var item team.MyTeamTaskItem
		var projID, projTitle, sched, due sql.NullString
		var assigneeID, completedByID sql.NullInt64
		var aNick, aUser, cNick, cUser sql.NullString
		var completedAt sql.NullTime
		var createdBy uint64
		if err := rows.Scan(
			&item.TeamID, &item.TeamName,
			&item.Task.ID, &projID, &projTitle, &item.Task.Title, &item.Task.Note, &item.Task.StageTitle, &item.Task.Status,
			&sched, &due,
			&assigneeID, &aNick, &aUser,
			&completedByID, &cNick, &cUser,
			&completedAt, &createdBy, &item.Task.Version,
		); err != nil {
			return nil, err
		}
		item.Task.CreatedBy = strconv.FormatUint(createdBy, 10)
		if projID.Valid {
			v := projID.String
			item.Task.ProjectID = &v
		}
		if projTitle.Valid {
			v := projTitle.String
			item.Task.ProjectTitle = &v
		}
		if sched.Valid {
			v := sched.String
			item.Task.ScheduledOn = &v
		}
		if due.Valid {
			v := due.String
			item.Task.DueOn = &v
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

func (r *Repository) ListMyProjects(ctx context.Context, userID uint64, day string) ([]team.MyTeamProjectItem, error) {
	rows, err := r.db.QueryContext(ctx, `
		SELECT
			t.id, t.name,
			tp.id, tp.title, tp.description, tp.color, tp.status,
			DATE_FORMAT(tp.start_on, '%Y-%m-%d'),
			DATE_FORMAT(tp.due_on, '%Y-%m-%d'),
			COALESCE(tp.notes, ''), tp.created_by,
			(SELECT COUNT(*) FROM team_tasks tk WHERE tk.project_id = tp.id AND tk.deleted_at IS NULL) AS total_tasks,
			(SELECT COUNT(*) FROM team_tasks tk WHERE tk.project_id = tp.id AND tk.deleted_at IS NULL AND tk.status = 'doing') AS doing_tasks,
			(SELECT COUNT(*) FROM team_tasks tk WHERE tk.project_id = tp.id AND tk.deleted_at IS NULL AND tk.status = 'done') AS done_tasks,
			(SELECT COUNT(*) FROM team_tasks tk WHERE tk.project_id = tp.id AND tk.deleted_at IS NULL AND tk.status <> 'done' AND tk.due_on IS NOT NULL AND tk.due_on < ?) AS overdue_tasks
		FROM team_projects tp
		JOIN teams t ON t.id = tp.team_id AND t.deleted_at IS NULL
		JOIN team_members tm ON tm.team_id = t.id AND tm.user_id = ?
		WHERE tp.deleted_at IS NULL
		ORDER BY (tp.status = 'archived') ASC, (tp.status = 'completed') ASC, tp.updated_at DESC
	`, day, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := []team.MyTeamProjectItem{}
	for rows.Next() {
		var item team.MyTeamProjectItem
		var startOn, dueOn sql.NullString
		var createdBy uint64
		if err := rows.Scan(
			&item.TeamID, &item.TeamName,
			&item.Project.ID, &item.Project.Title, &item.Project.Description, &item.Project.Color, &item.Project.Status,
			&startOn, &dueOn, &item.Project.Notes, &createdBy,
			&item.Project.TotalTasks, &item.Project.DoingTasks, &item.Project.DoneTasks, &item.Project.OverdueTasks,
		); err != nil {
			return nil, err
		}
		item.Project.CreatedBy = strconv.FormatUint(createdBy, 10)
		if startOn.Valid {
			v := startOn.String
			item.Project.StartOn = &v
		}
		if dueOn.Valid {
			v := dueOn.String
			item.Project.DueOn = &v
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

	// Projects
	projects, err := r.loadProjects(ctx, q, teamID, tasks, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	detail.Projects = projects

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

func (r *Repository) loadProjects(ctx context.Context, q queryer, teamID string, tasks []team.TeamTask, day string) ([]team.TeamProject, error) {
	rows, err := q.QueryContext(ctx, `
		SELECT
			id, title, description, color, status,
			DATE_FORMAT(start_on, '%Y-%m-%d'),
			DATE_FORMAT(due_on, '%Y-%m-%d'),
			COALESCE(notes, ''), created_by
		FROM team_projects
		WHERE team_id = ? AND deleted_at IS NULL
		ORDER BY (status = 'archived') ASC, (status = 'completed') ASC, created_at DESC
	`, teamID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	projects := []team.TeamProject{}
	byID := map[string]int{}
	for rows.Next() {
		var p team.TeamProject
		var startOn, dueOn sql.NullString
		var createdBy uint64
		if err := rows.Scan(&p.ID, &p.Title, &p.Description, &p.Color, &p.Status, &startOn, &dueOn, &p.Notes, &createdBy); err != nil {
			return nil, err
		}
		p.CreatedBy = strconv.FormatUint(createdBy, 10)
		if startOn.Valid {
			v := startOn.String
			p.StartOn = &v
		}
		if dueOn.Valid {
			v := dueOn.String
			p.DueOn = &v
		}
		byID[p.ID] = len(projects)
		projects = append(projects, p)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for _, tk := range tasks {
		if tk.ProjectID == nil {
			continue
		}
		idx, ok := byID[*tk.ProjectID]
		if !ok {
			continue
		}
		projects[idx].TotalTasks++
		switch tk.Status {
		case "done":
			projects[idx].DoneTasks++
		case "doing":
			projects[idx].DoingTasks++
			if tk.DueOn != nil && *tk.DueOn < day {
				projects[idx].OverdueTasks++
			}
		default:
			if tk.DueOn != nil && *tk.DueOn < day {
				projects[idx].OverdueTasks++
			}
		}
	}
	return projects, nil
}

func (r *Repository) loadTasks(ctx context.Context, q queryer, teamID string) ([]team.TeamTask, int, error) {
	rows, err := q.QueryContext(ctx, `
		SELECT
			tk.id, tk.project_id, tp.title, tk.title, tk.note, tk.stage_title, tk.status,
			DATE_FORMAT(tk.scheduled_on, '%Y-%m-%d'),
			DATE_FORMAT(tk.due_on, '%Y-%m-%d'),
			tk.assignee_user_id, au.nickname, au.username,
			tk.completed_by_user_id, cu.nickname, cu.username,
			tk.completed_at, tk.created_by, tk.version
		FROM team_tasks tk
		LEFT JOIN team_projects tp ON tp.id = tk.project_id AND tp.deleted_at IS NULL
		LEFT JOIN users au ON au.id = tk.assignee_user_id
		LEFT JOIN users cu ON cu.id = tk.completed_by_user_id
		WHERE tk.team_id = ? AND tk.deleted_at IS NULL
		ORDER BY (tk.status = 'done') ASC, (tk.status = 'doing') DESC, tk.scheduled_on IS NULL ASC, tk.scheduled_on ASC, tk.created_at DESC
	`, teamID)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()

	tasks := []team.TeamTask{}
	pending := 0
	for rows.Next() {
		var t team.TeamTask
		var projID, projTitle, sched, due sql.NullString
		var assigneeID, completedByID sql.NullInt64
		var aNick, aUser, cNick, cUser sql.NullString
		var completedAt sql.NullTime
		var createdBy uint64
		if err := rows.Scan(
			&t.ID, &projID, &projTitle, &t.Title, &t.Note, &t.StageTitle, &t.Status,
			&sched, &due,
			&assigneeID, &aNick, &aUser,
			&completedByID, &cNick, &cUser,
			&completedAt, &createdBy, &t.Version,
		); err != nil {
			return nil, 0, err
		}
		t.CreatedBy = strconv.FormatUint(createdBy, 10)
		if t.Status != "done" {
			pending++
		}
		if projID.Valid {
			v := projID.String
			t.ProjectID = &v
		}
		if projTitle.Valid {
			v := projTitle.String
			t.ProjectTitle = &v
		}
		if sched.Valid {
			v := sched.String
			t.ScheduledOn = &v
		}
		if due.Valid {
			v := due.String
			t.DueOn = &v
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
	if _, err := tx.ExecContext(ctx, `UPDATE team_tasks SET assignee_user_id = NULL WHERE team_id = ? AND assignee_user_id = ? AND status IN ('todo','doing')`, teamID, userID); err != nil {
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
	if _, err := tx.ExecContext(ctx, `UPDATE team_tasks SET assignee_user_id = NULL WHERE team_id = ? AND assignee_user_id = ? AND status IN ('todo','doing')`, teamID, targetUserID); err != nil {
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

func (r *Repository) CreateProject(ctx context.Context, userID uint64, teamID, projectID string, input team.CreateProjectInput, initialTaskIDs []string) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var count int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_projects WHERE team_id = ? AND deleted_at IS NULL`, teamID).Scan(&count); err != nil {
		return team.TeamDetail{}, err
	}
	if count >= team.MaxTeamProjects {
		return team.TeamDetail{}, &team.ValidationError{Field: "projects", Reason: "limit", Message: "小队协作项目数量已达上限"}
	}
	var startVal, dueVal any
	if input.StartOn != nil {
		startVal = *input.StartOn
	}
	if input.DueOn != nil {
		dueVal = *input.DueOn
	}
	if _, err := tx.ExecContext(ctx, `
		INSERT INTO team_projects (id, team_id, title, description, color, status, start_on, due_on, notes, created_by)
		VALUES (?, ?, ?, ?, ?, 'active', ?, ?, ?, ?)
	`, projectID, teamID, input.Title, input.Description, input.Color, startVal, dueVal, input.Notes, userID); err != nil {
		return team.TeamDetail{}, err
	}
	if len(input.InitialTasks) > 0 {
		var taskCount int
		if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_tasks WHERE team_id = ? AND deleted_at IS NULL`, teamID).Scan(&taskCount); err != nil {
			return team.TeamDetail{}, err
		}
		if taskCount+len(input.InitialTasks) > team.MaxTeamTasks {
			return team.TeamDetail{}, &team.ValidationError{Field: "tasks", Reason: "limit", Message: "小队任务数量将超出上限"}
		}
		for i, it := range input.InitialTasks {
			st := it.Status
			if st == "" {
				st = "todo"
			}
			var taskDue any
			if it.DueOn != nil {
				taskDue = *it.DueOn
			}
			var compBy any
			var compAt any
			if st == "done" {
				compBy = userID
				compAt = time.Now().UTC()
			}
			if _, err := tx.ExecContext(ctx, `
				INSERT INTO team_tasks (id, team_id, project_id, title, note, stage_title, status, due_on, completed_by_user_id, completed_at, created_by)
				VALUES (?, ?, ?, ?, '', ?, ?, ?, ?, ?, ?)
			`, initialTaskIDs[i], teamID, projectID, it.Title, it.StageTitle, st, taskDue, compBy, compAt, userID); err != nil {
				return team.TeamDetail{}, err
			}
		}
	}
	if err := r.recordEvent(ctx, tx, teamID, "joined", userID, fmt.Sprintf("新建了协作项目「%s」", input.Title)); err != nil {
		return team.TeamDetail{}, err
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

func (r *Repository) UpdateProject(ctx context.Context, userID uint64, teamID, projectID string, input team.UpdateProjectInput) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var curTitle, curDesc, curColor, curStatus, curNotes string
	var curStart, curDue sql.NullString
	err = tx.QueryRowContext(ctx, `
		SELECT title, description, color, status,
			DATE_FORMAT(start_on, '%Y-%m-%d'), DATE_FORMAT(due_on, '%Y-%m-%d'),
			COALESCE(notes, '')
		FROM team_projects
		WHERE id = ? AND team_id = ? AND deleted_at IS NULL
		FOR UPDATE
	`, projectID, teamID).Scan(&curTitle, &curDesc, &curColor, &curStatus, &curStart, &curDue, &curNotes)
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
	nextDesc := curDesc
	if input.Description != nil {
		nextDesc = *input.Description
	}
	nextColor := curColor
	if input.Color != nil {
		nextColor = *input.Color
	}
	nextStatus := curStatus
	if input.Status != nil {
		nextStatus = *input.Status
	}
	nextNotes := curNotes
	if input.Notes != nil {
		nextNotes = *input.Notes
	}
	var nextStart, nextDue *string
	if curStart.Valid {
		v := curStart.String
		nextStart = &v
	}
	if input.ClearStartOn {
		nextStart = nil
	} else if input.StartOn != nil {
		nextStart = input.StartOn
	}
	if curDue.Valid {
		v := curDue.String
		nextDue = &v
	}
	if input.ClearDueOn {
		nextDue = nil
	} else if input.DueOn != nil {
		nextDue = input.DueOn
	}
	if nextStart != nil && nextDue != nil && *nextStart > *nextDue {
		return team.TeamDetail{}, &team.ValidationError{Field: "dueOn", Reason: "date_range", Message: "目标截止日期不能早于计划开始日期"}
	}
	if nextStatus == "completed" && curStatus != "completed" {
		var openTasks int
		if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_tasks WHERE team_id = ? AND project_id = ? AND deleted_at IS NULL AND status <> 'done'`, teamID, projectID).Scan(&openTasks); err != nil {
			return team.TeamDetail{}, err
		}
		if openTasks > 0 {
			return team.TeamDetail{}, &team.ValidationError{Field: "status", Reason: "open_tasks", Message: "项目还有未完成任务，处理后再结项吧"}
		}
	}

	var startArg, dueArg any
	if nextStart != nil {
		startArg = *nextStart
	}
	if nextDue != nil {
		dueArg = *nextDue
	}
	if _, err := tx.ExecContext(ctx, `
		UPDATE team_projects
		SET title = ?, description = ?, color = ?, status = ?, start_on = ?, due_on = ?, notes = ?
		WHERE id = ? AND team_id = ?
	`, nextTitle, nextDesc, nextColor, nextStatus, startArg, dueArg, nextNotes, projectID, teamID); err != nil {
		return team.TeamDetail{}, err
	}
	if nextStatus == "completed" && curStatus != "completed" {
		if err := r.recordEvent(ctx, tx, teamID, "task_done", userID, fmt.Sprintf("完成了协作项目「%s」🎉", nextTitle)); err != nil {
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

func (r *Repository) DeleteProject(ctx context.Context, userID uint64, teamID, projectID, day string) (team.TeamDetail, error) {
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
	err = tx.QueryRowContext(ctx, `SELECT created_by FROM team_projects WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, projectID, teamID).Scan(&createdBy)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}
	if role != "owner" && createdBy != userID {
		return team.TeamDetail{}, team.ErrForbidden
	}
	if _, err := tx.ExecContext(ctx, `UPDATE team_tasks SET project_id = NULL WHERE team_id = ? AND project_id = ?`, teamID, projectID); err != nil {
		return team.TeamDetail{}, err
	}
	if _, err := tx.ExecContext(ctx, `UPDATE team_projects SET deleted_at = CURRENT_TIMESTAMP(3) WHERE id = ? AND team_id = ?`, projectID, teamID); err != nil {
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

func (r *Repository) CreateTask(ctx context.Context, userID uint64, teamID, taskID string, input team.CreateTaskInput) (team.TeamDetail, error) {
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
	var projArg any
	if input.ProjectID != nil {
		var projStatus string
		if err := tx.QueryRowContext(ctx, `SELECT status FROM team_projects WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, *input.ProjectID, teamID).Scan(&projStatus); err != nil {
			if errors.Is(err, sql.ErrNoRows) {
				return team.TeamDetail{}, &team.ValidationError{Field: "projectId", Reason: "not_found", Message: "关联的小队项目不存在"}
			}
			return team.TeamDetail{}, err
		}
		if projStatus == "completed" {
			return team.TeamDetail{}, &team.ValidationError{Field: "projectId", Reason: "completed", Message: "已结项项目不能继续添加未完成任务，请先恢复为进行中"}
		}
		projArg = *input.ProjectID
	}
	var assignee any
	if input.AssignToMe {
		assignee = userID
	}
	var sched any
	if input.ScheduledOn != nil {
		sched = *input.ScheduledOn
	}
	var due any
	if input.DueOn != nil {
		due = *input.DueOn
	}
	if _, err := tx.ExecContext(ctx, `
		INSERT INTO team_tasks (id, team_id, project_id, title, note, stage_title, status, scheduled_on, due_on, assignee_user_id, created_by)
		VALUES (?, ?, ?, ?, ?, ?, 'todo', ?, ?, ?, ?)
	`, taskID, teamID, projArg, input.Title, input.Note, input.StageTitle, sched, due, assignee, userID); err != nil {
		return team.TeamDetail{}, err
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

func (r *Repository) UpdateTask(ctx context.Context, userID uint64, teamID, taskID string, input team.UpdateTaskInput) (team.TeamDetail, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return team.TeamDetail{}, err
	}
	defer tx.Rollback()

	if _, err := r.loadMemberRole(ctx, tx, teamID, userID); err != nil {
		return team.TeamDetail{}, err
	}
	var curTitle, curNote, curStage, curStatus string
	var curProj, curSched, curDue sql.NullString
	var curAssignee sql.NullInt64
	err = tx.QueryRowContext(ctx, `
		SELECT project_id, title, note, stage_title, status,
			DATE_FORMAT(scheduled_on, '%Y-%m-%d'), DATE_FORMAT(due_on, '%Y-%m-%d'),
			assignee_user_id
		FROM team_tasks
		WHERE id = ? AND team_id = ? AND deleted_at IS NULL
		FOR UPDATE
	`, taskID, teamID).Scan(&curProj, &curTitle, &curNote, &curStage, &curStatus, &curSched, &curDue, &curAssignee)
	if errors.Is(err, sql.ErrNoRows) {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if err != nil {
		return team.TeamDetail{}, err
	}

	var nextProj any
	if curProj.Valid {
		nextProj = curProj.String
	}
	if input.ClearProjectID {
		nextProj = nil
	} else if input.ProjectID != nil {
		var exists int
		if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM team_projects WHERE id = ? AND team_id = ? AND deleted_at IS NULL`, *input.ProjectID, teamID).Scan(&exists); err != nil {
			return team.TeamDetail{}, err
		}
		if exists == 0 {
			return team.TeamDetail{}, &team.ValidationError{Field: "projectId", Reason: "not_found", Message: "关联的小队项目不存在"}
		}
		nextProj = *input.ProjectID
	}

	nextTitle := curTitle
	if input.Title != nil {
		nextTitle = *input.Title
	}
	nextNote := curNote
	if input.Note != nil {
		nextNote = *input.Note
	}
	nextStage := curStage
	if input.StageTitle != nil {
		nextStage = *input.StageTitle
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
	var nextDue any
	if curDue.Valid {
		nextDue = curDue.String
	}
	if input.ClearDueOn {
		nextDue = nil
	} else if input.DueOn != nil {
		nextDue = *input.DueOn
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
				SET project_id = ?, title = ?, note = ?, stage_title = ?, scheduled_on = ?, due_on = ?, assignee_user_id = ?,
				    status = 'done', completed_by_user_id = ?, completed_at = CURRENT_TIMESTAMP(3),
				    version = version + 1
				WHERE id = ? AND team_id = ?
			`, nextProj, nextTitle, nextNote, nextStage, nextSched, nextDue, nextAssignee, userID, taskID, teamID)
		} else {
			_, err = tx.ExecContext(ctx, `
				UPDATE team_tasks
				SET project_id = ?, title = ?, note = ?, stage_title = ?, scheduled_on = ?, due_on = ?, assignee_user_id = ?, version = version + 1
				WHERE id = ? AND team_id = ?
			`, nextProj, nextTitle, nextNote, nextStage, nextSched, nextDue, nextAssignee, taskID, teamID)
		}
	} else {
		_, err = tx.ExecContext(ctx, `
			UPDATE team_tasks
			SET project_id = ?, title = ?, note = ?, stage_title = ?, scheduled_on = ?, due_on = ?, assignee_user_id = ?,
			    status = ?, completed_by_user_id = NULL, completed_at = NULL,
			    version = version + 1
			WHERE id = ? AND team_id = ?
		`, nextProj, nextTitle, nextNote, nextStage, nextSched, nextDue, nextAssignee, nextStatus, taskID, teamID)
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
