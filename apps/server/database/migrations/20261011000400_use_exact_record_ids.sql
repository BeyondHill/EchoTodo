-- +goose NO TRANSACTION
-- 字符串编号与 Go/TypeScript 一致，区分末尾空格，避免不同编号被数据库合并。
-- 只调整编号排序规则，保留字段、索引、数据及原有外键关系。
-- +goose Up
ALTER TABLE task_events DROP FOREIGN KEY fk_task_events_task;
ALTER TABLE tasks DROP FOREIGN KEY fk_tasks_project, DROP FOREIGN KEY fk_tasks_parent;
ALTER TABLE projects
    MODIFY COLUMN id VARCHAR(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '项目编号，保留客户端稳定编号，区分大小写及末尾空格';
ALTER TABLE tasks
    MODIFY COLUMN id VARCHAR(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '任务编号，保留客户端稳定编号，区分大小写及末尾空格',
    MODIFY COLUMN project_id VARCHAR(128) COLLATE utf8mb4_0900_bin NULL COMMENT '所属项目编号，空表示个人待办，只能关联同一用户项目',
    MODIFY COLUMN parent_id VARCHAR(128) COLLATE utf8mb4_0900_bin NULL COMMENT '所属总任务编号，空表示顶层任务，只允许一级子任务';
ALTER TABLE task_events
    MODIFY COLUMN task_id VARCHAR(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '对应任务编号，关联保留的任务记录';
ALTER TABLE tasks
    ADD CONSTRAINT fk_tasks_project FOREIGN KEY (user_id, project_id) REFERENCES projects (user_id, id),
    ADD CONSTRAINT fk_tasks_parent FOREIGN KEY (user_id, parent_id) REFERENCES tasks (user_id, id);
ALTER TABLE task_events
    ADD CONSTRAINT fk_task_events_task FOREIGN KEY (user_id, task_id) REFERENCES tasks (user_id, id);

-- +goose Down
-- 旧排序规则可能无法区分现有编号，回退前必须检查尾空格编号冲突并备份。
ALTER TABLE task_events DROP FOREIGN KEY fk_task_events_task;
ALTER TABLE tasks DROP FOREIGN KEY fk_tasks_project, DROP FOREIGN KEY fk_tasks_parent;
ALTER TABLE projects
    MODIFY COLUMN id VARCHAR(128) COLLATE utf8mb4_bin NOT NULL COMMENT '项目编号，保留客户端稳定编号，区分大小写';
ALTER TABLE tasks
    MODIFY COLUMN id VARCHAR(128) COLLATE utf8mb4_bin NOT NULL COMMENT '任务编号，保留客户端稳定编号，区分大小写',
    MODIFY COLUMN project_id VARCHAR(128) COLLATE utf8mb4_bin NULL COMMENT '所属项目编号，空表示个人待办，只能关联同一用户项目',
    MODIFY COLUMN parent_id VARCHAR(128) COLLATE utf8mb4_bin NULL COMMENT '所属总任务编号，空表示顶层任务，只允许一级子任务';
ALTER TABLE task_events
    MODIFY COLUMN task_id VARCHAR(128) COLLATE utf8mb4_bin NOT NULL COMMENT '对应任务编号，关联保留的任务记录';
ALTER TABLE tasks
    ADD CONSTRAINT fk_tasks_project FOREIGN KEY (user_id, project_id) REFERENCES projects (user_id, id),
    ADD CONSTRAINT fk_tasks_parent FOREIGN KEY (user_id, parent_id) REFERENCES tasks (user_id, id);
ALTER TABLE task_events
    ADD CONSTRAINT fk_task_events_task FOREIGN KEY (user_id, task_id) REFERENCES tasks (user_id, id);
