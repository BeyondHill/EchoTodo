-- +goose Up
CREATE TABLE habits (
    user_id BIGINT UNSIGNED NOT NULL COMMENT '习惯所属用户编号，关联用户账号',
    id VARCHAR(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '习惯编号，保留客户端稳定编号，区分大小写及末尾空格',
    title VARCHAR(100) NOT NULL COMMENT '习惯名称',
    note VARCHAR(500) NOT NULL DEFAULT '' COMMENT '习惯简短寄语或说明',
    color VARCHAR(32) NOT NULL DEFAULT 'ocean' COMMENT '展示色标：ocean海蓝，amber琥珀，terracotta赤陶，sage鼠尾草绿，lavender薰衣草紫',
    frequency VARCHAR(16) NOT NULL DEFAULT 'daily' COMMENT '打卡频率：daily每天，weekdays工作日，weekly每周弹性目标天数',
    weekly_target TINYINT UNSIGNED NOT NULL DEFAULT 3 COMMENT '每周目标天数（1至7），frequency为weekly时生效',
    status VARCHAR(16) NOT NULL DEFAULT 'active' COMMENT '习惯状态：active进行中，paused暂歇，archived已归档',
    version BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '习惯记录版本，每次成功修改、打卡或删除递增，用于并发校验',
    sort_order BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '习惯列表顺序',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '习惯记录创建时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '习惯记录最后修改时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '习惯删除时间，UTC，空表示未删除',
    PRIMARY KEY (user_id, id),
    KEY idx_habits_status (user_id, deleted_at, status),
    KEY idx_habits_order (user_id, deleted_at, sort_order),
    CONSTRAINT fk_habits_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT chk_habits_color CHECK (color IN ('ocean','amber','terracotta','sage','lavender')),
    CONSTRAINT chk_habits_frequency CHECK (frequency IN ('daily','weekdays','weekly')),
    CONSTRAINT chk_habits_weekly_target CHECK (weekly_target BETWEEN 1 AND 7),
    CONSTRAINT chk_habits_status CHECK (status IN ('active','paused','archived')),
    CONSTRAINT chk_habits_version CHECK (version BETWEEN 1 AND 9007199254740991)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户一键打卡习惯表，每条习惯独立保存';

CREATE TABLE habit_checkins (
    user_id BIGINT UNSIGNED NOT NULL COMMENT '打卡所属用户编号，关联用户账号',
    habit_id VARCHAR(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '对应习惯编号，关联同一用户的habits记录',
    day DATE NOT NULL COMMENT '打卡本地日历日期（YYYY-MM-DD）',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '打卡写入时间，UTC',
    PRIMARY KEY (user_id, habit_id, day),
    KEY idx_habit_checkins_day (user_id, day),
    CONSTRAINT fk_habit_checkins_habit FOREIGN KEY (user_id, habit_id) REFERENCES habits (user_id, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户习惯每日一键打卡记录表';

-- +goose Down
DROP TABLE habit_checkins;
DROP TABLE habits;
