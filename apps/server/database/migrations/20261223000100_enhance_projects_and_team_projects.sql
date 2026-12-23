-- +goose Up
ALTER TABLE `projects`
  ADD COLUMN `color` varchar(32) NOT NULL DEFAULT 'ocean' COMMENT '项目手帐色标：ocean/amber/terracotta/sage/lavender' AFTER `building`,
  ADD COLUMN `start_on` date DEFAULT NULL COMMENT '项目计划开始日期（YYYY-MM-DD）' AFTER `color`,
  ADD COLUMN `due_on` date DEFAULT NULL COMMENT '项目目标截止日期（YYYY-MM-DD）' AFTER `start_on`,
  ADD COLUMN `notes` text DEFAULT NULL COMMENT '项目备忘与结项复盘' AFTER `due_on`,
  ADD CONSTRAINT `chk_projects_color` CHECK ((`color` in ('ocean','amber','terracotta','sage','lavender'))),
  ADD CONSTRAINT `chk_projects_dates` CHECK ((`start_on` is null) or (`due_on` is null) or (`start_on` <= `due_on`));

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

ALTER TABLE `team_tasks`
  DROP CHECK `chk_team_tasks_status`,
  ADD COLUMN `project_id` varchar(64) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '可选所属小队协作项目编号' AFTER `team_id`,
  ADD COLUMN `stage_title` varchar(100) NOT NULL DEFAULT '' COMMENT '可选所属阶段名称' AFTER `note`,
  ADD COLUMN `due_on` date DEFAULT NULL COMMENT '任务截止日期（YYYY-MM-DD）' AFTER `scheduled_on`,
  ADD KEY `idx_team_tasks_project` (`team_id`,`project_id`,`deleted_at`,`status`),
  ADD CONSTRAINT `fk_team_tasks_project` FOREIGN KEY (`project_id`) REFERENCES `team_projects` (`id`) ON DELETE SET NULL,
  ADD CONSTRAINT `chk_team_tasks_status` CHECK ((`status` in ('todo','doing','done')));

-- +goose Down
ALTER TABLE `team_tasks`
  DROP CHECK `chk_team_tasks_status`,
  DROP FOREIGN KEY `fk_team_tasks_project`,
  DROP KEY `idx_team_tasks_project`,
  DROP COLUMN `due_on`,
  DROP COLUMN `stage_title`,
  DROP COLUMN `project_id`,
  ADD CONSTRAINT `chk_team_tasks_status` CHECK ((`status` in ('todo','done')));

DROP TABLE IF EXISTS `team_projects`;

ALTER TABLE `projects`
  DROP CHECK `chk_projects_dates`,
  DROP CHECK `chk_projects_color`,
  DROP COLUMN `notes`,
  DROP COLUMN `due_on`,
  DROP COLUMN `start_on`,
  DROP COLUMN `color`;
