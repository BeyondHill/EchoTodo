-- +goose Up
CREATE TABLE rewards (
    user_id BIGINT UNSIGNED NOT NULL COMMENT '心愿奖励所属用户编号，关联用户账号',
    id VARCHAR(128) COLLATE utf8mb4_0900_bin NOT NULL COMMENT '奖励编号，保留客户端稳定编号，区分大小写及末尾空格',
    title VARCHAR(100) NOT NULL COMMENT '奖励内容，例如请自己喝一杯手冲咖啡',
    note VARCHAR(500) NOT NULL DEFAULT '' COMMENT '备注或兑现感言',
    target_kind VARCHAR(16) NOT NULL COMMENT '绑定目标类型：habit习惯打卡，project项目完结',
    target_id VARCHAR(128) COLLATE utf8mb4_0900_bin NULL COMMENT '绑定目标编号（习惯ID或项目ID）；已兑现且原目标被删除时可为空',
    target_title VARCHAR(200) NOT NULL DEFAULT '' COMMENT '绑定目标名称快照，用于纪念册展示与删除后保留回忆',
    target_days INT UNSIGNED NULL COMMENT '习惯目标累计打卡天数（1至3650），仅target_kind为habit时有值',
    status VARCHAR(16) NOT NULL DEFAULT 'active' COMMENT '奖励状态：active进行中/待兑现，redeemed已兑现',
    redeemed_on DATE NULL COMMENT '兑现本地日历日期（YYYY-MM-DD），仅status为redeemed时有值',
    version BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '记录版本，每次修改、兑现或删除递增，用于并发校验',
    sort_order BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '奖励列表顺序',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '记录创建时间，UTC',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '记录最后修改时间，UTC',
    deleted_at DATETIME(3) NULL COMMENT '记录删除时间，UTC，空表示未删除',
    PRIMARY KEY (user_id, id),
    KEY idx_rewards_status (user_id, deleted_at, status),
    KEY idx_rewards_target (user_id, deleted_at, target_kind, target_id),
    KEY idx_rewards_order (user_id, deleted_at, sort_order),
    CONSTRAINT fk_rewards_user FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT chk_rewards_target_kind CHECK (target_kind IN ('habit','project')),
    CONSTRAINT chk_rewards_target_days CHECK (
        (target_kind = 'habit' AND target_days BETWEEN 1 AND 3650)
        OR (target_kind = 'project' AND target_days IS NULL)
    ),
    CONSTRAINT chk_rewards_status CHECK (status IN ('active','redeemed')),
    CONSTRAINT chk_rewards_redeemed_on CHECK (
        (status = 'redeemed' AND redeemed_on IS NOT NULL)
        OR (status = 'active' AND redeemed_on IS NULL)
    ),
    CONSTRAINT chk_rewards_version CHECK (version BETWEEN 1 AND 9007199254740991)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户目标心愿奖励表，支持绑定习惯打卡天数或项目完结';

-- +goose Down
DROP TABLE rewards;
