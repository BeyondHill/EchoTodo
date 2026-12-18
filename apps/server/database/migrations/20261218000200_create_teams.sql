-- +goose Up
CREATE TABLE teams (
    id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队主键（UUID）',
    name VARCHAR(60) NOT NULL COMMENT '小队名称',
    motto VARCHAR(200) NOT NULL DEFAULT '' COMMENT '小队口号或寄语',
    invite_code VARCHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT '6位大写无歧义邀请码，用于加入小队',
    owner_user_id BIGINT UNSIGNED NOT NULL COMMENT '队长用户编号，关联 users.id',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '最后更新时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '解散时间，UTC，空表示有效',
    PRIMARY KEY (id),
    UNIQUE KEY uk_teams_invite_code (invite_code),
    KEY idx_teams_owner (owner_user_id, deleted_at),
    CONSTRAINT fk_teams_owner FOREIGN KEY (owner_user_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='回响小队表，支持2至12人组队打卡与共享任务';

CREATE TABLE team_members (
    team_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
    user_id BIGINT UNSIGNED NOT NULL COMMENT '成员用户编号，关联 users.id',
    role VARCHAR(16) NOT NULL DEFAULT 'member' COMMENT '成员角色：owner队长，member队员',
    joined_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '加入时间，UTC',
    PRIMARY KEY (team_id, user_id),
    KEY idx_team_members_user (user_id, joined_at),
    CONSTRAINT fk_team_members_team FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
    CONSTRAINT fk_team_members_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT chk_team_members_role CHECK (role IN ('owner','member'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队成员关系表';

CREATE TABLE team_habits (
    id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队习惯编号',
    team_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
    title VARCHAR(100) NOT NULL COMMENT '习惯名称',
    note VARCHAR(500) NOT NULL DEFAULT '' COMMENT '习惯说明或初心',
    color VARCHAR(32) NOT NULL DEFAULT 'ocean' COMMENT '展示色标',
    status VARCHAR(16) NOT NULL DEFAULT 'active' COMMENT '习惯状态：active进行中，archived已归档',
    created_by BIGINT UNSIGNED NOT NULL COMMENT '创建者用户编号',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '删除时间，UTC',
    PRIMARY KEY (id),
    KEY idx_team_habits_team (team_id, deleted_at, created_at),
    CONSTRAINT fk_team_habits_team FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
    CONSTRAINT fk_team_habits_creator FOREIGN KEY (created_by) REFERENCES users (id),
    CONSTRAINT chk_team_habits_color CHECK (color IN ('ocean','amber','terracotta','sage','lavender')),
    CONSTRAINT chk_team_habits_status CHECK (status IN ('active','archived'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队共同打卡习惯表';

CREATE TABLE team_habit_checkins (
    habit_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队习惯编号',
    team_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号（冗余便于按队查询）',
    user_id BIGINT UNSIGNED NOT NULL COMMENT '打卡用户编号',
    day DATE NOT NULL COMMENT '打卡本地日历日期（YYYY-MM-DD）',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '打卡时间，UTC',
    PRIMARY KEY (habit_id, user_id, day),
    KEY idx_team_habit_checkins_team_day (team_id, day),
    KEY idx_team_habit_checkins_habit_day (habit_id, day),
    CONSTRAINT fk_team_habit_checkins_habit FOREIGN KEY (habit_id) REFERENCES team_habits (id) ON DELETE CASCADE,
    CONSTRAINT fk_team_habit_checkins_team FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
    CONSTRAINT fk_team_habit_checkins_user FOREIGN KEY (user_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队习惯每日一键打卡记录表（仅当天打卡、不可取消）';

CREATE TABLE team_habit_echoes (
    habit_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队习惯编号',
    target_user_id BIGINT UNSIGNED NOT NULL COMMENT '被鼓励的打卡成员编号',
    day DATE NOT NULL COMMENT '对应打卡日期',
    from_user_id BIGINT UNSIGNED NOT NULL COMMENT '送出回响的队友编号',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '送出回响时间，UTC',
    PRIMARY KEY (habit_id, target_user_id, day, from_user_id),
    CONSTRAINT fk_team_habit_echoes_checkin FOREIGN KEY (habit_id, target_user_id, day) REFERENCES team_habit_checkins (habit_id, user_id, day) ON DELETE CASCADE,
    CONSTRAINT fk_team_habit_echoes_from FOREIGN KEY (from_user_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队打卡轻量鼓励回响表（每人每天可给队友点一次）';

CREATE TABLE team_tasks (
    id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '共享任务编号',
    team_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
    title VARCHAR(200) NOT NULL COMMENT '任务标题',
    note VARCHAR(1000) NOT NULL DEFAULT '' COMMENT '任务补充说明',
    status VARCHAR(16) NOT NULL DEFAULT 'todo' COMMENT '任务状态：todo待办，done已完成',
    scheduled_on DATE NULL COMMENT '安排日期（YYYY-MM-DD）',
    assignee_user_id BIGINT UNSIGNED NULL COMMENT '认领人用户编号',
    completed_by_user_id BIGINT UNSIGNED NULL COMMENT '完成人用户编号',
    completed_at DATETIME(3) NULL COMMENT '完成时间，UTC',
    created_by BIGINT UNSIGNED NOT NULL COMMENT '创建人用户编号',
    version BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '记录版本号',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '删除时间，UTC',
    PRIMARY KEY (id),
    KEY idx_team_tasks_team (team_id, deleted_at, status, scheduled_on),
    KEY idx_team_tasks_assignee (assignee_user_id, deleted_at, status, scheduled_on),
    CONSTRAINT fk_team_tasks_team FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
    CONSTRAINT fk_team_tasks_assignee FOREIGN KEY (assignee_user_id) REFERENCES users (id),
    CONSTRAINT fk_team_tasks_completed_by FOREIGN KEY (completed_by_user_id) REFERENCES users (id),
    CONSTRAINT fk_team_tasks_creator FOREIGN KEY (created_by) REFERENCES users (id),
    CONSTRAINT chk_team_tasks_status CHECK (status IN ('todo','done'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队共享任务清单表，支持认领与完成';

CREATE TABLE team_rewards (
    id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '小队心愿编号',
    team_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
    title VARCHAR(100) NOT NULL COMMENT '心愿奖励内容',
    note VARCHAR(500) NOT NULL DEFAULT '' COMMENT '心愿说明或兑现感言',
    target_kind VARCHAR(24) NOT NULL COMMENT '目标类型：habit_checkins累计打卡人次，tasks_done共享任务完成件数',
    habit_id VARCHAR(64) COLLATE utf8mb4_0900_bin NULL COMMENT '可选绑定的小队习惯编号，空表示全队全部习惯累计',
    target_count INT UNSIGNED NOT NULL COMMENT '目标达成数值',
    status VARCHAR(16) NOT NULL DEFAULT 'active' COMMENT '状态：active进行中，redeemed已兑现',
    redeemed_on DATE NULL COMMENT '兑现本地日期（YYYY-MM-DD）',
    redeemed_by_user_id BIGINT UNSIGNED NULL COMMENT '点击兑现的成员用户编号',
    created_by BIGINT UNSIGNED NOT NULL COMMENT '创建者用户编号',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '删除时间，UTC',
    PRIMARY KEY (id),
    KEY idx_team_rewards_team (team_id, deleted_at, status),
    CONSTRAINT fk_team_rewards_team FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
    CONSTRAINT fk_team_rewards_habit FOREIGN KEY (habit_id) REFERENCES team_habits (id) ON DELETE SET NULL,
    CONSTRAINT fk_team_rewards_redeemed_by FOREIGN KEY (redeemed_by_user_id) REFERENCES users (id),
    CONSTRAINT fk_team_rewards_creator FOREIGN KEY (created_by) REFERENCES users (id),
    CONSTRAINT chk_team_rewards_kind CHECK (target_kind IN ('habit_checkins','tasks_done')),
    CONSTRAINT chk_team_rewards_status CHECK (status IN ('active','redeemed')),
    CONSTRAINT chk_team_rewards_target_count CHECK (target_count BETWEEN 1 AND 10000)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队共同心愿奖励表';

CREATE TABLE team_events (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '动态主键',
    team_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '所属小队编号',
    kind VARCHAR(24) NOT NULL COMMENT '动态类型：joined入队，checkin打卡，echo送回响，task_done完成任务，reward_redeemed兑现心愿',
    actor_user_id BIGINT UNSIGNED NOT NULL COMMENT '触发成员用户编号',
    message VARCHAR(240) NOT NULL COMMENT '动态展示文案',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '发生时间，UTC',
    PRIMARY KEY (id),
    KEY idx_team_events_team (team_id, id DESC),
    CONSTRAINT fk_team_events_team FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
    CONSTRAINT fk_team_events_actor FOREIGN KEY (actor_user_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='小队温暖回响动态表';

-- +goose Down
DROP TABLE team_events;
DROP TABLE team_rewards;
DROP TABLE team_tasks;
DROP TABLE team_habit_echoes;
DROP TABLE team_habit_checkins;
DROP TABLE team_habits;
DROP TABLE team_members;
DROP TABLE teams;
