-- name: CreateSessionFamily :exec
INSERT INTO session_families (id, user_id, expires_at) VALUES (?, ?, ?);

-- name: CreateRefreshSession :exec
INSERT INTO sessions (token_hash, family_id, user_id, expires_at) VALUES (?, ?, ?, ?);

-- name: GetSessionFamilyForUpdate :one
SELECT id, user_id, expires_at, revoked FROM session_families WHERE id = ? FOR UPDATE;

-- name: GetRefreshSessionByHash :one
SELECT token_hash, family_id, user_id, expires_at, rotated, revoked FROM sessions WHERE token_hash = ?;

-- name: GetRefreshSessionForUpdate :one
SELECT token_hash, family_id, user_id, expires_at, rotated, revoked FROM sessions WHERE token_hash = ? FOR UPDATE;

-- name: MarkRefreshSessionRotated :exec
UPDATE sessions SET rotated = TRUE WHERE token_hash = ?;

-- name: RevokeSessionFamily :exec
UPDATE session_families SET revoked = TRUE WHERE id = ? AND user_id = ?;

-- name: RevokeRefreshSessions :exec
UPDATE sessions SET revoked = TRUE WHERE family_id = ? AND user_id = ?;

-- name: IsSessionFamilyActive :one
SELECT COUNT(*) FROM session_families WHERE id = ? AND user_id = ? AND revoked = FALSE AND expires_at > ?;
