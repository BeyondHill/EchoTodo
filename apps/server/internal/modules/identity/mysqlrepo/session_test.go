package mysqlrepo

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"io"
	"strings"
	"testing"
	"time"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
)

type sqlStep struct {
	operation, fragment string
	values              []driver.Value
	err                 error
}
type scriptedConnector struct {
	t     *testing.T
	steps []sqlStep
}

func (s *scriptedConnector) take(op, query string) sqlStep {
	s.t.Helper()
	if len(s.steps) == 0 {
		s.t.Fatalf("unexpected %s %s", op, query)
	}
	step := s.steps[0]
	s.steps = s.steps[1:]
	if step.operation != op || !strings.Contains(query, step.fragment) {
		s.t.Fatalf("got %s %s, want %s %s", op, query, step.operation, step.fragment)
	}
	return step
}
func (s *scriptedConnector) Connect(context.Context) (driver.Conn, error) {
	return &scriptedConn{s}, nil
}
func (s *scriptedConnector) Driver() driver.Driver { return unusedDriver{} }

type unusedDriver struct{}

func (unusedDriver) Open(string) (driver.Conn, error) { return nil, errors.New("unused") }

type scriptedConn struct{ s *scriptedConnector }

func (c *scriptedConn) Prepare(string) (driver.Stmt, error) {
	return nil, errors.New("unexpected prepare")
}
func (c *scriptedConn) Close() error { return nil }
func (c *scriptedConn) Begin() (driver.Tx, error) {
	return c.BeginTx(context.Background(), driver.TxOptions{})
}
func (c *scriptedConn) BeginTx(context.Context, driver.TxOptions) (driver.Tx, error) {
	step := c.s.take("begin", "")
	return scriptedTx{c.s}, step.err
}
func (c *scriptedConn) ExecContext(_ context.Context, q string, _ []driver.NamedValue) (driver.Result, error) {
	step := c.s.take("exec", q)
	return driver.RowsAffected(1), step.err
}
func (c *scriptedConn) QueryContext(_ context.Context, q string, _ []driver.NamedValue) (driver.Rows, error) {
	step := c.s.take("query", q)
	if step.err != nil {
		return nil, step.err
	}
	return &scriptedRows{values: step.values}, nil
}

type scriptedTx struct{ s *scriptedConnector }

func (t scriptedTx) Commit() error   { return t.s.take("commit", "").err }
func (t scriptedTx) Rollback() error { return t.s.take("rollback", "").err }

type scriptedRows struct {
	values []driver.Value
	done   bool
}

func (r *scriptedRows) Columns() []string {
	cols := make([]string, len(r.values))
	for i := range cols {
		cols[i] = "column"
	}
	return cols
}
func (r *scriptedRows) Close() error { return nil }
func (r *scriptedRows) Next(dest []driver.Value) error {
	if r.done {
		return io.EOF
	}
	copy(dest, r.values)
	r.done = true
	return nil
}
func scriptedDB(t *testing.T, steps ...sqlStep) *sql.DB {
	t.Helper()
	connector := &scriptedConnector{t: t, steps: steps}
	db := sql.OpenDB(connector)
	t.Cleanup(func() {
		_ = db.Close()
		if len(connector.steps) > 0 {
			t.Errorf("unused steps: %+v", connector.steps)
		}
	})
	return db
}

func TestSessionCreateRollsBackPartialFailure(t *testing.T) {
	failure := errors.New("disk unavailable")
	db := scriptedDB(t, sqlStep{operation: "begin"}, sqlStep{operation: "exec", fragment: "INSERT INTO session_families"}, sqlStep{operation: "exec", fragment: "INSERT INTO sessions", err: failure}, sqlStep{operation: "rollback"})
	err := NewSessions(db).CreateSession(context.Background(), identity.RefreshSession{FamilyID: strings.Repeat("a", 32), UserID: 1, ExpiresAt: time.Now().Add(time.Hour)})
	if !errors.Is(err, failure) {
		t.Fatalf("CreateSession: %v", err)
	}
}
func TestRotationLocksFamilyBeforeTokenAndPreservesExpiry(t *testing.T) {
	expiry := time.Now().UTC().Add(time.Hour).Truncate(time.Millisecond)
	hash := [32]byte{1}
	next := [32]byte{2}
	family := strings.Repeat("a", 32)
	db := scriptedDB(t,
		sqlStep{operation: "query", fragment: "GetRefreshSessionByHash", values: []driver.Value{hash[:], family, int64(1), expiry, false, false}},
		sqlStep{operation: "begin"},
		sqlStep{operation: "query", fragment: "GetSessionFamilyForUpdate", values: []driver.Value{family, int64(1), expiry, false}},
		sqlStep{operation: "query", fragment: "GetRefreshSessionForUpdate", values: []driver.Value{hash[:], family, int64(1), expiry, false, false}},
		sqlStep{operation: "exec", fragment: "MarkRefreshSessionRotated"}, sqlStep{operation: "exec", fragment: "CreateRefreshSession"}, sqlStep{operation: "commit"})
	result, err := NewSessions(db).RotateSession(context.Background(), hash, next, time.Now().UTC())
	if err != nil || result.TokenHash != next || result.FamilyID != family || result.UserID != 1 || !result.ExpiresAt.Equal(expiry) {
		t.Fatalf("RotateSession: %+v %v", result, err)
	}
}
func TestReplayCommitsFamilyRevocationBeforeReturningUnauthorized(t *testing.T) {
	expiry := time.Now().UTC().Add(time.Hour)
	hash := [32]byte{1}
	family := strings.Repeat("a", 32)
	db := scriptedDB(t,
		sqlStep{operation: "query", fragment: "GetRefreshSessionByHash", values: []driver.Value{hash[:], family, int64(1), expiry, true, false}},
		sqlStep{operation: "begin"}, sqlStep{operation: "query", fragment: "GetSessionFamilyForUpdate", values: []driver.Value{family, int64(1), expiry, false}},
		sqlStep{operation: "query", fragment: "GetRefreshSessionForUpdate", values: []driver.Value{hash[:], family, int64(1), expiry, true, false}},
		sqlStep{operation: "exec", fragment: "RevokeSessionFamily"}, sqlStep{operation: "exec", fragment: "RevokeRefreshSessions"}, sqlStep{operation: "commit"})
	if _, err := NewSessions(db).RotateSession(context.Background(), hash, [32]byte{2}, time.Now().UTC()); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("replay: %v", err)
	}
}
func TestLogoutRevokesFamilyAndRowsAtomically(t *testing.T) {
	db := scriptedDB(t, sqlStep{operation: "begin"}, sqlStep{operation: "exec", fragment: "RevokeSessionFamily"}, sqlStep{operation: "exec", fragment: "RevokeRefreshSessions"}, sqlStep{operation: "commit"})
	if err := NewSessions(db).RevokeFamily(context.Background(), 1, strings.Repeat("a", 32)); err != nil {
		t.Fatal(err)
	}
}

func TestRotationRejectsRevokedAndExpiredFamilies(t *testing.T) {
	now := time.Now().UTC()
	hash := [32]byte{1}
	family := strings.Repeat("a", 32)
	for _, tt := range []struct {
		name    string
		expires time.Time
		revoked bool
	}{{"revoked", now.Add(time.Hour), true}, {"expired", now.Add(-time.Second), false}} {
		t.Run(tt.name, func(t *testing.T) {
			db := scriptedDB(t, sqlStep{operation: "query", fragment: "GetRefreshSessionByHash", values: []driver.Value{hash[:], family, int64(1), tt.expires, false, false}}, sqlStep{operation: "begin"}, sqlStep{operation: "query", fragment: "GetSessionFamilyForUpdate", values: []driver.Value{family, int64(1), tt.expires, tt.revoked}}, sqlStep{operation: "query", fragment: "GetRefreshSessionForUpdate", values: []driver.Value{hash[:], family, int64(1), tt.expires, false, false}}, sqlStep{operation: "rollback"})
			if _, err := NewSessions(db).RotateSession(context.Background(), hash, [32]byte{2}, now); !errors.Is(err, identity.ErrUnauthenticated) {
				t.Fatalf("invalid family rotation: %v", err)
			}
		})
	}
}

func TestReplayRevocationCommitFailurePropagatesStorageError(t *testing.T) {
	expiry := time.Now().UTC().Add(time.Hour)
	hash := [32]byte{1}
	family := strings.Repeat("a", 32)
	failure := errors.New("commit failed")
	db := scriptedDB(t, sqlStep{operation: "query", fragment: "GetRefreshSessionByHash", values: []driver.Value{hash[:], family, int64(1), expiry, true, false}}, sqlStep{operation: "begin"}, sqlStep{operation: "query", fragment: "GetSessionFamilyForUpdate", values: []driver.Value{family, int64(1), expiry, false}}, sqlStep{operation: "query", fragment: "GetRefreshSessionForUpdate", values: []driver.Value{hash[:], family, int64(1), expiry, true, false}}, sqlStep{operation: "exec", fragment: "RevokeSessionFamily"}, sqlStep{operation: "exec", fragment: "RevokeRefreshSessions"}, sqlStep{operation: "commit", err: failure})
	if _, err := NewSessions(db).RotateSession(context.Background(), hash, [32]byte{2}, time.Now().UTC()); !errors.Is(err, failure) {
		t.Fatalf("revocation persistence failure: %v", err)
	}
}
