-- +goose Up
-- +goose StatementBegin
CREATE INDEX `idx_public_habit_echoes_target_created`
  ON `public_habit_echoes` (`target_user_id`, `created_at` DESC);
-- +goose StatementEnd

-- +goose StatementBegin
ALTER TABLE `user_focus_sessions`
  MODIFY COLUMN `task_id` varchar(128) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '可选关联任务编号';
-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin
DROP INDEX `idx_public_habit_echoes_target_created` ON `public_habit_echoes`;
-- +goose StatementEnd

-- +goose StatementBegin
ALTER TABLE `user_focus_sessions`
  MODIFY COLUMN `task_id` varchar(64) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '可选关联任务编号';
-- +goose StatementEnd
