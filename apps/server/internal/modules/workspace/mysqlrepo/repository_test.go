package mysqlrepo

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"encoding/json"
	"errors"
	"io"
	"strings"
	"testing"
	"time"

	"github.com/go-sql-driver/mysql"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
)

// stubDB is an external database boundary double, not an actual MySQL server.
type stubDB struct {
	query        string
	args         []driver.NamedValue
	execs, reads int
	affected     int64
	execErr      error
	values       []driver.Value
}

func (d *stubDB) Connect(context.Context) (driver.Conn, error) { return &stubConn{db: d}, nil }
func (d *stubDB) Driver() driver.Driver                        { return stubDriver{db: d} }

type stubDriver struct{ db *stubDB }

func (d stubDriver) Open(string) (driver.Conn, error) { return &stubConn{db: d.db}, nil }

type stubConn struct{ db *stubDB }

func (c *stubConn) Prepare(string) (driver.Stmt, error) { return nil, errors.New("unexpected prepare") }
func (c *stubConn) Close() error                        { return nil }
func (c *stubConn) Begin() (driver.Tx, error)           { return nil, errors.New("unexpected transaction") }
func (c *stubConn) ExecContext(_ context.Context, q string, args []driver.NamedValue) (driver.Result, error) {
	c.db.execs++
	c.db.query = q
	c.db.args = args
	return driver.RowsAffected(c.db.affected), c.db.execErr
}
func (c *stubConn) QueryContext(_ context.Context, q string, args []driver.NamedValue) (driver.Rows, error) {
	c.db.reads++
	c.db.query = q
	c.db.args = args
	return &stubRows{values: c.db.values}, nil
}

type stubRows struct {
	values []driver.Value
	read   bool
}

func (*stubRows) Columns() []string {
	return []string{"user_id", "server_revision", "snapshot", "updated_at"}
}
func (*stubRows) Close() error { return nil }
func (r *stubRows) Next(values []driver.Value) error {
	if r.read || r.values == nil {
		return io.EOF
	}
	r.read = true
	copy(values, r.values)
	return nil
}
func repositoryFor(t *testing.T, boundary *stubDB) *Repository {
	t.Helper()
	db := sql.OpenDB(boundary)
	t.Cleanup(func() { _ = db.Close() })
	return New(db)
}

func TestRepositorySaveReturnsCandidateWithoutRead(t *testing.T) {
	for _, revision := range []uint64{0, 7} {
		t.Run(map[uint64]string{0: "initialize", 7: "update"}[revision], func(t *testing.T) {
			boundary := &stubDB{affected: 1}
			repo := repositoryFor(t, boundary)
			state := workspace.EmptyWorkspace()
			saved, err := repo.Save(context.Background(), 42, revision, state)
			if err != nil || saved.ServerRevision != revision+1 || saved.Workspace.SchemaVersion != 1 || saved.Workspace.Tasks == nil {
				t.Fatalf("save: %#v %v", saved, err)
			}
			if boundary.execs != 1 || boundary.reads != 0 {
				t.Fatalf("save must issue one write and no read: writes %d reads %d", boundary.execs, boundary.reads)
			}
			if revision == 0 {
				if !strings.Contains(boundary.query, "INSERT INTO workspaces") || boundary.args[0].Value != int64(42) || boundary.args[1].Value != int64(1) {
					t.Fatalf("initial write arguments %#v", boundary.args)
				}
			} else {
				if !strings.Contains(boundary.query, "WHERE user_id = ? AND server_revision = ?") || boundary.args[1].Value != int64(8) || boundary.args[2].Value != int64(42) || boundary.args[3].Value != int64(7) {
					t.Fatalf("CAS arguments %#v", boundary.args)
				}
			}
		})
	}
}

func TestRepositorySaveConflictAndPersistenceFailure(t *testing.T) {
	databaseFailure := errors.New("write unavailable")
	for _, tc := range []struct {
		name        string
		expected    uint64
		affected    int64
		dbErr, want error
	}{{"initial-race", 0, 0, &mysql.MySQLError{Number: 1062}, workspace.ErrConflict}, {"old-revision", 2, 0, nil, workspace.ErrConflict}, {"failure", 2, 0, databaseFailure, databaseFailure}} {
		t.Run(tc.name, func(t *testing.T) {
			repo := repositoryFor(t, &stubDB{affected: tc.affected, execErr: tc.dbErr})
			saved, err := repo.Save(context.Background(), 42, tc.expected, workspace.EmptyWorkspace())
			if !errors.Is(err, tc.want) || saved.ServerRevision != 0 {
				t.Fatalf("failure must not return incremented snapshot: %#v %v", saved, err)
			}
		})
	}
}

func TestRepositoryLoadSnapshotAndNotFound(t *testing.T) {
	payload, _ := json.Marshal(workspace.EmptyWorkspace())
	boundary := &stubDB{values: []driver.Value{int64(42), int64(8), payload, time.Now()}}
	loaded, err := repositoryFor(t, boundary).Load(context.Background(), 42)
	if err != nil || loaded.ServerRevision != 8 || loaded.Workspace.SchemaVersion != 1 || loaded.Workspace.Tasks == nil {
		t.Fatalf("load: %#v %v", loaded, err)
	}
	if boundary.args[0].Value != int64(42) {
		t.Fatalf("wrong user query: %#v", boundary.args)
	}
	_, err = repositoryFor(t, &stubDB{}).Load(context.Background(), 43)
	if !errors.Is(err, workspace.ErrNotFound) {
		t.Fatalf("not found: %v", err)
	}
}

func TestRepositoryLoadRejectsCorruptStoredSnapshot(t *testing.T) {
	for _, payload := range []string{`{`, `{"schemaVersion":2,"projects":[],"tasks":[],"settings":{"dailyEntertainmentMinutes":90}}`} {
		repo := repositoryFor(t, &stubDB{values: []driver.Value{int64(42), int64(8), []byte(payload), time.Now()}})
		if _, err := repo.Load(context.Background(), 42); err == nil {
			t.Fatal("corrupt snapshot was accepted")
		}
	}
}
