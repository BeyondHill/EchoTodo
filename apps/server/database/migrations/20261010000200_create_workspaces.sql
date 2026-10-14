-- +goose Up
CREATE TABLE workspaces (
    user_id BIGINT UNSIGNED NOT NULL,
    server_revision BIGINT UNSIGNED NOT NULL,
    snapshot JSON NOT NULL,
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    PRIMARY KEY (user_id),
    CONSTRAINT fk_workspaces_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT chk_workspaces_revision CHECK (server_revision BETWEEN 1 AND 9007199254740991)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- +goose Down
DROP TABLE workspaces;
