-- +goose Up
CREATE TABLE `user_focus_sessions` (
  `user_id` bigint unsigned NOT NULL COMMENT '所属用户编号，关联 users.id',
  `id` varchar(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '客户端生成的专注记录唯一编号',
  `mode` varchar(16) NOT NULL DEFAULT 'focus' COMMENT '计时模式：focus倒计时，countup正计时',
  `title` varchar(200) NOT NULL DEFAULT '独立专注' COMMENT '关联任务或专注标题快照',
  `category` varchar(24) NOT NULL DEFAULT 'work' COMMENT '活动类型：work/study/life/entertainment/rest',
  `task_id` varchar(64) COLLATE utf8mb4_0900_bin DEFAULT NULL COMMENT '可选关联任务编号',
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

-- +goose Down
DROP TABLE IF EXISTS `user_review_notes`;
DROP TABLE IF EXISTS `user_focus_sessions`;
