-- name: GetWorkspace :one
SELECT user_id, server_revision, snapshot, updated_at
FROM workspaces
WHERE user_id = ?
LIMIT 1;

-- name: CreateWorkspace :execresult
INSERT INTO workspaces (user_id, server_revision, snapshot)
VALUES (?, ?, ?);

-- name: CompareAndSwapWorkspace :execresult
UPDATE workspaces
SET snapshot = ?, server_revision = ?
WHERE user_id = ? AND server_revision = ?;
