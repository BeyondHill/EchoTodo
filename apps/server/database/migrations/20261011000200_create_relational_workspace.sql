-- +goose Up
CREATE TABLE projects (
    user_id BIGINT UNSIGNED NOT NULL COMMENT '项目所属用户编号，关联用户账号',
    id VARCHAR(128) COLLATE utf8mb4_bin NOT NULL COMMENT '项目编号，保留客户端稳定编号，区分大小写',
    title VARCHAR(200) NOT NULL COMMENT '项目标题',
    description TEXT NOT NULL COMMENT '项目说明',
    status VARCHAR(32) NOT NULL DEFAULT 'active' COMMENT '项目状态：active进行中，paused暂歇，completed已完成，archived已归档',
    building VARCHAR(32) NOT NULL DEFAULT 'house' COMMENT '旧展示兼容字段：house房屋，lighthouse灯塔，garden花园',
    version BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '项目记录版本，每次成功修改或删除递增，用于并发校验',
    sort_order BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '项目列表顺序，迁移时保留原列表顺序',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '项目记录创建时间，UTC，迁入记录为迁入时间',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '项目记录最后修改时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '项目删除时间，UTC，空表示未删除',
    PRIMARY KEY (user_id, id),
    KEY idx_projects_status (user_id, deleted_at, status),
    KEY idx_projects_order (user_id, deleted_at, sort_order),
    CONSTRAINT fk_projects_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT chk_projects_status CHECK (status IN ('active','paused','completed','archived')),
    CONSTRAINT chk_projects_building CHECK (building IN ('house','lighthouse','garden')),
    CONSTRAINT chk_projects_version CHECK (version BETWEEN 1 AND 9007199254740991)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户项目表，每个项目独立保存，删除保留记录';

CREATE TABLE tasks (
    user_id BIGINT UNSIGNED NOT NULL COMMENT '任务所属用户编号，关联用户账号',
    id VARCHAR(128) COLLATE utf8mb4_bin NOT NULL COMMENT '任务编号，保留客户端稳定编号，区分大小写',
    project_id VARCHAR(128) COLLATE utf8mb4_bin NULL COMMENT '所属项目编号，空表示个人待办，只能关联同一用户项目',
    parent_id VARCHAR(128) COLLATE utf8mb4_bin NULL COMMENT '所属总任务编号，空表示顶层任务，只允许一级子任务',
    title VARCHAR(200) NOT NULL COMMENT '任务标题',
    description TEXT NOT NULL COMMENT '任务补充说明',
    next_step VARCHAR(1000) NOT NULL DEFAULT '' COMMENT '下一步行动或中断位置',
    kind VARCHAR(16) NOT NULL DEFAULT 'task' COMMENT '任务类型：task普通任务，stage跨天总任务',
    status VARCHAR(16) NOT NULL DEFAULT 'todo' COMMENT '任务状态：todo待办，doing进行中，done已完成',
    important BOOLEAN NOT NULL DEFAULT FALSE COMMENT '是否重要：0否，1是',
    urgent BOOLEAN NOT NULL DEFAULT FALSE COMMENT '是否紧急：0否，1是',
    category VARCHAR(32) NOT NULL DEFAULT 'work' COMMENT '任务分类：work工作，study学习，life生活，entertainment娱乐',
    scheduled_on DATE NULL COMMENT '单日安排日期，按用户本地日历日期保存',
    start_on DATE NULL COMMENT '跨天任务开始日期，按用户本地日历日期保存',
    due_on DATE NULL COMMENT '截止日期或跨天范围结束日期，按用户本地日历日期保存',
    reminder_at DATETIME(3) NULL COMMENT '提醒时刻，UTC，当前预留字段',
    completed_at DATETIME(3) NULL COMMENT '任务完成时刻，UTC，撤回完成后清空',
    version BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '任务记录版本，每次成功修改或删除递增，用于多端并发校验',
    sort_order BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '任务列表顺序，迁移时保留原列表顺序',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '任务记录创建时间，UTC，迁入记录为迁入时间',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '任务记录最后修改时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '任务删除时间，UTC，空表示未删除，保留版本与历史',
    PRIMARY KEY (user_id, id),
    KEY idx_tasks_daily (user_id, deleted_at, scheduled_on, status),
    KEY idx_tasks_due (user_id, deleted_at, due_on),
    KEY idx_tasks_status (user_id, deleted_at, status, category),
    KEY idx_tasks_project (user_id, project_id, deleted_at),
    KEY idx_tasks_parent (user_id, parent_id, deleted_at),
    KEY idx_tasks_completed (user_id, completed_at),
    KEY idx_tasks_order (user_id, deleted_at, sort_order),
    CONSTRAINT fk_tasks_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT fk_tasks_project FOREIGN KEY (user_id, project_id) REFERENCES projects (user_id, id),
    CONSTRAINT fk_tasks_parent FOREIGN KEY (user_id, parent_id) REFERENCES tasks (user_id, id),
    CONSTRAINT chk_tasks_kind CHECK (kind IN ('task','stage')),
    CONSTRAINT chk_tasks_status CHECK (status IN ('todo','doing','done')),
    CONSTRAINT chk_tasks_category CHECK (category IN ('work','study','life','entertainment')),
    CONSTRAINT chk_tasks_flags CHECK (important IN (0,1) AND urgent IN (0,1)),
    CONSTRAINT chk_tasks_version CHECK (version BETWEEN 1 AND 9007199254740991),
    CONSTRAINT chk_tasks_dates CHECK (start_on IS NULL OR due_on IS NULL OR start_on <= due_on),
    CONSTRAINT chk_tasks_completion CHECK ((status = 'done' AND completed_at IS NOT NULL) OR (status <> 'done' AND completed_at IS NULL))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户任务表，每个待办、总任务和子任务独立保存';

CREATE TABLE user_settings (
    user_id BIGINT UNSIGNED NOT NULL COMMENT '设置所属用户编号，主键，每用户一行',
    reduce_motion BOOLEAN NOT NULL DEFAULT FALSE COMMENT '是否减少非必要动画：0否，1是',
    daily_entertainment_minutes SMALLINT UNSIGNED NOT NULL DEFAULT 90 COMMENT '每日娱乐预算分钟数，范围0至720，0表示不预留',
    version BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '设置记录版本，仅设置内容修改时递增，用于并发校验',
    server_revision BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '账号聚合数据提交版本，用于读取同步，不作为普通任务更新的全局冲突锁',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '账号云端工作区初始化时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '账号云端工作区最后提交时间，UTC',
    PRIMARY KEY (user_id),
    CONSTRAINT fk_user_settings_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT chk_user_settings_motion CHECK (reduce_motion IN (0,1)),
    CONSTRAINT chk_user_settings_budget CHECK (daily_entertainment_minutes BETWEEN 0 AND 720),
    CONSTRAINT chk_user_settings_version CHECK (version BETWEEN 1 AND 9007199254740991),
    CONSTRAINT chk_user_settings_revision CHECK (server_revision BETWEEN 1 AND 9007199254740991)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户偏好设置表，同时记录账号云端初始化与同步版本';

CREATE TABLE task_events (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '任务历史事件编号，自增主键',
    user_id BIGINT UNSIGNED NOT NULL COMMENT '事件所属用户编号，只能关联同一用户任务',
    task_id VARCHAR(128) COLLATE utf8mb4_bin NOT NULL COMMENT '对应任务编号，关联保留的任务记录',
    event_type VARCHAR(32) NOT NULL COMMENT '事件类型：created创建，updated修改，completed完成，reopened撤回完成，rescheduled调整安排，deleted删除，restored恢复，imported旧数据迁入',
    task_version BIGINT UNSIGNED NOT NULL COMMENT '事件发生后的任务记录版本，同一次修改的多个事件共用版本',
    occurred_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '事件发生时间，UTC，旧数据迁入使用迁入时间',
    details JSON NOT NULL COMMENT '变化明细，保存必要的前后字段及事件时项目分类，迁入不伪造历史完成事件',
    PRIMARY KEY (id),
    KEY idx_task_events_task (user_id, task_id, id),
    KEY idx_task_events_statistics (user_id, event_type, occurred_at),
    CONSTRAINT fk_task_events_task FOREIGN KEY (user_id, task_id) REFERENCES tasks (user_id, id),
    CONSTRAINT chk_task_events_type CHECK (event_type IN ('created','updated','completed','reopened','rescheduled','deleted','restored','imported')),
    CONSTRAINT chk_task_events_version CHECK (task_version BETWEEN 1 AND 9007199254740991)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='任务变更历史表，事件与任务修改在同一事务内保存';

-- +goose Down
-- 回滚会删除新表，请先导出分表数据；旧工作区快照不会恢复后续修改。
DROP TABLE task_events;
DROP TABLE tasks;
DROP TABLE user_settings;
DROP TABLE projects;
