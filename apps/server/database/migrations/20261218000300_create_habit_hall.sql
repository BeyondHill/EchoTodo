-- +goose Up
CREATE TABLE public_habits (
    id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡主键（UUID）',
    title VARCHAR(100) NOT NULL COMMENT '打卡标题',
    note VARCHAR(500) NOT NULL DEFAULT '' COMMENT '打卡说明或初心',
    category VARCHAR(24) NOT NULL DEFAULT 'other' COMMENT '分类：morning早起，study学习，fitness运动，reading阅读，life生活，other其他',
    color VARCHAR(32) NOT NULL DEFAULT 'ocean' COMMENT '展示色标',
    visibility VARCHAR(16) NOT NULL DEFAULT 'public' COMMENT '可见性：public公开到大厅，private仅已加入成员可见',
    max_members INT UNSIGNED NOT NULL DEFAULT 50 COMMENT '人数上限，0表示不限，否则2到500',
    owner_user_id BIGINT UNSIGNED NOT NULL COMMENT '发起人用户编号，关联 users.id',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '最后更新时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '删除时间，UTC，空表示有效',
    PRIMARY KEY (id),
    KEY idx_public_habits_hall (visibility, deleted_at, category, created_at),
    KEY idx_public_habits_owner (owner_user_id, deleted_at),
    CONSTRAINT fk_public_habits_owner FOREIGN KEY (owner_user_id) REFERENCES users (id),
    CONSTRAINT chk_public_habits_category CHECK (category IN ('morning','study','fitness','reading','life','other')),
    CONSTRAINT chk_public_habits_color CHECK (color IN ('ocean','amber','terracotta','sage','lavender')),
    CONSTRAINT chk_public_habits_visibility CHECK (visibility IN ('public','private'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅公开打卡表';

CREATE TABLE public_habit_members (
    habit_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡编号',
    user_id BIGINT UNSIGNED NOT NULL COMMENT '参与用户编号，关联 users.id',
    role VARCHAR(16) NOT NULL DEFAULT 'member' COMMENT '角色：owner发起人，member参与者',
    joined_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '加入时间，UTC',
    PRIMARY KEY (habit_id, user_id),
    KEY idx_public_habit_members_user (user_id, joined_at),
    CONSTRAINT fk_public_habit_members_habit FOREIGN KEY (habit_id) REFERENCES public_habits (id) ON DELETE CASCADE,
    CONSTRAINT fk_public_habit_members_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT chk_public_habit_members_role CHECK (role IN ('owner','member'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅参与成员表';

CREATE TABLE public_habit_checkins (
    habit_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡编号',
    user_id BIGINT UNSIGNED NOT NULL COMMENT '打卡用户编号',
    day DATE NOT NULL COMMENT '打卡本地日历日期（YYYY-MM-DD）',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '打卡时间，UTC',
    PRIMARY KEY (habit_id, user_id, day),
    KEY idx_public_habit_checkins_habit_day (habit_id, day),
    KEY idx_public_habit_checkins_user_day (user_id, day),
    CONSTRAINT fk_public_habit_checkins_habit FOREIGN KEY (habit_id) REFERENCES public_habits (id) ON DELETE CASCADE,
    CONSTRAINT fk_public_habit_checkins_user FOREIGN KEY (user_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅每日一键打卡记录表（仅当天打卡、不可取消）';

CREATE TABLE public_habit_echoes (
    habit_id VARCHAR(64) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '公开打卡编号',
    target_user_id BIGINT UNSIGNED NOT NULL COMMENT '被鼓励的打卡成员编号',
    day DATE NOT NULL COMMENT '对应打卡日期',
    from_user_id BIGINT UNSIGNED NOT NULL COMMENT '送出回响的成员编号',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '送出回响时间，UTC',
    PRIMARY KEY (habit_id, target_user_id, day, from_user_id),
    CONSTRAINT fk_public_habit_echoes_checkin FOREIGN KEY (habit_id, target_user_id, day) REFERENCES public_habit_checkins (habit_id, user_id, day) ON DELETE CASCADE,
    CONSTRAINT fk_public_habit_echoes_from FOREIGN KEY (from_user_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='打卡大厅轻量回响表（每人每天可给同组伙伴点一次）';

-- +goose Down
DROP TABLE IF EXISTS public_habit_echoes;
DROP TABLE IF EXISTS public_habit_checkins;
DROP TABLE IF EXISTS public_habit_members;
DROP TABLE IF EXISTS public_habits;
