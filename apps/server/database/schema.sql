-- EchoTodo MySQL 完整表结构（仅结构，不含业务数据）
-- 2026-10-11：从 echotodo_dev 的 SHOW CREATE TABLE 导出，迁移版本 20261011000400。
-- 当前项目、任务、设置分表保存，workspaces 仅保留旧快照备份。
-- 表和字段全部带中文注释；已省略各表当前自增计数器。
-- 本文件供查看，初始化和升级请使用 database/migrations 与 Goose。
CREATE TABLE `users` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '用户主键，自增账号编号',
  `username` varchar(64) NOT NULL COMMENT '登录用户名，保存为小写，唯一且不可重复',
  `password_hash` varchar(255) NOT NULL COMMENT '密码的 bcrypt 哈希值，不保存明文密码',
  `nickname` varchar(64) NOT NULL DEFAULT '' COMMENT '用户昵称，未设置时为空字符串',
  `avatar` varchar(512) NOT NULL DEFAULT '' COMMENT '头像地址，未设置时为空字符串',
  `status` varchar(32) NOT NULL DEFAULT 'active' COMMENT '账号状态：active 正常，disabled 禁用',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '账号创建时间，UTC，精确到毫秒',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '账号最后更新时间，UTC，精确到毫秒',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_users_username` (`username`),
  CONSTRAINT `chk_users_status` CHECK ((`status` in (_utf8mb4'active',_utf8mb4'disabled')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户账号表';

CREATE TABLE `session_families` (
  `id` char(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT '会话族主键，16 字节随机数的 32 位十六进制编码',
  `user_id` bigint unsigned NOT NULL COMMENT '所属用户编号，关联 users.id',
  `expires_at` datetime(3) NOT NULL COMMENT '本次登录的固定失效时间，UTC，续期不延长',
  `revoked` tinyint(1) NOT NULL DEFAULT '0' COMMENT '是否已撤销本次登录：0 有效，1 已撤销',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '登录会话族创建时间，UTC，精确到毫秒',
  PRIMARY KEY (`id`),
  KEY `idx_session_families_user` (`user_id`),
  CONSTRAINT `fk_session_families_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='登录会话族表，管理一次登录及其刷新令牌的完整生命周期';

CREATE TABLE `sessions` (
  `token_hash` binary(32) NOT NULL COMMENT '刷新令牌文本的 SHA-256 摘要，主键，不保存原始令牌',
  `family_id` char(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT '所属登录会话族编号，关联 session_families.id',
  `user_id` bigint unsigned NOT NULL COMMENT '所属用户编号，关联 users.id',
  `expires_at` datetime(3) NOT NULL COMMENT '刷新令牌失效时间，UTC，与所属会话族一致',
  `rotated` tinyint(1) NOT NULL DEFAULT '0' COMMENT '是否已轮换使用：0 未使用，1 已换发新令牌',
  `revoked` tinyint(1) NOT NULL DEFAULT '0' COMMENT '是否已撤销该刷新令牌：0 未撤销，1 已撤销',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '刷新令牌记录创建时间，UTC，精确到毫秒',
  PRIMARY KEY (`token_hash`),
  KEY `idx_sessions_family` (`family_id`),
  KEY `fk_sessions_user` (`user_id`),
  CONSTRAINT `fk_sessions_family` FOREIGN KEY (`family_id`) REFERENCES `session_families` (`id`),
  CONSTRAINT `fk_sessions_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='刷新令牌记录表，保留令牌轮换历史用于重放检测';

CREATE TABLE `projects` (
  `user_id` bigint unsigned NOT NULL COMMENT '项目所属用户编号，关联用户账号',
  `id` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL COMMENT '项目编号，保留客户端稳定编号，区分大小写及末尾空格',
  `title` varchar(200) NOT NULL COMMENT '项目标题',
  `description` text NOT NULL COMMENT '项目说明',
  `status` varchar(32) NOT NULL DEFAULT 'active' COMMENT '项目状态：active进行中，paused暂歇，completed已完成，archived已归档',
  `building` varchar(32) NOT NULL DEFAULT 'house' COMMENT '旧展示兼容字段：house房屋，lighthouse灯塔，garden花园',
  `color` varchar(32) NOT NULL DEFAULT 'ocean' COMMENT '项目手帐色标：ocean/amber/terracotta/sage/lavender',
  `start_on` date DEFAULT NULL COMMENT '项目计划开始日期（YYYY-MM-DD）',
  `due_on` date DEFAULT NULL COMMENT '项目目标截止日期（YYYY-MM-DD）',
  `notes` text DEFAULT NULL COMMENT '项目备忘与结项复盘',
  `version` bigint unsigned NOT NULL DEFAULT '1' COMMENT '项目记录版本，每次成功修改或删除递增，用于并发校验',
  `sort_order` bigint unsigned NOT NULL DEFAULT '0' COMMENT '项目列表顺序，迁移时保留原列表顺序',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '项目记录创建时间，UTC，迁入记录为迁入时间',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '项目记录最后修改时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '项目删除时间，UTC，空表示未删除',
  PRIMARY KEY (`user_id`,`id`),
  KEY `idx_projects_status` (`user_id`,`deleted_at`,`status`),
  KEY `idx_projects_order` (`user_id`,`deleted_at`,`sort_order`),
  CONSTRAINT `fk_projects_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_projects_building` CHECK ((`building` in (_utf8mb4'house',_utf8mb4'lighthouse',_utf8mb4'garden'))),
  CONSTRAINT `chk_projects_color` CHECK ((`color` in ('ocean','amber','terracotta','sage','lavender'))),
  CONSTRAINT `chk_projects_dates` CHECK ((`start_on` is null) or (`due_on` is null) or (`start_on` <= `due_on`)),
  CONSTRAINT `chk_projects_status` CHECK ((`status` in (_utf8mb4'active',_utf8mb4'paused',_utf8mb4'completed',_utf8mb4'archived'))),
  CONSTRAINT `chk_projects_version` CHECK ((`version` between 1 and 9007199254740991))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户项目表，每个项目独立保存，删除保留记录';

CREATE TABLE `tasks` (
  `user_id` bigint unsigned NOT NULL COMMENT '任务所属用户编号，关联用户账号',
  `id` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL COMMENT '任务编号，保留客户端稳定编号，区分大小写及末尾空格',
  `project_id` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '所属项目编号，空表示个人待办，只能关联同一用户项目',
  `parent_id` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '所属总任务编号，空表示顶层任务，只允许一级子任务',
  `title` varchar(200) NOT NULL COMMENT '任务标题',
  `description` text NOT NULL COMMENT '任务补充说明',
  `next_step` varchar(1000) NOT NULL DEFAULT '' COMMENT '下一步行动或中断位置',
  `kind` varchar(16) NOT NULL DEFAULT 'task' COMMENT '任务类型：task普通任务，stage跨天总任务',
  `status` varchar(16) NOT NULL DEFAULT 'todo' COMMENT '任务状态：todo待办，doing进行中，done已完成',
  `important` tinyint(1) NOT NULL DEFAULT '0' COMMENT '是否重要：0否，1是',
  `urgent` tinyint(1) NOT NULL DEFAULT '0' COMMENT '是否紧急：0否，1是',
  `category` varchar(32) NOT NULL DEFAULT 'work' COMMENT '任务分类：work工作，study学习，life生活，entertainment娱乐',
  `scheduled_on` date DEFAULT NULL COMMENT '单日安排日期，按用户本地日历日期保存',
  `start_on` date DEFAULT NULL COMMENT '跨天任务开始日期，按用户本地日历日期保存',
  `due_on` date DEFAULT NULL COMMENT '截止日期或跨天范围结束日期，按用户本地日历日期保存',
  `reminder_at` datetime(3) DEFAULT NULL COMMENT '提醒时刻，UTC，当前预留字段',
  `completed_at` datetime(3) DEFAULT NULL COMMENT '任务完成时刻，UTC，撤回完成后清空',
  `version` bigint unsigned NOT NULL DEFAULT '1' COMMENT '任务记录版本，每次成功修改或删除递增，用于多端并发校验',
  `sort_order` bigint unsigned NOT NULL DEFAULT '0' COMMENT '任务列表顺序，迁移时保留原列表顺序',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '任务记录创建时间，UTC，迁入记录为迁入时间',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '任务记录最后修改时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '任务删除时间，UTC，空表示未删除，保留版本与历史',
  PRIMARY KEY (`user_id`,`id`),
  KEY `idx_tasks_daily` (`user_id`,`deleted_at`,`scheduled_on`,`status`),
  KEY `idx_tasks_due` (`user_id`,`deleted_at`,`due_on`),
  KEY `idx_tasks_status` (`user_id`,`deleted_at`,`status`,`category`),
  KEY `idx_tasks_project` (`user_id`,`project_id`,`deleted_at`),
  KEY `idx_tasks_parent` (`user_id`,`parent_id`,`deleted_at`),
  KEY `idx_tasks_completed` (`user_id`,`completed_at`),
  KEY `idx_tasks_order` (`user_id`,`deleted_at`,`sort_order`),
  CONSTRAINT `fk_tasks_parent` FOREIGN KEY (`user_id`, `parent_id`) REFERENCES `tasks` (`user_id`, `id`),
  CONSTRAINT `fk_tasks_project` FOREIGN KEY (`user_id`, `project_id`) REFERENCES `projects` (`user_id`, `id`),
  CONSTRAINT `fk_tasks_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_tasks_category` CHECK ((`category` in (_utf8mb4'work',_utf8mb4'study',_utf8mb4'life',_utf8mb4'entertainment'))),
  CONSTRAINT `chk_tasks_completion` CHECK ((((`status` = _utf8mb4'done') and (`completed_at` is not null)) or ((`status` <> _utf8mb4'done') and (`completed_at` is null)))),
  CONSTRAINT `chk_tasks_dates` CHECK (((`start_on` is null) or (`due_on` is null) or (`start_on` <= `due_on`))),
  CONSTRAINT `chk_tasks_flags` CHECK (((`important` in (0,1)) and (`urgent` in (0,1)))),
  CONSTRAINT `chk_tasks_kind` CHECK ((`kind` in (_utf8mb4'task',_utf8mb4'stage'))),
  CONSTRAINT `chk_tasks_status` CHECK ((`status` in (_utf8mb4'todo',_utf8mb4'doing',_utf8mb4'done'))),
  CONSTRAINT `chk_tasks_version` CHECK ((`version` between 1 and 9007199254740991))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户任务表，每个待办、总任务和子任务独立保存';

CREATE TABLE `user_settings` (
  `user_id` bigint unsigned NOT NULL COMMENT '设置所属用户编号，主键，每用户一行',
  `reduce_motion` tinyint(1) NOT NULL DEFAULT '0' COMMENT '是否减少非必要动画：0否，1是',
  `daily_entertainment_minutes` smallint unsigned NOT NULL DEFAULT '90' COMMENT '每日娱乐预算分钟数，范围0至720，0表示不预留',
  `version` bigint unsigned NOT NULL DEFAULT '1' COMMENT '设置记录版本，仅设置内容修改时递增，用于并发校验',
  `server_revision` bigint unsigned NOT NULL DEFAULT '1' COMMENT '账号聚合数据提交版本，用于读取同步，不作为普通任务更新的全局冲突锁',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '账号云端工作区初始化时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '账号云端工作区最后提交时间，UTC',
  PRIMARY KEY (`user_id`),
  CONSTRAINT `fk_user_settings_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_user_settings_budget` CHECK ((`daily_entertainment_minutes` between 0 and 720)),
  CONSTRAINT `chk_user_settings_motion` CHECK ((`reduce_motion` in (0,1))),
  CONSTRAINT `chk_user_settings_revision` CHECK ((`server_revision` between 1 and 9007199254740991)),
  CONSTRAINT `chk_user_settings_version` CHECK ((`version` between 1 and 9007199254740991))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户偏好设置表，同时记录账号云端初始化与同步版本';

CREATE TABLE `task_events` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '任务历史事件编号，自增主键',
  `user_id` bigint unsigned NOT NULL COMMENT '事件所属用户编号，只能关联同一用户任务',
  `task_id` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL COMMENT '对应任务编号，关联保留的任务记录',
  `event_type` varchar(32) NOT NULL COMMENT '事件类型：created创建，updated修改，completed完成，reopened撤回完成，rescheduled调整安排，deleted删除，restored恢复，imported旧数据迁入',
  `task_version` bigint unsigned NOT NULL COMMENT '事件发生后的任务记录版本，同一次修改的多个事件共用版本',
  `occurred_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '事件发生时间，UTC，旧数据迁入使用迁入时间',
  `details` json NOT NULL COMMENT '变化明细，保存必要的前后字段及事件时项目分类，迁入不伪造历史完成事件',
  PRIMARY KEY (`id`),
  KEY `idx_task_events_task` (`user_id`,`task_id`,`id`),
  KEY `idx_task_events_statistics` (`user_id`,`event_type`,`occurred_at`),
  CONSTRAINT `fk_task_events_task` FOREIGN KEY (`user_id`, `task_id`) REFERENCES `tasks` (`user_id`, `id`),
  CONSTRAINT `chk_task_events_type` CHECK ((`event_type` in (_utf8mb4'created',_utf8mb4'updated',_utf8mb4'completed',_utf8mb4'reopened',_utf8mb4'rescheduled',_utf8mb4'deleted',_utf8mb4'restored',_utf8mb4'imported'))),
  CONSTRAINT `chk_task_events_version` CHECK ((`task_version` between 1 and 9007199254740991))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='任务变更历史表，事件与任务修改在同一事务内保存';

CREATE TABLE `habits` (
  `user_id` bigint unsigned NOT NULL COMMENT '习惯所属用户编号，关联用户账号',
  `id` varchar(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '习惯编号，保留客户端稳定编号，区分大小写及末尾空格',
  `title` varchar(100) NOT NULL COMMENT '习惯名称',
  `note` varchar(500) NOT NULL DEFAULT '' COMMENT '习惯简短寄语或说明',
  `color` varchar(32) NOT NULL DEFAULT 'ocean' COMMENT '展示色标：ocean海蓝，amber琥珀，terracotta赤陶，sage鼠尾草绿，lavender薰衣草紫',
  `frequency` varchar(16) NOT NULL DEFAULT 'daily' COMMENT '打卡频率：daily每天，weekdays工作日，weekly每周弹性目标天数',
  `weekly_target` tinyint unsigned NOT NULL DEFAULT 3 COMMENT '每周目标天数（1至7），frequency为weekly时生效',
  `status` varchar(16) NOT NULL DEFAULT 'active' COMMENT '习惯状态：active进行中，paused暂歇，archived已归档',
  `version` bigint unsigned NOT NULL DEFAULT 1 COMMENT '习惯记录版本，每次成功修改、打卡或删除递增，用于并发校验',
  `sort_order` bigint unsigned NOT NULL DEFAULT 0 COMMENT '习惯列表顺序',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '习惯记录创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '习惯记录最后修改时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '习惯删除时间，UTC，空表示未删除',
  PRIMARY KEY (`user_id`, `id`),
  KEY `idx_habits_status` (`user_id`, `deleted_at`, `status`),
  KEY `idx_habits_order` (`user_id`, `deleted_at`, `sort_order`),
  CONSTRAINT `fk_habits_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_habits_color` CHECK ((`color` in ('ocean','amber','terracotta','sage','lavender'))),
  CONSTRAINT `chk_habits_frequency` CHECK ((`frequency` in ('daily','weekdays','weekly'))),
  CONSTRAINT `chk_habits_weekly_target` CHECK ((`weekly_target` between 1 and 7)),
  CONSTRAINT `chk_habits_status` CHECK ((`status` in ('active','paused','archived'))),
  CONSTRAINT `chk_habits_version` CHECK ((`version` between 1 and 9007199254740991))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户一键打卡习惯表，每条习惯独立保存';

CREATE TABLE `habit_checkins` (
  `user_id` bigint unsigned NOT NULL COMMENT '打卡所属用户编号，关联用户账号',
  `habit_id` varchar(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '对应习惯编号，关联同一用户的habits记录',
  `day` date NOT NULL COMMENT '打卡本地日历日期（YYYY-MM-DD）',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '打卡写入时间，UTC',
  PRIMARY KEY (`user_id`, `habit_id`, `day`),
  KEY `idx_habit_checkins_day` (`user_id`, `day`),
  CONSTRAINT `fk_habit_checkins_habit` FOREIGN KEY (`user_id`, `habit_id`) REFERENCES `habits` (`user_id`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户习惯每日一键打卡记录表';

CREATE TABLE `rewards` (
  `user_id` bigint unsigned NOT NULL COMMENT '心愿奖励所属用户编号，关联用户账号',
  `id` varchar(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '奖励编号，保留客户端稳定编号，区分大小写及末尾空格',
  `title` varchar(100) NOT NULL COMMENT '奖励内容，例如请自己喝一杯手冲咖啡',
  `note` varchar(500) NOT NULL DEFAULT '' COMMENT '备注或兑现感言',
  `target_kind` varchar(16) NOT NULL COMMENT '绑定目标类型：habit习惯打卡，project项目完结',
  `target_id` varchar(128) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '绑定目标编号（习惯ID或项目ID）；已兑现且原目标被删除时可为空',
  `target_title` varchar(200) NOT NULL DEFAULT '' COMMENT '绑定目标名称快照，用于纪念册展示与删除后保留回忆',
  `target_days` int unsigned DEFAULT NULL COMMENT '习惯目标累计打卡天数（1至3650），仅target_kind为habit时有值',
  `status` varchar(16) NOT NULL DEFAULT 'active' COMMENT '奖励状态：active进行中/待兑现，redeemed已兑现',
  `redeemed_on` date DEFAULT NULL COMMENT '兑现本地日历日期（YYYY-MM-DD），仅status为redeemed时有值',
  `version` bigint unsigned NOT NULL DEFAULT 1 COMMENT '记录版本，每次修改、兑现或删除递增，用于并发校验',
  `sort_order` bigint unsigned NOT NULL DEFAULT 0 COMMENT '奖励列表顺序',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '记录创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '记录最后修改时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '记录删除时间，UTC，空表示未删除',
  PRIMARY KEY (`user_id`, `id`),
  KEY `idx_rewards_status` (`user_id`, `deleted_at`, `status`),
  KEY `idx_rewards_target` (`user_id`, `deleted_at`, `target_kind`, `target_id`),
  KEY `idx_rewards_order` (`user_id`, `deleted_at`, `sort_order`),
  CONSTRAINT `fk_rewards_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_rewards_target_kind` CHECK ((`target_kind` in ('habit','project'))),
  CONSTRAINT `chk_rewards_target_days` CHECK ((((`target_kind` = 'habit') and (`target_days` between 1 and 3650)) or ((`target_kind` = 'project') and (`target_days` is null)))),
  CONSTRAINT `chk_rewards_status` CHECK ((`status` in ('active','redeemed'))),
  CONSTRAINT `chk_rewards_redeemed_on` CHECK ((((`status` = 'redeemed') and (`redeemed_on` is not null)) or ((`status` = 'active') and (`redeemed_on` is null)))),
  CONSTRAINT `chk_rewards_version` CHECK ((`version` between 1 and 9007199254740991))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户目标心愿奖励表，支持绑定习惯打卡天数或项目完结';

CREATE TABLE `teams` (
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队主键（UUID）',
  `name` varchar(60) NOT NULL COMMENT '小队名称',
  `motto` varchar(200) NOT NULL DEFAULT '' COMMENT '小队口号或寄语',
  `invite_code` varchar(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT '6位大写无歧义邀请码，用于加入小队',
  `owner_user_id` bigint unsigned NOT NULL COMMENT '队长用户编号，关联 users.id',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '最后更新时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '解散时间，UTC，空表示有效',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_teams_invite_code` (`invite_code`),
  KEY `idx_teams_owner` (`owner_user_id`,`deleted_at`),
  CONSTRAINT `fk_teams_owner` FOREIGN KEY (`owner_user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='回响小队表，支持2至12人组队打卡与共享任务';

CREATE TABLE `team_members` (
  `team_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
  `user_id` bigint unsigned NOT NULL COMMENT '成员用户编号，关联 users.id',
  `role` varchar(16) NOT NULL DEFAULT 'member' COMMENT '成员角色：owner队长，member队员',
  `joined_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '加入时间，UTC',
  PRIMARY KEY (`team_id`,`user_id`),
  KEY `idx_team_members_user` (`user_id`,`joined_at`),
  CONSTRAINT `fk_team_members_team` FOREIGN KEY (`team_id`) REFERENCES `teams` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_members_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_team_members_role` CHECK ((`role` in ('owner','member')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队成员关系表';

CREATE TABLE `team_habits` (
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队习惯编号',
  `team_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
  `title` varchar(100) NOT NULL COMMENT '习惯名称',
  `note` varchar(500) NOT NULL DEFAULT '' COMMENT '习惯说明或初心',
  `color` varchar(32) NOT NULL DEFAULT 'ocean' COMMENT '展示色标',
  `status` varchar(16) NOT NULL DEFAULT 'active' COMMENT '习惯状态：active进行中，archived已归档',
  `created_by` bigint unsigned NOT NULL COMMENT '创建者用户编号',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '删除时间，UTC',
  PRIMARY KEY (`id`),
  KEY `idx_team_habits_team` (`team_id`,`deleted_at`,`created_at`),
  CONSTRAINT `fk_team_habits_team` FOREIGN KEY (`team_id`) REFERENCES `teams` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_habits_creator` FOREIGN KEY (`created_by`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_team_habits_color` CHECK ((`color` in ('ocean','amber','terracotta','sage','lavender'))),
  CONSTRAINT `chk_team_habits_status` CHECK ((`status` in ('active','archived')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队共同打卡习惯表';

CREATE TABLE `team_habit_checkins` (
  `habit_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队习惯编号',
  `team_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号（冗余便于按队查询）',
  `user_id` bigint unsigned NOT NULL COMMENT '打卡用户编号',
  `day` date NOT NULL COMMENT '打卡本地日历日期（YYYY-MM-DD）',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '打卡时间，UTC',
  PRIMARY KEY (`habit_id`,`user_id`,`day`),
  KEY `idx_team_habit_checkins_team_day` (`team_id`,`day`),
  KEY `idx_team_habit_checkins_habit_day` (`habit_id`,`day`),
  CONSTRAINT `fk_team_habit_checkins_habit` FOREIGN KEY (`habit_id`) REFERENCES `team_habits` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_habit_checkins_team` FOREIGN KEY (`team_id`) REFERENCES `teams` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_habit_checkins_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队习惯每日一键打卡记录表（仅当天打卡、不可取消）';

CREATE TABLE `team_habit_echoes` (
  `habit_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队习惯编号',
  `target_user_id` bigint unsigned NOT NULL COMMENT '被鼓励的打卡成员编号',
  `day` date NOT NULL COMMENT '对应打卡日期',
  `from_user_id` bigint unsigned NOT NULL COMMENT '送出回响的队友编号',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '送出回响时间，UTC',
  PRIMARY KEY (`habit_id`,`target_user_id`,`day`,`from_user_id`),
  CONSTRAINT `fk_team_habit_echoes_checkin` FOREIGN KEY (`habit_id`,`target_user_id`,`day`) REFERENCES `team_habit_checkins` (`habit_id`,`user_id`,`day`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_habit_echoes_from` FOREIGN KEY (`from_user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队打卡轻量鼓励回响表（每人每天可给队友点一次）';

CREATE TABLE `team_projects` (
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队协作项目编号',
  `team_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
  `title` varchar(120) NOT NULL COMMENT '项目名称',
  `description` varchar(2000) NOT NULL DEFAULT '' COMMENT '项目简介',
  `color` varchar(32) NOT NULL DEFAULT 'ocean' COMMENT '手帐色标',
  `status` varchar(16) NOT NULL DEFAULT 'active' COMMENT '项目状态：active进行中，paused暂歇，completed已完成，archived已归档',
  `start_on` date DEFAULT NULL COMMENT '计划开始日期（YYYY-MM-DD）',
  `due_on` date DEFAULT NULL COMMENT '目标截止日期（YYYY-MM-DD）',
  `notes` text DEFAULT NULL COMMENT '项目备忘与结项复盘',
  `created_by` bigint unsigned NOT NULL COMMENT '创建人用户编号',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '删除时间，UTC',
  PRIMARY KEY (`id`),
  KEY `idx_team_projects_team` (`team_id`,`deleted_at`,`status`,`created_at`),
  CONSTRAINT `fk_team_projects_team` FOREIGN KEY (`team_id`) REFERENCES `teams` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_projects_creator` FOREIGN KEY (`created_by`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_team_projects_color` CHECK ((`color` in ('ocean','amber','terracotta','sage','lavender'))),
  CONSTRAINT `chk_team_projects_status` CHECK ((`status` in ('active','paused','completed','archived'))),
  CONSTRAINT `chk_team_projects_dates` CHECK ((`start_on` is null) or (`due_on` is null) or (`start_on` <= `due_on`))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队多人协作项目表';

CREATE TABLE `team_tasks` (
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '共享任务编号',
  `team_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
  `project_id` varchar(64) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '可选所属小队协作项目编号',
  `title` varchar(200) NOT NULL COMMENT '任务标题',
  `note` varchar(1000) NOT NULL DEFAULT '' COMMENT '任务补充说明',
  `stage_title` varchar(100) NOT NULL DEFAULT '' COMMENT '可选所属阶段名称',
  `status` varchar(16) NOT NULL DEFAULT 'todo' COMMENT '任务状态：todo待办，doing进行中，done已完成',
  `scheduled_on` date DEFAULT NULL COMMENT '安排日期（YYYY-MM-DD）',
  `due_on` date DEFAULT NULL COMMENT '任务截止日期（YYYY-MM-DD）',
  `assignee_user_id` bigint unsigned DEFAULT NULL COMMENT '认领人用户编号',
  `completed_by_user_id` bigint unsigned DEFAULT NULL COMMENT '完成人用户编号',
  `completed_at` datetime(3) DEFAULT NULL COMMENT '完成时间，UTC',
  `created_by` bigint unsigned NOT NULL COMMENT '创建人用户编号',
  `version` bigint unsigned NOT NULL DEFAULT 1 COMMENT '记录版本号',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '删除时间，UTC',
  PRIMARY KEY (`id`),
  KEY `idx_team_tasks_team` (`team_id`,`deleted_at`,`status`,`scheduled_on`),
  KEY `idx_team_tasks_project` (`team_id`,`project_id`,`deleted_at`,`status`),
  KEY `idx_team_tasks_assignee` (`assignee_user_id`,`deleted_at`,`status`,`scheduled_on`),
  CONSTRAINT `fk_team_tasks_team` FOREIGN KEY (`team_id`) REFERENCES `teams` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_tasks_project` FOREIGN KEY (`project_id`) REFERENCES `team_projects` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_team_tasks_assignee` FOREIGN KEY (`assignee_user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_team_tasks_completed_by` FOREIGN KEY (`completed_by_user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_team_tasks_creator` FOREIGN KEY (`created_by`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_team_tasks_status` CHECK ((`status` in ('todo','doing','done')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队共享任务清单表，支持认领与完成';

CREATE TABLE `team_rewards` (
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队心愿编号',
  `team_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
  `title` varchar(100) NOT NULL COMMENT '心愿奖励内容',
  `note` varchar(500) NOT NULL DEFAULT '' COMMENT '心愿说明或兑现感言',
  `target_kind` varchar(24) NOT NULL COMMENT '目标类型：habit_checkins累计打卡人次，tasks_done共享任务完成件数',
  `habit_id` varchar(64) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '可选绑定的小队习惯编号，空表示全队全部习惯累计',
  `target_count` int unsigned NOT NULL COMMENT '目标达成数值',
  `status` varchar(16) NOT NULL DEFAULT 'active' COMMENT '状态：active进行中，redeemed已兑现',
  `redeemed_on` date DEFAULT NULL COMMENT '兑现本地日期（YYYY-MM-DD）',
  `redeemed_by_user_id` bigint unsigned DEFAULT NULL COMMENT '点击兑现的成员用户编号',
  `created_by` bigint unsigned NOT NULL COMMENT '创建者用户编号',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '删除时间，UTC',
  PRIMARY KEY (`id`),
  KEY `idx_team_rewards_team` (`team_id`,`deleted_at`,`status`),
  CONSTRAINT `fk_team_rewards_team` FOREIGN KEY (`team_id`) REFERENCES `teams` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_rewards_habit` FOREIGN KEY (`habit_id`) REFERENCES `team_habits` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_team_rewards_redeemed_by` FOREIGN KEY (`redeemed_by_user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_team_rewards_creator` FOREIGN KEY (`created_by`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_team_rewards_kind` CHECK ((`target_kind` in ('habit_checkins','tasks_done'))),
  CONSTRAINT `chk_team_rewards_status` CHECK ((`status` in ('active','redeemed'))),
  CONSTRAINT `chk_team_rewards_target_count` CHECK ((`target_count` between 1 and 10000))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队共同心愿奖励表';

CREATE TABLE `team_events` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '动态主键',
  `team_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
  `kind` varchar(24) NOT NULL COMMENT '动态类型：joined入队，checkin打卡，echo送回响，task_done完成任务，reward_redeemed兑现心愿',
  `actor_user_id` bigint unsigned NOT NULL COMMENT '触发成员用户编号',
  `message` varchar(240) NOT NULL COMMENT '动态展示文案',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '发生时间，UTC',
  PRIMARY KEY (`id`),
  KEY `idx_team_events_team` (`team_id`,`id` DESC),
  CONSTRAINT `fk_team_events_team` FOREIGN KEY (`team_id`) REFERENCES `teams` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_team_events_actor` FOREIGN KEY (`actor_user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队温暖回响动态表';

CREATE TABLE `public_habits` (
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡主键（UUID）',
  `title` varchar(100) NOT NULL COMMENT '打卡标题',
  `note` varchar(500) NOT NULL DEFAULT '' COMMENT '打卡说明或初心',
  `category` varchar(24) NOT NULL DEFAULT 'other' COMMENT '分类：morning早起，study学习，fitness运动，reading阅读，life生活，other其他',
  `color` varchar(32) NOT NULL DEFAULT 'ocean' COMMENT '展示色标',
  `visibility` varchar(16) NOT NULL DEFAULT 'public' COMMENT '可见性：public公开到大厅，private仅已加入成员可见',
  `max_members` int unsigned NOT NULL DEFAULT 50 COMMENT '人数上限，0表示不限，否则2到500',
  `owner_user_id` bigint unsigned NOT NULL COMMENT '发起人用户编号，关联 users.id',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '最后更新时间，UTC',
  `deleted_at` datetime(3) DEFAULT NULL COMMENT '删除时间，UTC，空表示有效',
  PRIMARY KEY (`id`),
  KEY `idx_public_habits_hall` (`visibility`,`deleted_at`,`category`,`created_at`),
  KEY `idx_public_habits_owner` (`owner_user_id`,`deleted_at`),
  CONSTRAINT `fk_public_habits_owner` FOREIGN KEY (`owner_user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_public_habits_category` CHECK ((`category` in ('morning','study','fitness','reading','life','other'))),
  CONSTRAINT `chk_public_habits_color` CHECK ((`color` in ('ocean','amber','terracotta','sage','lavender'))),
  CONSTRAINT `chk_public_habits_visibility` CHECK ((`visibility` in ('public','private')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅公开打卡表';

CREATE TABLE `public_habit_members` (
  `habit_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡编号',
  `user_id` bigint unsigned NOT NULL COMMENT '参与用户编号，关联 users.id',
  `role` varchar(16) NOT NULL DEFAULT 'member' COMMENT '角色：owner发起人，member参与者',
  `joined_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '加入时间，UTC',
  PRIMARY KEY (`habit_id`,`user_id`),
  KEY `idx_public_habit_members_user` (`user_id`,`joined_at`),
  CONSTRAINT `fk_public_habit_members_habit` FOREIGN KEY (`habit_id`) REFERENCES `public_habits` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_public_habit_members_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_public_habit_members_role` CHECK ((`role` in ('owner','member')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅参与成员表';

CREATE TABLE `public_habit_checkins` (
  `habit_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡编号',
  `user_id` bigint unsigned NOT NULL COMMENT '打卡用户编号',
  `day` date NOT NULL COMMENT '打卡本地日历日期（YYYY-MM-DD）',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '打卡时间，UTC',
  PRIMARY KEY (`habit_id`,`user_id`,`day`),
  KEY `idx_public_habit_checkins_habit_day` (`habit_id`,`day`),
  KEY `idx_public_habit_checkins_user_day` (`user_id`,`day`),
  CONSTRAINT `fk_public_habit_checkins_habit` FOREIGN KEY (`habit_id`) REFERENCES `public_habits` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_public_habit_checkins_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅每日一键打卡记录表（仅当天打卡、不可取消）';

CREATE TABLE `public_habit_echoes` (
  `habit_id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡编号',
  `target_user_id` bigint unsigned NOT NULL COMMENT '被鼓励的打卡成员编号',
  `day` date NOT NULL COMMENT '对应打卡日期',
  `from_user_id` bigint unsigned NOT NULL COMMENT '送出回响的成员编号',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '送出回响时间，UTC',
  PRIMARY KEY (`habit_id`,`target_user_id`,`day`,`from_user_id`),
  KEY `idx_public_habit_echoes_target_created` (`target_user_id`,`created_at` DESC),
  CONSTRAINT `fk_public_habit_echoes_checkin` FOREIGN KEY (`habit_id`,`target_user_id`,`day`) REFERENCES `public_habit_checkins` (`habit_id`,`user_id`,`day`) ON DELETE CASCADE,
  CONSTRAINT `fk_public_habit_echoes_from` FOREIGN KEY (`from_user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅轻量回响表（每人每天可给同组伙伴点一次）';

CREATE TABLE `user_focus_sessions` (
  `user_id` bigint unsigned NOT NULL COMMENT '所属用户编号，关联 users.id',
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '客户端生成的专注记录唯一编号',
  `mode` varchar(16) NOT NULL DEFAULT 'focus' COMMENT '计时模式：focus倒计时，countup正计时',
  `title` varchar(200) NOT NULL DEFAULT '独立专注' COMMENT '关联任务或专注标题快照',
  `category` varchar(24) NOT NULL DEFAULT 'work' COMMENT '活动类型：work/study/life/entertainment/rest',
  `task_id` varchar(128) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '可选关联任务编号',
  `duration_ms` bigint unsigned NOT NULL COMMENT '实际专注毫秒数',
  `completed_at` datetime(3) NOT NULL COMMENT '完成时间，UTC',
  `activity_by_date` json DEFAULT NULL COMMENT '跨午夜按本地日期拆分的毫秒分布',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '入库时间，UTC',
  PRIMARY KEY (`user_id`,`id`),
  KEY `idx_user_focus_sessions_completed` (`user_id`,`completed_at`),
  CONSTRAINT `fk_user_focus_sessions_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `chk_user_focus_mode` CHECK ((`mode` in ('focus','countup'))),
  CONSTRAINT `chk_user_focus_category` CHECK ((`category` in ('work','study','life','entertainment','rest'))),
  CONSTRAINT `chk_user_focus_duration` CHECK ((`duration_ms` between 1 and 86400000))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户专注与正计时记录云端同步表';

CREATE TABLE `user_review_notes` (
  `user_id` bigint unsigned NOT NULL COMMENT '所属用户编号，关联 users.id',
  `day` date NOT NULL COMMENT '本地回顾日期（YYYY-MM-DD）',
  `note` text NOT NULL COMMENT '当日回顾感想正文',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '最后更新时间，UTC',
  PRIMARY KEY (`user_id`,`day`),
  CONSTRAINT `fk_user_review_notes_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户每日回顾感想云端同步表';

CREATE TABLE `workspaces` (
  `user_id` bigint unsigned NOT NULL COMMENT '工作区所属用户编号，主键，关联 users.id，每用户一行',
  `server_revision` bigint unsigned NOT NULL COMMENT '旧版快照提交版本，迁入分表后冻结保留用于核对',
  `snapshot` json NOT NULL COMMENT '旧版工作区JSON原始快照，分表迁移后保留备份，不再更新',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '工作区最后保存时间，UTC，精确到毫秒',
  PRIMARY KEY (`user_id`),
  CONSTRAINT `fk_workspaces_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `chk_workspaces_revision` CHECK ((`server_revision` between 1 and 9007199254740991))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='旧版工作区快照备份表，仅用于分表迁移和核对，不再用于业务保存';

CREATE TABLE `goose_db_version` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '迁移记录主键，自增编号',
  `version_id` bigint NOT NULL COMMENT '迁移版本号，对应 SQL 迁移文件的数字前缀；0 为初始版本',
  `is_applied` tinyint(1) NOT NULL COMMENT '迁移执行状态：1 已应用，0 已回滚',
  `tstamp` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT '迁移记录写入时间，由数据库生成',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='Goose 数据库迁移版本表，由迁移工具维护，请勿手动修改记录';

