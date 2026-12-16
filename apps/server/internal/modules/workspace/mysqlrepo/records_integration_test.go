package mysqlrepo

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"reflect"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/go-sql-driver/mysql"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/database"
)

// Opt-in only: this suite creates fixtures in an explicitly disposable _test
// database. The caller owns database/container cleanup; no business data is deleted.
func TestRecordsMySQLIntegration(t *testing.T) {
	raw := os.Getenv("ECHOTODO_TEST_MYSQL_DSN")
	if raw == "" {
		t.Skip("ECHOTODO_TEST_MYSQL_DSN not set")
	}
	cfg, err := mysql.ParseDSN(raw)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasSuffix(cfg.DBName, "_test") {
		t.Fatal("integration database must end in _test")
	}
	dsn, err := database.NormalizeMySQLDSN(raw)
	if err != nil {
		t.Fatal(err)
	}
	db, err := sql.Open("mysql", dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	db.SetMaxOpenConns(10)
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	if err := db.PingContext(ctx); err != nil {
		t.Fatal(err)
	}
	repo := NewRecords(db)
	var sequence atomic.Uint64
	user := func() uint64 {
		t.Helper()
		name := fmt.Sprintf("records_%d_%d", time.Now().UnixNano(), sequence.Add(1))
		result, err := db.ExecContext(ctx, `INSERT INTO users (username,password_hash) VALUES (?,?)`, name, "integration-fixture")
		if err != nil {
			t.Fatal(err)
		}
		id, err := result.LastInsertId()
		if err != nil {
			t.Fatal(err)
		}
		return uint64(id)
	}
	state := func() workspace.Workspace {
		w := workspace.EmptyWorkspace()
		w.Tasks = []workspace.Task{{ID: "a", Title: "A", Kind: "task", Status: "todo", Category: "work"}, {ID: "b", Title: "B", Kind: "task", Status: "todo", Category: "life"}}
		return w
	}
	change := func(task workspace.Task, expected uint64) workspace.ChangeSet {
		return workspace.ChangeSet{Projects: []workspace.ProjectChange{}, Tasks: []workspace.TaskChange{{ID: task.ID, ExpectedVersion: expected, Value: &task}}}
	}
	events := func(id uint64) int {
		t.Helper()
		var count int
		if err := db.QueryRowContext(ctx, `SELECT COUNT(*) FROM task_events WHERE user_id=?`, id).Scan(&count); err != nil {
			t.Fatal(err)
		}
		return count
	}

	t.Run("empty initialization and account isolation", func(t *testing.T) {
		first, second := user(), user()
		empty, err := repo.Load(ctx, first)
		if err != nil || empty.ServerRevision != 0 || empty.RecordVersions.Settings != 0 || len(empty.RecordVersions.Tasks) != 0 {
			t.Fatalf("empty: %#v %v", empty, err)
		}
		a, b := state(), state()
		b.Tasks[0].Title = "other owner"
		if _, err = repo.Import(ctx, first, 0, a); err != nil {
			t.Fatal(err)
		}
		if _, err = repo.Import(ctx, second, 0, b); err != nil {
			t.Fatal(err)
		}
		loaded, err := repo.Load(ctx, first)
		if err != nil || loaded.Workspace.Tasks[0].Title != "A" {
			t.Fatalf("account isolation: %#v %v", loaded, err)
		}
		if _, err = repo.Import(ctx, first, 0, workspace.EmptyWorkspace()); !errors.Is(err, workspace.ErrConflict) {
			t.Fatalf("repeat import: %v", err)
		}
		third := user()
		if _, err = repo.Import(ctx, third, 0, workspace.EmptyWorkspace()); err != nil {
			t.Fatal(err)
		}
		if _, err = repo.Import(ctx, third, 0, workspace.EmptyWorkspace()); !errors.Is(err, workspace.ErrConflict) {
			t.Fatalf("repeat empty import: %v", err)
		}
	})

	t.Run("independent tasks truly concurrently commit", func(t *testing.T) {
		id := user()
		initial, err := repo.Import(ctx, id, 0, state())
		if err != nil {
			t.Fatal(err)
		}
		start := make(chan struct{})
		results := make(chan error, 2)
		for _, task := range initial.Workspace.Tasks {
			task.Title += " changed"
			go func(task workspace.Task) { <-start; _, err := repo.Apply(ctx, id, change(task, 1)); results <- err }(task)
		}
		close(start)
		for range 2 {
			if err := <-results; err != nil {
				t.Fatalf("independent write: %v", err)
			}
		}
		loaded, err := repo.Load(ctx, id)
		if err != nil || loaded.ServerRevision != 3 || loaded.RecordVersions.Tasks["a"] != 2 || loaded.RecordVersions.Tasks["b"] != 2 || events(id) != 4 {
			t.Fatalf("independent result: %#v %v", loaded, err)
		}
	})

	t.Run("same task conflict rolls back complete batch and events", func(t *testing.T) {
		id := user()
		initial, err := repo.Import(ctx, id, 0, state())
		if err != nil {
			t.Fatal(err)
		}
		start := make(chan struct{})
		results := make(chan error, 2)
		for i := range 2 {
			task := initial.Workspace.Tasks[0]
			task.Title = fmt.Sprintf("candidate %d", i)
			extra := task
			extra.ID = fmt.Sprintf("side%d", i)
			changes := change(task, 1)
			changes.Tasks = append(changes.Tasks, workspace.TaskChange{ID: extra.ID, Value: &extra})
			go func(c workspace.ChangeSet) { <-start; _, err := repo.Apply(ctx, id, c); results <- err }(changes)
		}
		close(start)
		success, conflicts := 0, 0
		for range 2 {
			err := <-results
			if err == nil {
				success++
			} else if errors.Is(err, workspace.ErrConflict) {
				conflicts++
			} else {
				t.Fatal(err)
			}
		}
		loaded, err := repo.Load(ctx, id)
		if success != 1 || conflicts != 1 || err != nil || loaded.ServerRevision != 2 || len(loaded.Workspace.Tasks) != 3 || events(id) != 4 {
			t.Fatalf("atomic conflict success=%d conflict=%d: %#v %v", success, conflicts, loaded, err)
		}
	})

	t.Run("parent status and real history committed together", func(t *testing.T) {
		id := user()
		w := state()
		w.Tasks[0].Kind = "stage"
		parent := "a"
		w.Tasks[1].ParentID = &parent
		if _, err := repo.Import(ctx, id, 0, w); err != nil {
			t.Fatal(err)
		}
		task := w.Tasks[1]
		completedAt := "2026-10-11T03:00:00.123Z"
		task.Status = "done"
		task.CompletedAt = &completedAt
		saved, err := repo.Apply(ctx, id, change(task, 1))
		if err != nil || saved.Workspace.Tasks[0].Status != "done" || saved.RecordVersions.Tasks["a"] != 2 || saved.RecordVersions.Tasks["b"] != 2 || *saved.Workspace.Tasks[0].CompletedAt != completedAt {
			t.Fatalf("derived parent: %#v %v", saved, err)
		}
		var completed int
		if err = db.QueryRowContext(ctx, `SELECT COUNT(*) FROM task_events WHERE user_id=? AND event_type='completed'`, id).Scan(&completed); err != nil || completed != 2 {
			t.Fatalf("completion history count=%d: %v", completed, err)
		}
		task.Status = "todo"
		task.CompletedAt = nil
		saved, err = repo.Apply(ctx, id, change(task, 2))
		if err != nil || saved.Workspace.Tasks[0].Status != "todo" || saved.Workspace.Tasks[0].CompletedAt != nil {
			t.Fatalf("reopened parent: %#v %v", saved, err)
		}
		var reopened int
		if err = db.QueryRowContext(ctx, `SELECT COUNT(*) FROM task_events WHERE user_id=? AND event_type='reopened'`, id).Scan(&reopened); err != nil || reopened != 2 {
			t.Fatalf("reopen history count=%d: %v", reopened, err)
		}
	})

	t.Run("soft deletion explicit restoration and invalid references", func(t *testing.T) {
		id := user()
		w := state()
		if _, err := repo.Import(ctx, id, 0, w); err != nil {
			t.Fatal(err)
		}
		deletion := workspace.ChangeSet{Projects: []workspace.ProjectChange{}, Tasks: []workspace.TaskChange{{ID: "a", ExpectedVersion: 1}}}
		saved, err := repo.Apply(ctx, id, deletion)
		if err != nil || len(saved.Workspace.Tasks) != 1 || saved.RecordVersions.Tasks["a"] != 2 {
			t.Fatalf("delete: %#v %v", saved, err)
		}
		if _, err = repo.Apply(ctx, id, change(w.Tasks[0], 0)); !errors.Is(err, workspace.ErrConflict) {
			t.Fatalf("restore missing version: %v", err)
		}
		saved, err = repo.Apply(ctx, id, change(w.Tasks[0], 2))
		if err != nil || saved.RecordVersions.Tasks["a"] != 3 || len(saved.Workspace.Tasks) != 2 {
			t.Fatalf("restore: %#v %v", saved, err)
		}
		priorEvents := events(id)
		bad := w.Tasks[0]
		missing := "foreign-project"
		bad.ProjectID = &missing
		if _, err = repo.Apply(ctx, id, change(bad, 3)); !errors.Is(err, workspace.ErrInvalidWorkspace) {
			t.Fatalf("invalid reference: %v", err)
		}
		loaded, err := repo.Load(ctx, id)
		if err != nil || loaded.ServerRevision != saved.ServerRevision || events(id) != priorEvents {
			t.Fatalf("invalid batch changed persisted state: %#v %v", loaded, err)
		}
	})

	t.Run("case and trailing space IDs do not collide", func(t *testing.T) {
		id := user()
		w := state()
		w.Tasks[1].ID = "a "
		extra := w.Tasks[0]
		extra.ID = "A"
		w.Tasks = append(w.Tasks, extra)
		saved, err := repo.Import(ctx, id, 0, w)
		if err != nil || len(saved.Workspace.Tasks) != 3 || len(saved.RecordVersions.Tasks) != 3 {
			t.Fatalf("distinct IDs: %#v %v", saved, err)
		}
	})

	t.Run("legacy migration reentrant preserves completion and snapshot", func(t *testing.T) {
		id := user()
		w := state()
		w.Tasks[1].ID = "a "
		completedAt := "2026-10-10T05:00:00.123Z"
		w.Tasks[0].Status = "done"
		w.Tasks[0].CompletedAt = &completedAt
		payload, _ := json.Marshal(w)
		if _, err := db.ExecContext(ctx, `INSERT INTO workspaces (user_id,server_revision,snapshot) VALUES (?,7,?)`, id, payload); err != nil {
			t.Fatal(err)
		}
		if err := repo.MigrateLegacy(ctx); err != nil {
			t.Fatal(err)
		}
		if err := repo.MigrateLegacy(ctx); err != nil {
			t.Fatal(err)
		}
		loaded, err := repo.Load(ctx, id)
		if err != nil || loaded.ServerRevision != 7 || !reflect.DeepEqual(loaded.Workspace, w) || events(id) != 2 {
			t.Fatalf("migration: %#v %v", loaded, err)
		}
		var completed int
		if err := db.QueryRowContext(ctx, `SELECT COUNT(*) FROM task_events WHERE user_id=? AND event_type='completed'`, id).Scan(&completed); err != nil || completed != 0 {
			t.Fatalf("import invented completion: %d %v", completed, err)
		}
		var retained []byte
		if err := db.QueryRowContext(ctx, `SELECT snapshot FROM workspaces WHERE user_id=?`, id).Scan(&retained); err != nil {
			t.Fatal(err)
		}
		var backup workspace.Workspace
		if err := json.Unmarshal(retained, &backup); err != nil || !reflect.DeepEqual(backup, w) {
			t.Fatalf("old snapshot changed: %v", err)
		}
	})

	t.Run("invalid legacy account blocks migration without initializing", func(t *testing.T) {
		id := user()
		payload := `{"schemaVersion":2,"projects":[],"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}`
		if _, err := db.ExecContext(ctx, `INSERT INTO workspaces (user_id,server_revision,snapshot) VALUES (?,1,?)`, id, payload); err != nil {
			t.Fatal(err)
		}
		// Keep the opt-in suite re-runnable in the same disposable database without
		// deleting fixtures or leaving an invalid legacy account to block later runs.
		t.Cleanup(func() {
			valid, _ := json.Marshal(workspace.EmptyWorkspace())
			if _, err := db.ExecContext(context.Background(), `UPDATE workspaces SET snapshot=? WHERE user_id=?`, valid, id); err != nil {
				t.Error(err)
			}
		})
		if err := repo.MigrateLegacy(ctx); err == nil {
			t.Fatal("invalid legacy account must fail migration")
		}
		var count int
		if err := db.QueryRowContext(ctx, `SELECT COUNT(*) FROM user_settings WHERE user_id=?`, id).Scan(&count); err != nil || count != 0 {
			t.Fatalf("invalid migration left settings: %d %v", count, err)
		}
	})
}
