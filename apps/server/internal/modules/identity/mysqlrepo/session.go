package mysqlrepo

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/database/sqlc"
)

// Sessions keeps refresh history and serializes operations on the family row.
// Taking that lock before a token lock also serializes logout and replay
// revocation with refresh, avoiding an inserted token escaping revocation.
type Sessions struct {
	db      *sql.DB
	queries *sqlc.Queries
}

func NewSessions(db *sql.DB) *Sessions { return &Sessions{db: db, queries: sqlc.New(db)} }

var _ identity.SessionStore = (*Sessions)(nil)

func (s *Sessions) CreateSession(ctx context.Context, session identity.RefreshSession) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	q := s.queries.WithTx(tx)
	if err := q.CreateSessionFamily(ctx, sqlc.CreateSessionFamilyParams{ID: session.FamilyID, UserID: session.UserID, ExpiresAt: session.ExpiresAt.UTC()}); err != nil {
		return err
	}
	if err := insertSession(ctx, q, session); err != nil {
		return err
	}
	return tx.Commit()
}
func (s *Sessions) FindRefreshSession(ctx context.Context, hash [32]byte) (identity.RefreshSession, error) {
	row, err := s.queries.GetRefreshSessionByHash(ctx, hash[:])
	if err != nil {
		return identity.RefreshSession{}, sessionError(err)
	}
	return mapSession(row.TokenHash, row.FamilyID, row.UserID, row.ExpiresAt, row.Rotated, row.Revoked)
}
func (s *Sessions) RotateSession(ctx context.Context, hash, nextHash [32]byte, now time.Time) (identity.RefreshSession, error) {
	// The token's family identity never changes. This initial read finds the
	// family lock; validity is checked only after acquiring both locks.
	initial, err := s.FindRefreshSession(ctx, hash)
	if err != nil {
		return identity.RefreshSession{}, err
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return identity.RefreshSession{}, err
	}
	defer tx.Rollback()
	q := s.queries.WithTx(tx)
	family, err := q.GetSessionFamilyForUpdate(ctx, initial.FamilyID)
	if err != nil {
		return identity.RefreshSession{}, sessionError(err)
	}
	row, err := q.GetRefreshSessionForUpdate(ctx, hash[:])
	if err != nil {
		return identity.RefreshSession{}, sessionError(err)
	}
	session, err := mapSession(row.TokenHash, row.FamilyID, row.UserID, row.ExpiresAt, row.Rotated, row.Revoked)
	if err != nil {
		return identity.RefreshSession{}, err
	}
	if family.ID != session.FamilyID || family.UserID != session.UserID || !family.ExpiresAt.Equal(session.ExpiresAt) {
		return identity.RefreshSession{}, errors.New("identity: inconsistent session family")
	}
	if session.Rotated {
		if err := revokeFamily(ctx, q, session.UserID, session.FamilyID); err != nil {
			return identity.RefreshSession{}, err
		}
		if err := tx.Commit(); err != nil {
			return identity.RefreshSession{}, err
		}
		return identity.RefreshSession{}, identity.ErrUnauthenticated
	}
	if family.Revoked || session.Revoked || !now.UTC().Before(family.ExpiresAt) {
		return identity.RefreshSession{}, identity.ErrUnauthenticated
	}
	if hash == nextHash {
		return identity.RefreshSession{}, errors.New("identity: refresh hash must rotate")
	}
	if err := q.MarkRefreshSessionRotated(ctx, hash[:]); err != nil {
		return identity.RefreshSession{}, err
	}
	session.TokenHash = nextHash
	if err := insertSession(ctx, q, session); err != nil {
		return identity.RefreshSession{}, err
	}
	if err := tx.Commit(); err != nil {
		return identity.RefreshSession{}, err
	}
	return session, nil
}
func (s *Sessions) IsFamilyActive(ctx context.Context, userID uint64, familyID string, now time.Time) (bool, error) {
	count, err := s.queries.IsSessionFamilyActive(ctx, sqlc.IsSessionFamilyActiveParams{ID: familyID, UserID: userID, ExpiresAt: now.UTC()})
	if err != nil {
		return false, err
	}
	return count > 0, nil
}
func (s *Sessions) RevokeFamily(ctx context.Context, userID uint64, familyID string) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	// Updating the family first takes the same lock used by rotation.
	if err := revokeFamily(ctx, s.queries.WithTx(tx), userID, familyID); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *Sessions) RevokeUserSessions(ctx context.Context, userID uint64, keepFamilyID string) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if keepFamilyID == "" {
		if _, err := tx.ExecContext(ctx, `UPDATE session_families SET revoked_at = CURRENT_TIMESTAMP(3) WHERE user_id = ? AND revoked_at IS NULL`, userID); err != nil {
			return err
		}
		if _, err := tx.ExecContext(ctx, `UPDATE refresh_sessions SET revoked_at = CURRENT_TIMESTAMP(3) WHERE user_id = ? AND revoked_at IS NULL`, userID); err != nil {
			return err
		}
	} else {
		if _, err := tx.ExecContext(ctx, `UPDATE session_families SET revoked_at = CURRENT_TIMESTAMP(3) WHERE user_id = ? AND id <> ? AND revoked_at IS NULL`, userID, keepFamilyID); err != nil {
			return err
		}
		if _, err := tx.ExecContext(ctx, `UPDATE refresh_sessions SET revoked_at = CURRENT_TIMESTAMP(3) WHERE user_id = ? AND family_id <> ? AND revoked_at IS NULL`, userID, keepFamilyID); err != nil {
			return err
		}
	}
	return tx.Commit()
}
func revokeFamily(ctx context.Context, q *sqlc.Queries, userID uint64, familyID string) error {
	if err := q.RevokeSessionFamily(ctx, sqlc.RevokeSessionFamilyParams{ID: familyID, UserID: userID}); err != nil {
		return err
	}
	return q.RevokeRefreshSessions(ctx, sqlc.RevokeRefreshSessionsParams{FamilyID: familyID, UserID: userID})
}
func insertSession(ctx context.Context, q *sqlc.Queries, session identity.RefreshSession) error {
	return q.CreateRefreshSession(ctx, sqlc.CreateRefreshSessionParams{TokenHash: session.TokenHash[:], FamilyID: session.FamilyID, UserID: session.UserID, ExpiresAt: session.ExpiresAt.UTC()})
}
func sessionError(err error) error {
	if errors.Is(err, sql.ErrNoRows) {
		return identity.ErrUnauthenticated
	}
	return err
}
func mapSession(hash []byte, family string, userID uint64, expires time.Time, rotated, revoked bool) (identity.RefreshSession, error) {
	if len(hash) != 32 {
		return identity.RefreshSession{}, fmt.Errorf("identity: invalid stored refresh hash length")
	}
	session := identity.RefreshSession{FamilyID: family, UserID: userID, ExpiresAt: expires.UTC(), Rotated: rotated, Revoked: revoked}
	copy(session.TokenHash[:], hash)
	return session, nil
}
