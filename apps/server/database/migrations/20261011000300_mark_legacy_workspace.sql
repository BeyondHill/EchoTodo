-- +goose NO TRANSACTION
-- +goose Up
ALTER TABLE workspaces
    COMMENT = '旧版工作区快照备份表，仅用于分表迁移和核对，不再用于业务保存',
    MODIFY COLUMN server_revision BIGINT UNSIGNED NOT NULL COMMENT '旧版快照提交版本，迁入分表后冻结保留用于核对',
    MODIFY COLUMN snapshot JSON NOT NULL COMMENT '旧版工作区JSON原始快照，分表迁移后保留备份，不再更新';

-- +goose Down
ALTER TABLE workspaces
    COMMENT = '个人云端工作区表，每个用户保存一份项目、任务和设置快照',
    MODIFY COLUMN server_revision BIGINT UNSIGNED NOT NULL COMMENT '服务端提交版本，成功保存递增，用于CAS并发冲突校验',
    MODIFY COLUMN snapshot JSON NOT NULL COMMENT '工作区JSON快照：schemaVersion、projects、tasks、settings；任务含每日安排及一级子任务';
