# Taskloom 服务端完整表结构与字段字典

更新时间：2026-10-11。本文从开发库 MySQL 8.0.46 的实际结构生成；当前迁移版本 `20261011000400`。

共 **9 张表、75 个字段**，所有表和字段均有中文 `COMMENT`。[完整建表 SQL](schema.sql)。

当前任务每条对应 `tasks` 一行，项目每条对应 `projects` 一行，账号设置保存在 `user_settings`，任务变化保存在 `task_events`。`workspaces` 仅为旧快照备份，业务写入已停止。番茄钟与宠物偏好仍在客户端本地。

| 表名 | 中文表注释 | 字段数 |
|---|---|---|
| `users` | 用户账号表 | 8 |
| `session_families` | 登录会话族表，管理一次登录及其刷新令牌的完整生命周期 | 5 |
| `sessions` | 刷新令牌记录表，保留令牌轮换历史用于重放检测 | 7 |
| `projects` | 用户项目表，每个项目独立保存，删除保留记录 | 11 |
| `tasks` | 用户任务表，每个待办、总任务和子任务独立保存 | 22 |
| `user_settings` | 用户偏好设置表，同时记录账号云端初始化与同步版本 | 7 |
| `task_events` | 任务变更历史表，事件与任务修改在同一事务内保存 | 7 |
| `workspaces` | 旧版工作区快照备份表，仅用于分表迁移和核对，不再用于业务保存 | 4 |
| `goose_db_version` | Goose 数据库迁移版本表，由迁移工具维护，请勿手动修改记录 | 4 |

业务时间为 UTC，`DATETIME(3)` 精确到毫秒；日历安排使用 `DATE`，保留用户本地日期语义。记录 ID 使用 `utf8mb4_0900_bin`（NO PAD）区分大小写及末尾空格，用户关系包含 `user_id`；版本最大值为 JavaScript 安全整数 `9007199254740991`。

## users

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `id` | bigint unsigned | 否 | 无显式默认值；auto_increment | 用户主键，自增账号编号 |
| `username` | varchar(64) | 否 | 无显式默认值 | 登录用户名，保存为小写，唯一且不可重复 |
| `password_hash` | varchar(255) | 否 | 无显式默认值 | 密码的 bcrypt 哈希值，不保存明文密码 |
| `nickname` | varchar(64) | 否 | '' | 用户昵称，未设置时为空字符串 |
| `avatar` | varchar(512) | 否 | '' | 头像地址，未设置时为空字符串 |
| `status` | varchar(32) | 否 | active | 账号状态：active 正常，disabled 禁用 |
| `created_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED | 账号创建时间，UTC，精确到毫秒 |
| `updated_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED on update CURRENT_TIMESTAMP(3) | 账号最后更新时间，UTC，精确到毫秒 |

- 主键：`PRIMARY (id)`。
- 唯一索引：`uk_users_username (username)`。
- 检查约束：`chk_users_status`：`(`status` in (_utf8mb4\'active\',_utf8mb4\'disabled\'))`。

## session_families

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `id` | char(32) | 否 | 无显式默认值 | 会话族主键，16 字节随机数的 32 位十六进制编码 |
| `user_id` | bigint unsigned | 否 | 无显式默认值 | 所属用户编号，关联 users.id |
| `expires_at` | datetime(3) | 否 | 无显式默认值 | 本次登录的固定失效时间，UTC，续期不延长 |
| `revoked` | tinyint(1) | 否 | 0 | 是否已撤销本次登录：0 有效，1 已撤销 |
| `created_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED | 登录会话族创建时间，UTC，精确到毫秒 |

- 索引：`idx_session_families_user (user_id)`。
- 主键：`PRIMARY (id)`。
- 外键：`fk_session_families_user (user_id) → users (id)`。

## sessions

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `token_hash` | binary(32) | 否 | 无显式默认值 | 刷新令牌文本的 SHA-256 摘要，主键，不保存原始令牌 |
| `family_id` | char(32) | 否 | 无显式默认值 | 所属登录会话族编号，关联 session_families.id |
| `user_id` | bigint unsigned | 否 | 无显式默认值 | 所属用户编号，关联 users.id |
| `expires_at` | datetime(3) | 否 | 无显式默认值 | 刷新令牌失效时间，UTC，与所属会话族一致 |
| `rotated` | tinyint(1) | 否 | 0 | 是否已轮换使用：0 未使用，1 已换发新令牌 |
| `revoked` | tinyint(1) | 否 | 0 | 是否已撤销该刷新令牌：0 未撤销，1 已撤销 |
| `created_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED | 刷新令牌记录创建时间，UTC，精确到毫秒 |

- 索引：`fk_sessions_user (user_id)`。
- 索引：`idx_sessions_family (family_id)`。
- 主键：`PRIMARY (token_hash)`。
- 外键：`fk_sessions_family (family_id) → session_families (id)`。
- 外键：`fk_sessions_user (user_id) → users (id)`。

## projects

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `user_id` | bigint unsigned | 否 | 无显式默认值 | 项目所属用户编号，关联用户账号 |
| `id` | varchar(128) | 否 | 无显式默认值 | 项目编号，保留客户端稳定编号，区分大小写及末尾空格 |
| `title` | varchar(200) | 否 | 无显式默认值 | 项目标题 |
| `description` | text | 否 | 无显式默认值 | 项目说明 |
| `status` | varchar(32) | 否 | active | 项目状态：active进行中，paused暂歇，completed已完成，archived已归档 |
| `building` | varchar(32) | 否 | house | 旧展示兼容字段：house房屋，lighthouse灯塔，garden花园 |
| `version` | bigint unsigned | 否 | 1 | 项目记录版本，每次成功修改或删除递增，用于并发校验 |
| `sort_order` | bigint unsigned | 否 | 0 | 项目列表顺序，迁移时保留原列表顺序 |
| `created_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED | 项目记录创建时间，UTC，迁入记录为迁入时间 |
| `updated_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED on update CURRENT_TIMESTAMP(3) | 项目记录最后修改时间，UTC |
| `deleted_at` | datetime(3) | 是 | NULL | 项目删除时间，UTC，空表示未删除 |

- 索引：`idx_projects_order (user_id, deleted_at, sort_order)`。
- 索引：`idx_projects_status (user_id, deleted_at, status)`。
- 主键：`PRIMARY (user_id, id)`。
- 外键：`fk_projects_user (user_id) → users (id)`。
- 检查约束：`chk_projects_building`：`(`building` in (_utf8mb4\'house\',_utf8mb4\'lighthouse\',_utf8mb4\'garden\'))`。
- 检查约束：`chk_projects_status`：`(`status` in (_utf8mb4\'active\',_utf8mb4\'paused\',_utf8mb4\'completed\',_utf8mb4\'archived\'))`。
- 检查约束：`chk_projects_version`：`(`version` between 1 and 9007199254740991)`。

## tasks

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `user_id` | bigint unsigned | 否 | 无显式默认值 | 任务所属用户编号，关联用户账号 |
| `id` | varchar(128) | 否 | 无显式默认值 | 任务编号，保留客户端稳定编号，区分大小写及末尾空格 |
| `project_id` | varchar(128) | 是 | NULL | 所属项目编号，空表示个人待办，只能关联同一用户项目 |
| `parent_id` | varchar(128) | 是 | NULL | 所属总任务编号，空表示顶层任务，只允许一级子任务 |
| `title` | varchar(200) | 否 | 无显式默认值 | 任务标题 |
| `description` | text | 否 | 无显式默认值 | 任务补充说明 |
| `next_step` | varchar(1000) | 否 | '' | 下一步行动或中断位置 |
| `kind` | varchar(16) | 否 | task | 任务类型：task普通任务，stage跨天总任务 |
| `status` | varchar(16) | 否 | todo | 任务状态：todo待办，doing进行中，done已完成 |
| `important` | tinyint(1) | 否 | 0 | 是否重要：0否，1是 |
| `urgent` | tinyint(1) | 否 | 0 | 是否紧急：0否，1是 |
| `category` | varchar(32) | 否 | work | 任务分类：work工作，study学习，life生活，entertainment娱乐 |
| `scheduled_on` | date | 是 | NULL | 单日安排日期，按用户本地日历日期保存 |
| `start_on` | date | 是 | NULL | 跨天任务开始日期，按用户本地日历日期保存 |
| `due_on` | date | 是 | NULL | 截止日期或跨天范围结束日期，按用户本地日历日期保存 |
| `reminder_at` | datetime(3) | 是 | NULL | 提醒时刻，UTC，当前预留字段 |
| `completed_at` | datetime(3) | 是 | NULL | 任务完成时刻，UTC，撤回完成后清空 |
| `version` | bigint unsigned | 否 | 1 | 任务记录版本，每次成功修改或删除递增，用于多端并发校验 |
| `sort_order` | bigint unsigned | 否 | 0 | 任务列表顺序，迁移时保留原列表顺序 |
| `created_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED | 任务记录创建时间，UTC，迁入记录为迁入时间 |
| `updated_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED on update CURRENT_TIMESTAMP(3) | 任务记录最后修改时间，UTC |
| `deleted_at` | datetime(3) | 是 | NULL | 任务删除时间，UTC，空表示未删除，保留版本与历史 |

- 索引：`idx_tasks_completed (user_id, completed_at)`。
- 索引：`idx_tasks_daily (user_id, deleted_at, scheduled_on, status)`。
- 索引：`idx_tasks_due (user_id, deleted_at, due_on)`。
- 索引：`idx_tasks_order (user_id, deleted_at, sort_order)`。
- 索引：`idx_tasks_parent (user_id, parent_id, deleted_at)`。
- 索引：`idx_tasks_project (user_id, project_id, deleted_at)`。
- 索引：`idx_tasks_status (user_id, deleted_at, status, category)`。
- 主键：`PRIMARY (user_id, id)`。
- 外键：`fk_tasks_parent (user_id, parent_id) → tasks (user_id, id)`。
- 外键：`fk_tasks_project (user_id, project_id) → projects (user_id, id)`。
- 外键：`fk_tasks_user (user_id) → users (id)`。
- 检查约束：`chk_tasks_category`：`(`category` in (_utf8mb4\'work\',_utf8mb4\'study\',_utf8mb4\'life\',_utf8mb4\'entertainment\'))`。
- 检查约束：`chk_tasks_completion`：`(((`status` = _utf8mb4\'done\') and (`completed_at` is not null)) or ((`status` <> _utf8mb4\'done\') and (`completed_at` is null)))`。
- 检查约束：`chk_tasks_dates`：`((`start_on` is null) or (`due_on` is null) or (`start_on` <= `due_on`))`。
- 检查约束：`chk_tasks_flags`：`((`important` in (0,1)) and (`urgent` in (0,1)))`。
- 检查约束：`chk_tasks_kind`：`(`kind` in (_utf8mb4\'task\',_utf8mb4\'stage\'))`。
- 检查约束：`chk_tasks_status`：`(`status` in (_utf8mb4\'todo\',_utf8mb4\'doing\',_utf8mb4\'done\'))`。
- 检查约束：`chk_tasks_version`：`(`version` between 1 and 9007199254740991)`。

## user_settings

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `user_id` | bigint unsigned | 否 | 无显式默认值 | 设置所属用户编号，主键，每用户一行 |
| `reduce_motion` | tinyint(1) | 否 | 0 | 是否减少非必要动画：0否，1是 |
| `daily_entertainment_minutes` | smallint unsigned | 否 | 90 | 每日娱乐预算分钟数，范围0至720，0表示不预留 |
| `version` | bigint unsigned | 否 | 1 | 设置记录版本，仅设置内容修改时递增，用于并发校验 |
| `server_revision` | bigint unsigned | 否 | 1 | 账号聚合数据提交版本，用于读取同步，不作为普通任务更新的全局冲突锁 |
| `created_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED | 账号云端工作区初始化时间，UTC |
| `updated_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED on update CURRENT_TIMESTAMP(3) | 账号云端工作区最后提交时间，UTC |

- 主键：`PRIMARY (user_id)`。
- 外键：`fk_user_settings_user (user_id) → users (id)`。
- 检查约束：`chk_user_settings_motion`：`(`reduce_motion` in (0,1))`。
- 检查约束：`chk_user_settings_budget`：`(`daily_entertainment_minutes` between 0 and 720)`。
- 检查约束：`chk_user_settings_version`：`(`version` between 1 and 9007199254740991)`。
- 检查约束：`chk_user_settings_revision`：`(`server_revision` between 1 and 9007199254740991)`。

## task_events

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `id` | bigint unsigned | 否 | 无显式默认值；auto_increment | 任务历史事件编号，自增主键 |
| `user_id` | bigint unsigned | 否 | 无显式默认值 | 事件所属用户编号，只能关联同一用户任务 |
| `task_id` | varchar(128) | 否 | 无显式默认值 | 对应任务编号，关联保留的任务记录 |
| `event_type` | varchar(32) | 否 | 无显式默认值 | 事件类型：created创建，updated修改，completed完成，reopened撤回完成，rescheduled调整安排，deleted删除，restored恢复，imported旧数据迁入 |
| `task_version` | bigint unsigned | 否 | 无显式默认值 | 事件发生后的任务记录版本，同一次修改的多个事件共用版本 |
| `occurred_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED | 事件发生时间，UTC，旧数据迁入使用迁入时间 |
| `details` | json | 否 | 无显式默认值 | 变化明细，保存必要的前后字段及事件时项目分类，迁入不伪造历史完成事件 |

- 索引：`idx_task_events_statistics (user_id, event_type, occurred_at)`。
- 索引：`idx_task_events_task (user_id, task_id, id)`。
- 主键：`PRIMARY (id)`。
- 外键：`fk_task_events_task (user_id, task_id) → tasks (user_id, id)`。
- 检查约束：`chk_task_events_type`：`(`event_type` in (_utf8mb4\'created\',_utf8mb4\'updated\',_utf8mb4\'completed\',_utf8mb4\'reopened\',_utf8mb4\'rescheduled\',_utf8mb4\'deleted\',_utf8mb4\'restored\',_utf8mb4\'imported\'))`。
- 检查约束：`chk_task_events_version`：`(`task_version` between 1 and 9007199254740991)`。

## workspaces

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `user_id` | bigint unsigned | 否 | 无显式默认值 | 工作区所属用户编号，主键，关联 users.id，每用户一行 |
| `server_revision` | bigint unsigned | 否 | 无显式默认值 | 旧版快照提交版本，迁入分表后冻结保留用于核对 |
| `snapshot` | json | 否 | 无显式默认值 | 旧版工作区JSON原始快照，分表迁移后保留备份，不再更新 |
| `updated_at` | datetime(3) | 否 | CURRENT_TIMESTAMP(3)；DEFAULT_GENERATED on update CURRENT_TIMESTAMP(3) | 工作区最后保存时间，UTC，精确到毫秒 |

- 主键：`PRIMARY (user_id)`。
- 外键：`fk_workspaces_user (user_id) → users (id)`。
- 检查约束：`chk_workspaces_revision`：`(`server_revision` between 1 and 9007199254740991)`。

## goose_db_version

| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |
|---|---|---|---|---|
| `id` | bigint unsigned | 否 | 无显式默认值；auto_increment | 迁移记录主键，自增编号 |
| `version_id` | bigint | 否 | 无显式默认值 | 迁移版本号，对应 SQL 迁移文件的数字前缀；0 为初始版本 |
| `is_applied` | tinyint(1) | 否 | 无显式默认值 | 迁移执行状态：1 已应用，0 已回滚 |
| `tstamp` | timestamp | 是 | CURRENT_TIMESTAMP；DEFAULT_GENERATED | 迁移记录写入时间，由数据库生成 |

- 主键：`PRIMARY (id)`。

## 保存、历史与统计语义

- `projects/tasks/user_settings.version` 是记录版本，修改同一记录时校验；`user_settings.server_revision` 是同步游标，普通任务保存不会因为其他任务变化而拒绝。
- `deleted_at` 保留删除记录和版本；正常列表排除删除项，已删除记录版本仍随读取响应返回，恢复需明确匹配版本。
- 单日安排查 `scheduled_on`；无单日安排的跨天任务按 `start_on/due_on` 区间查，不把一天的展示复制为多条任务。截止日期本身不等同于每日安排。
- `task_events` 与任务变化同事务写入；迁入旧数据只记 `imported`，旧 `completed_at` 保留。实际历史从迁移时开始，不能还原此前未记录的完成、撤回或调整操作。
- 当前状态统计查 `tasks`；操作历史查 `task_events`。完成操作次数与最终有效完成任务数不同；统计普通任务时通常过滤 `kind=task`，避免总任务与子任务重复计数。
- `details` 是历史事件的必要前后信息；当前业务实体字段均已独立落列。分类发生变化后的历史归类应使用事件时信息。
- 任务创建到完成的间隔不代表实际耗时。专注耗时与重复任务执行记录不在本次范围。

接口及迁移说明见 [远端契约](../../../contracts/server-workspace-v1.md) 和 [分表设计](../../../docs/superpowers/specs/2026-10-11-relational-workspace-design.md)。旧数据原始创建时间没有保存，迁入记录的 `created_at` 为迁入时间，不可用作历史创建量统计。
