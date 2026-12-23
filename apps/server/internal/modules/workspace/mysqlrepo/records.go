package mysqlrepo

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"reflect"
	"time"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
)

// Records keeps all account writes under the settings row lock. Readers use a
// repeatable-read transaction so the aggregate and its versions are consistent.
type Records struct{ db *sql.DB }

var _ workspace.RecordStore = (*Records)(nil)

func NewRecords(db *sql.DB) *Records { return &Records{db: db} }

func (r *Records) Load(ctx context.Context, userID uint64) (workspace.Snapshot, error) {
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{ReadOnly: true, Isolation: sql.LevelRepeatableRead})
	if err != nil {
		return workspace.Snapshot{}, err
	}
	defer tx.Rollback()
	snapshot, err := readRecords(ctx, tx, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if err = tx.Commit(); err != nil {
		return workspace.Snapshot{}, err
	}
	return snapshot, nil
}

// Save exists for the legacy Store contract, but only permits first import.
func (r *Records) Save(ctx context.Context, userID, expected uint64, state workspace.Workspace) (workspace.Snapshot, error) {
	return r.Import(ctx, userID, expected, state)
}

func lockSettings(ctx context.Context, tx *sql.Tx, userID uint64) (bool, error) {
	// The no-op duplicate update obtains an exclusive lock immediately. A plain
	// duplicate INSERT would first take shared locks and can deadlock on upgrade.
	// NormalizeMySQLDSN disables clientFoundRows: insert=1, unchanged row=0.
	result, err := tx.ExecContext(ctx, `INSERT INTO user_settings (user_id,reduce_motion,daily_entertainment_minutes,version,server_revision) VALUES (?,FALSE,90,1,1) ON DUPLICATE KEY UPDATE user_id=VALUES(user_id)`, userID)
	if err != nil {
		return false, err
	}
	affected, err := result.RowsAffected()
	if err != nil {
		return false, err
	}
	created := affected == 1
	var version uint64
	if err := tx.QueryRowContext(ctx, `SELECT version FROM user_settings WHERE user_id=? FOR UPDATE`, userID).Scan(&version); err != nil {
		return false, err
	}
	return created, nil
}

func (r *Records) Apply(ctx context.Context, userID uint64, changes workspace.ChangeSet) (workspace.Snapshot, error) {
	if err := workspace.ValidateChanges(changes); err != nil {
		return workspace.Snapshot{}, err
	}
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
	if err != nil {
		return workspace.Snapshot{}, err
	}
	defer tx.Rollback()
	created, err := lockSettings(ctx, tx, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	base, err := readRecords(ctx, tx, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if created {
		base = workspace.EmptySnapshot()
	}
	now := time.Now().UTC().Truncate(time.Millisecond)
	candidate, err := workspace.MergeChanges(base, changes, now)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if err = persistRecords(ctx, tx, userID, base, candidate, now, false); err != nil {
		return workspace.Snapshot{}, err
	}
	saved, err := readRecords(ctx, tx, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if err = tx.Commit(); err != nil {
		return workspace.Snapshot{}, err
	}
	return saved, nil
}

func (r *Records) Import(ctx context.Context, userID, expected uint64, state workspace.Workspace) (workspace.Snapshot, error) {
	if expected != 0 {
		return workspace.Snapshot{}, &workspace.ValidationError{Field: "expectedServerRevision", Reason: "initial_import_only"}
	}
	if err := workspace.Validate(state); err != nil {
		return workspace.Snapshot{}, err
	}
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
	if err != nil {
		return workspace.Snapshot{}, err
	}
	defer tx.Rollback()
	created, err := lockSettings(ctx, tx, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if !created {
		return workspace.Snapshot{}, workspace.ErrConflict
	}
	candidate := importSnapshot(state, 1)
	if err = persistRecords(ctx, tx, userID, workspace.EmptySnapshot(), candidate, time.Now().UTC().Truncate(time.Millisecond), true); err != nil {
		return workspace.Snapshot{}, err
	}
	saved, err := readRecords(ctx, tx, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if err = tx.Commit(); err != nil {
		return workspace.Snapshot{}, err
	}
	return saved, nil
}

func importSnapshot(state workspace.Workspace, revision uint64) workspace.Snapshot {
	s := workspace.EmptySnapshot()
	if state.Habits == nil {
		state.Habits = []workspace.Habit{}
	}
	for i := range state.Habits {
		if state.Habits[i].Checkins == nil {
			state.Habits[i].Checkins = []string{}
		}
	}
	if state.Rewards == nil {
		state.Rewards = []workspace.Reward{}
	}
	s.Workspace = state
	s.ServerRevision = revision
	s.RecordVersions.Settings = 1
	for _, p := range state.Projects {
		s.RecordVersions.Projects[p.ID] = 1
	}
	for _, t := range state.Tasks {
		s.RecordVersions.Tasks[t.ID] = 1
	}
	for _, h := range state.Habits {
		s.RecordVersions.Habits[h.ID] = 1
	}
	for _, r := range state.Rewards {
		s.RecordVersions.Rewards[r.ID] = 1
	}
	return s
}

func readRecords(ctx context.Context, tx *sql.Tx, userID uint64) (workspace.Snapshot, error) {
	s := workspace.EmptySnapshot()
	err := tx.QueryRowContext(ctx, `SELECT reduce_motion,daily_entertainment_minutes,version,server_revision FROM user_settings WHERE user_id=?`, userID).Scan(&s.Workspace.Settings.ReduceMotion, &s.Workspace.Settings.DailyEntertainmentMinutes, &s.RecordVersions.Settings, &s.ServerRevision)
	if errors.Is(err, sql.ErrNoRows) {
		return s, nil
	}
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if s.ServerRevision == 0 || s.ServerRevision > workspace.MaxServerRevision || s.RecordVersions.Settings == 0 || s.RecordVersions.Settings > workspace.MaxServerRevision {
		return workspace.Snapshot{}, errors.New("invalid stored settings version")
	}
	rows, err := tx.QueryContext(ctx, `SELECT id,title,description,status,building,color,start_on,due_on,COALESCE(notes,''),version,deleted_at FROM projects WHERE user_id=? ORDER BY sort_order,id`, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	for rows.Next() {
		var p workspace.Project
		var version uint64
		var start, due, deleted sql.NullTime
		if err = rows.Scan(&p.ID, &p.Title, &p.Description, &p.Status, &p.Building, &p.Color, &start, &due, &p.Notes, &version, &deleted); err != nil {
			rows.Close()
			return workspace.Snapshot{}, err
		}
		if p.Color == "" {
			p.Color = "ocean"
		}
		p.StartOn, p.DueOn = nullableDate(start), nullableDate(due)
		if version == 0 || version > workspace.MaxServerRevision {
			rows.Close()
			return workspace.Snapshot{}, errors.New("invalid stored project version")
		}
		s.RecordVersions.Projects[p.ID] = version
		if !deleted.Valid {
			s.Workspace.Projects = append(s.Workspace.Projects, p)
		}
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return workspace.Snapshot{}, err
	}
	rows, err = tx.QueryContext(ctx, `SELECT id,project_id,parent_id,title,description,next_step,kind,status,important,urgent,category,scheduled_on,start_on,due_on,reminder_at,completed_at,version,deleted_at FROM tasks WHERE user_id=? ORDER BY sort_order,id`, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	for rows.Next() {
		var task workspace.Task
		var project, parent sql.NullString
		var scheduled, start, due, reminder, completed, deleted sql.NullTime
		var version uint64
		if err = rows.Scan(&task.ID, &project, &parent, &task.Title, &task.Description, &task.NextStep, &task.Kind, &task.Status, &task.Important, &task.Urgent, &task.Category, &scheduled, &start, &due, &reminder, &completed, &version, &deleted); err != nil {
			rows.Close()
			return workspace.Snapshot{}, err
		}
		if version == 0 || version > workspace.MaxServerRevision {
			rows.Close()
			return workspace.Snapshot{}, errors.New("invalid stored task version")
		}
		task.ProjectID, task.ParentID = nullableString(project), nullableString(parent)
		task.ScheduledOn, task.StartOn, task.DueOn = nullableDate(scheduled), nullableDate(start), nullableDate(due)
		task.ReminderAt, task.CompletedAt = nullableInstant(reminder), nullableInstant(completed)
		s.RecordVersions.Tasks[task.ID] = version
		if !deleted.Valid {
			s.Workspace.Tasks = append(s.Workspace.Tasks, task)
		}
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return workspace.Snapshot{}, err
	}
	rows, err = tx.QueryContext(ctx, `SELECT id,title,note,color,frequency,weekly_target,status,version,deleted_at FROM habits WHERE user_id=? ORDER BY sort_order,id`, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	habitIndex := map[string]int{}
	for rows.Next() {
		var h workspace.Habit
		var version uint64
		var deleted sql.NullTime
		if err = rows.Scan(&h.ID, &h.Title, &h.Note, &h.Color, &h.Frequency, &h.WeeklyTarget, &h.Status, &version, &deleted); err != nil {
			rows.Close()
			return workspace.Snapshot{}, err
		}
		if version == 0 || version > workspace.MaxServerRevision {
			rows.Close()
			return workspace.Snapshot{}, errors.New("invalid stored habit version")
		}
		h.Checkins = []string{}
		s.RecordVersions.Habits[h.ID] = version
		if !deleted.Valid {
			habitIndex[h.ID] = len(s.Workspace.Habits)
			s.Workspace.Habits = append(s.Workspace.Habits, h)
		}
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if len(habitIndex) > 0 {
		rows, err = tx.QueryContext(ctx, `SELECT habit_id,day FROM habit_checkins WHERE user_id=? ORDER BY habit_id,day`, userID)
		if err != nil {
			return workspace.Snapshot{}, err
		}
		for rows.Next() {
			var habitID string
			var day time.Time
			if err = rows.Scan(&habitID, &day); err != nil {
				rows.Close()
				return workspace.Snapshot{}, err
			}
			if idx, ok := habitIndex[habitID]; ok {
				s.Workspace.Habits[idx].Checkins = append(s.Workspace.Habits[idx].Checkins, day.Format("2006-01-02"))
			}
		}
		err = rows.Err()
		rows.Close()
		if err != nil {
			return workspace.Snapshot{}, err
		}
	}
	rows, err = tx.QueryContext(ctx, `SELECT id,title,note,target_kind,target_id,target_title,target_days,status,redeemed_on,version,deleted_at FROM rewards WHERE user_id=? ORDER BY sort_order,id`, userID)
	if err != nil {
		return workspace.Snapshot{}, err
	}
	for rows.Next() {
		var r workspace.Reward
		var targetID sql.NullString
		var targetDays sql.NullInt64
		var redeemedOn, deleted sql.NullTime
		var version uint64
		if err = rows.Scan(&r.ID, &r.Title, &r.Note, &r.TargetKind, &targetID, &r.TargetTitle, &targetDays, &r.Status, &redeemedOn, &version, &deleted); err != nil {
			rows.Close()
			return workspace.Snapshot{}, err
		}
		if version == 0 || version > workspace.MaxServerRevision {
			rows.Close()
			return workspace.Snapshot{}, errors.New("invalid stored reward version")
		}
		r.TargetID = nullableString(targetID)
		if targetDays.Valid {
			d := int(targetDays.Int64)
			r.TargetDays = &d
		}
		r.RedeemedOn = nullableDate(redeemedOn)
		s.RecordVersions.Rewards[r.ID] = version
		if !deleted.Valid {
			s.Workspace.Rewards = append(s.Workspace.Rewards, r)
		}
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return workspace.Snapshot{}, err
	}
	if err = workspace.Validate(s.Workspace); err != nil {
		return workspace.Snapshot{}, fmt.Errorf("invalid stored relational workspace: %v", err)
	}
	return s, nil
}

func nullableString(v sql.NullString) *string {
	if !v.Valid {
		return nil
	}
	value := v.String
	return &value
}
func nullableDate(v sql.NullTime) *string {
	if !v.Valid {
		return nil
	}
	value := v.Time.Format("2006-01-02")
	return &value
}
func nullableInstant(v sql.NullTime) *string {
	if !v.Valid {
		return nil
	}
	value := v.Time.UTC().Format(time.RFC3339Nano)
	return &value
}
func instantArgument(v *string) any {
	if v == nil {
		return nil
	}
	instant, _ := time.Parse(time.RFC3339Nano, *v)
	return instant.UTC().Truncate(time.Millisecond)
}

func persistRecords(ctx context.Context, tx *sql.Tx, userID uint64, base, candidate workspace.Snapshot, now time.Time, imported bool) error {
	var projectOrder, taskOrder, habitOrder, rewardOrder int64
	if err := tx.QueryRowContext(ctx, `SELECT COALESCE(MAX(sort_order)+1,0) FROM projects WHERE user_id=?`, userID).Scan(&projectOrder); err != nil {
		return err
	}
	if err := tx.QueryRowContext(ctx, `SELECT COALESCE(MAX(sort_order)+1,0) FROM tasks WHERE user_id=?`, userID).Scan(&taskOrder); err != nil {
		return err
	}
	if err := tx.QueryRowContext(ctx, `SELECT COALESCE(MAX(sort_order)+1,0) FROM habits WHERE user_id=?`, userID).Scan(&habitOrder); err != nil {
		return err
	}
	if err := tx.QueryRowContext(ctx, `SELECT COALESCE(MAX(sort_order)+1,0) FROM rewards WHERE user_id=?`, userID).Scan(&rewardOrder); err != nil {
		return err
	}
	newProjects := map[string]bool{}
	newTasks := map[string]workspace.Task{}
	oldTasks := map[string]workspace.Task{}
	for _, p := range candidate.Workspace.Projects {
		newProjects[p.ID] = true
		if candidate.RecordVersions.Projects[p.ID] == base.RecordVersions.Projects[p.ID] {
			continue
		}
		color := p.Color
		if color == "" {
			color = "ocean"
		}
		_, err := tx.ExecContext(ctx, `INSERT INTO projects (user_id,id,title,description,status,building,color,start_on,due_on,notes,version,sort_order,created_at,updated_at,deleted_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,NULL) ON DUPLICATE KEY UPDATE title=VALUES(title),description=VALUES(description),status=VALUES(status),building=VALUES(building),color=VALUES(color),start_on=VALUES(start_on),due_on=VALUES(due_on),notes=VALUES(notes),version=VALUES(version),updated_at=VALUES(updated_at),deleted_at=NULL`, userID, p.ID, p.Title, p.Description, p.Status, p.Building, color, p.StartOn, p.DueOn, p.Notes, candidate.RecordVersions.Projects[p.ID], projectOrder, now, now)
		if err != nil {
			return err
		}
		projectOrder++
	}
	for _, p := range base.Workspace.Projects {
		if !newProjects[p.ID] {
			if _, err := tx.ExecContext(ctx, `UPDATE projects SET version=?,deleted_at=?,updated_at=? WHERE user_id=? AND id=?`, candidate.RecordVersions.Projects[p.ID], now, now, userID, p.ID); err != nil {
				return err
			}
		}
	}
	for _, task := range candidate.Workspace.Tasks {
		newTasks[task.ID] = task
	}
	for _, task := range base.Workspace.Tasks {
		oldTasks[task.ID] = task
	}
	// Insert parent rows before children, while retaining original list order.
	for _, childPass := range []bool{false, true} {
		for index, task := range candidate.Workspace.Tasks {
			if (task.ParentID != nil) != childPass || candidate.RecordVersions.Tasks[task.ID] == base.RecordVersions.Tasks[task.ID] {
				continue
			}
			order := taskOrder + int64(index)
			_, err := tx.ExecContext(ctx, `INSERT INTO tasks (user_id,id,project_id,parent_id,title,description,next_step,kind,status,important,urgent,category,scheduled_on,start_on,due_on,reminder_at,completed_at,version,sort_order,created_at,updated_at,deleted_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,NULL) ON DUPLICATE KEY UPDATE project_id=VALUES(project_id),parent_id=VALUES(parent_id),title=VALUES(title),description=VALUES(description),next_step=VALUES(next_step),kind=VALUES(kind),status=VALUES(status),important=VALUES(important),urgent=VALUES(urgent),category=VALUES(category),scheduled_on=VALUES(scheduled_on),start_on=VALUES(start_on),due_on=VALUES(due_on),reminder_at=VALUES(reminder_at),completed_at=VALUES(completed_at),version=VALUES(version),updated_at=VALUES(updated_at),deleted_at=NULL`, userID, task.ID, task.ProjectID, task.ParentID, task.Title, task.Description, task.NextStep, task.Kind, task.Status, task.Important, task.Urgent, task.Category, task.ScheduledOn, task.StartOn, task.DueOn, instantArgument(task.ReminderAt), instantArgument(task.CompletedAt), candidate.RecordVersions.Tasks[task.ID], order, now, now)
			if err != nil {
				return err
			}
		}
	}
	for _, task := range base.Workspace.Tasks {
		if _, exists := newTasks[task.ID]; !exists {
			if _, err := tx.ExecContext(ctx, `UPDATE tasks SET version=?,deleted_at=?,updated_at=? WHERE user_id=? AND id=?`, candidate.RecordVersions.Tasks[task.ID], now, now, userID, task.ID); err != nil {
				return err
			}
		}
	}
	for id, version := range candidate.RecordVersions.Tasks {
		if version == base.RecordVersions.Tasks[id] {
			continue
		}
		var before, after *workspace.Task
		if t, exists := oldTasks[id]; exists {
			before = &t
		}
		if t, exists := newTasks[id]; exists {
			after = &t
		}
		if err := writeTaskEvents(ctx, tx, userID, id, version, before, after, base.RecordVersions.Tasks[id] != 0, imported, now); err != nil {
			return err
		}
	}
	newHabits := map[string]bool{}
	for _, h := range candidate.Workspace.Habits {
		newHabits[h.ID] = true
		if candidate.RecordVersions.Habits[h.ID] == base.RecordVersions.Habits[h.ID] {
			continue
		}
		_, err := tx.ExecContext(ctx, `INSERT INTO habits (user_id,id,title,note,color,frequency,weekly_target,status,version,sort_order,created_at,updated_at,deleted_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,NULL) ON DUPLICATE KEY UPDATE title=VALUES(title),note=VALUES(note),color=VALUES(color),frequency=VALUES(frequency),weekly_target=VALUES(weekly_target),status=VALUES(status),version=VALUES(version),updated_at=VALUES(updated_at),deleted_at=NULL`, userID, h.ID, h.Title, h.Note, h.Color, h.Frequency, h.WeeklyTarget, h.Status, candidate.RecordVersions.Habits[h.ID], habitOrder, now, now)
		if err != nil {
			return err
		}
		habitOrder++
		if _, err := tx.ExecContext(ctx, `DELETE FROM habit_checkins WHERE user_id=? AND habit_id=?`, userID, h.ID); err != nil {
			return err
		}
		for _, day := range h.Checkins {
			if _, err := tx.ExecContext(ctx, `INSERT INTO habit_checkins (user_id,habit_id,day,created_at) VALUES (?,?,?,?)`, userID, h.ID, day, now); err != nil {
				return err
			}
		}
	}
	for _, h := range base.Workspace.Habits {
		if !newHabits[h.ID] {
			if _, err := tx.ExecContext(ctx, `UPDATE habits SET version=?,deleted_at=?,updated_at=? WHERE user_id=? AND id=?`, candidate.RecordVersions.Habits[h.ID], now, now, userID, h.ID); err != nil {
				return err
			}
		}
	}
	newRewards := map[string]bool{}
	for _, r := range candidate.Workspace.Rewards {
		newRewards[r.ID] = true
		if candidate.RecordVersions.Rewards[r.ID] == base.RecordVersions.Rewards[r.ID] {
			continue
		}
		_, err := tx.ExecContext(ctx, `INSERT INTO rewards (user_id,id,title,note,target_kind,target_id,target_title,target_days,status,redeemed_on,version,sort_order,created_at,updated_at,deleted_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,NULL) ON DUPLICATE KEY UPDATE title=VALUES(title),note=VALUES(note),target_kind=VALUES(target_kind),target_id=VALUES(target_id),target_title=VALUES(target_title),target_days=VALUES(target_days),status=VALUES(status),redeemed_on=VALUES(redeemed_on),version=VALUES(version),updated_at=VALUES(updated_at),deleted_at=NULL`, userID, r.ID, r.Title, r.Note, r.TargetKind, r.TargetID, r.TargetTitle, r.TargetDays, r.Status, r.RedeemedOn, candidate.RecordVersions.Rewards[r.ID], rewardOrder, now, now)
		if err != nil {
			return err
		}
		rewardOrder++
	}
	for _, r := range base.Workspace.Rewards {
		if !newRewards[r.ID] {
			if _, err := tx.ExecContext(ctx, `UPDATE rewards SET version=?,deleted_at=?,updated_at=? WHERE user_id=? AND id=?`, candidate.RecordVersions.Rewards[r.ID], now, now, userID, r.ID); err != nil {
				return err
			}
		}
	}
	_, err := tx.ExecContext(ctx, `UPDATE user_settings SET reduce_motion=?,daily_entertainment_minutes=?,version=?,server_revision=?,updated_at=? WHERE user_id=?`, candidate.Workspace.Settings.ReduceMotion, candidate.Workspace.Settings.DailyEntertainmentMinutes, candidate.RecordVersions.Settings, candidate.ServerRevision, now, userID)
	return err
}

func taskEventTypes(before, after *workspace.Task, existed, imported bool) []string {
	if imported {
		return []string{"imported"}
	}
	if after == nil {
		return []string{"deleted"}
	}
	if before == nil {
		if existed {
			return []string{"restored"}
		}
		return []string{"created"}
	}
	if reflect.DeepEqual(before, after) {
		return nil
	}
	types := []string{"updated"}
	if before.Status != "done" && after.Status == "done" {
		types = append(types, "completed")
	}
	if before.Status == "done" && after.Status != "done" {
		types = append(types, "reopened")
	}
	if !reflect.DeepEqual(before.ScheduledOn, after.ScheduledOn) || !reflect.DeepEqual(before.StartOn, after.StartOn) || !reflect.DeepEqual(before.DueOn, after.DueOn) || !reflect.DeepEqual(before.ReminderAt, after.ReminderAt) {
		types = append(types, "rescheduled")
	}
	return types
}

func writeTaskEvents(ctx context.Context, tx *sql.Tx, userID uint64, id string, version uint64, before, after *workspace.Task, existed, imported bool, now time.Time) error {
	current := after
	if current == nil {
		current = before
	}
	details, err := json.Marshal(struct {
		Before    *workspace.Task `json:"before"`
		After     *workspace.Task `json:"after"`
		ProjectID *string         `json:"projectId"`
		Category  string          `json:"category"`
	}{before, after, current.ProjectID, current.Category})
	if err != nil {
		return err
	}
	for _, event := range taskEventTypes(before, after, existed, imported) {
		if _, err := tx.ExecContext(ctx, `INSERT INTO task_events (user_id,task_id,event_type,task_version,occurred_at,details) VALUES (?,?,?,?,?,?)`, userID, id, event, version, now, details); err != nil {
			return err
		}
	}
	return nil
}

// MigrateLegacy preserves snapshots as backups and never overwrites an account
// with initialized relational data. Any invalid account blocks application boot.
func (r *Records) MigrateLegacy(ctx context.Context) error {
	rows, err := r.db.QueryContext(ctx, `SELECT user_id FROM workspaces ORDER BY user_id`)
	if err != nil {
		return err
	}
	var ids []uint64
	for rows.Next() {
		var id uint64
		if err = rows.Scan(&id); err != nil {
			rows.Close()
			return err
		}
		ids = append(ids, id)
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return err
	}
	for _, id := range ids {
		if err := r.migrateAccount(ctx, id); err != nil {
			return fmt.Errorf("migrate legacy workspace for user %d: %w", id, err)
		}
	}
	return nil
}

func (r *Records) migrateAccount(ctx context.Context, userID uint64) error {
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
	if err != nil {
		return err
	}
	defer tx.Rollback()
	created, err := lockSettings(ctx, tx, userID)
	if err != nil {
		return err
	}
	if !created {
		return tx.Commit()
	}
	var payload []byte
	var revision uint64
	if err = tx.QueryRowContext(ctx, `SELECT snapshot,server_revision FROM workspaces WHERE user_id=? FOR UPDATE`, userID).Scan(&payload, &revision); err != nil {
		return err
	}
	if revision == 0 || revision > workspace.MaxServerRevision {
		return errors.New("invalid legacy revision")
	}
	var state workspace.Workspace
	if err = json.Unmarshal(payload, &state); err != nil {
		return err
	}
	if err = workspace.Validate(state); err != nil {
		return err
	}
	if err = persistRecords(ctx, tx, userID, workspace.EmptySnapshot(), importSnapshot(state, revision), time.Now().UTC().Truncate(time.Millisecond), true); err != nil {
		return err
	}
	if _, err = readRecords(ctx, tx, userID); err != nil {
		return err
	}
	return tx.Commit()
}
