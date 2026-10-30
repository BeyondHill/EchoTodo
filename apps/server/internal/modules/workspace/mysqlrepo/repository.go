package mysqlrepo

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"

	"github.com/go-sql-driver/mysql"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/database"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/database/sqlc"
)

type Repository struct{ queries *sqlc.Queries }

var _ workspace.Store = (*Repository)(nil)

func New(exec database.DBTX) *Repository { return &Repository{queries: sqlc.New(exec)} }

func (r *Repository) Load(ctx context.Context, userID uint64) (workspace.Snapshot, error) {
	row, err := r.queries.GetWorkspace(ctx, userID)
	if errors.Is(err, sql.ErrNoRows) {
		return workspace.Snapshot{}, workspace.ErrNotFound
	}
	if err != nil {
		return workspace.Snapshot{}, fmt.Errorf("load workspace: %w", err)
	}
	if row.ServerRevision == 0 || row.ServerRevision > workspace.MaxServerRevision {
		return workspace.Snapshot{}, errors.New("invalid stored workspace revision")
	}
	var state workspace.Workspace
	if err := json.Unmarshal(row.Snapshot, &state); err != nil {
		return workspace.Snapshot{}, fmt.Errorf("decode stored workspace: %w", err)
	}
	if err := workspace.Validate(state); err != nil {
		// Corrupt server data is a storage failure, not a client validation error.
		return workspace.Snapshot{}, fmt.Errorf("invalid stored workspace: %v", err)
	}
	return workspace.Snapshot{ServerRevision: row.ServerRevision, Workspace: state}, nil
}

func (r *Repository) Save(ctx context.Context, userID uint64, expectedRevision uint64, state workspace.Workspace) (workspace.Snapshot, error) {
	if expectedRevision >= workspace.MaxServerRevision {
		return workspace.Snapshot{}, fmt.Errorf("%w: server revision cannot be incremented", workspace.ErrInvalidWorkspace)
	}
	payload, err := json.Marshal(state)
	if err != nil {
		return workspace.Snapshot{}, fmt.Errorf("encode workspace: %w", err)
	}
	// Decode the payload before writing so the returned candidate has precisely
	// the persisted content and does not share mutable slices with its caller.
	var persisted workspace.Workspace
	if err := json.Unmarshal(payload, &persisted); err != nil {
		return workspace.Snapshot{}, fmt.Errorf("decode workspace candidate: %w", err)
	}
	revision := expectedRevision + 1
	var result sql.Result
	if expectedRevision == 0 {
		result, err = r.queries.CreateWorkspace(ctx, sqlc.CreateWorkspaceParams{UserID: userID, ServerRevision: revision, Snapshot: payload})
		var mysqlErr *mysql.MySQLError
		if errors.As(err, &mysqlErr) && mysqlErr.Number == 1062 {
			return workspace.Snapshot{}, workspace.ErrConflict
		}
	} else {
		result, err = r.queries.CompareAndSwapWorkspace(ctx, sqlc.CompareAndSwapWorkspaceParams{Snapshot: payload, ServerRevision: revision, UserID: userID, ServerRevision_2: expectedRevision})
	}
	if err != nil {
		return workspace.Snapshot{}, fmt.Errorf("save workspace: %w", err)
	}
	affected, err := result.RowsAffected()
	if err != nil {
		return workspace.Snapshot{}, fmt.Errorf("read workspace affected rows: %w", err)
	}
	if affected == 0 {
		return workspace.Snapshot{}, workspace.ErrConflict
	}
	return workspace.Snapshot{ServerRevision: revision, Workspace: persisted}, nil
}
