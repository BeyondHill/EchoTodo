# EchoTodo 账号资料、专注与回顾同步、回响动态契约（v1）

## 1. 账号资料与密码修改

- `PATCH /api/v1/users/me`（需鉴权）
  - 请求体：`{ "nickname": "小花" }`（1-64 字符，可清空为空字符串）
  - 响应：`200 OK`，返回更新后的公开用户对象 `{ id, username, nickname, avatar, status, createdAt, updatedAt }`。
- `POST /api/v1/users/me/password`（需鉴权）
  - 请求体：`{ "currentPassword": "...", "newPassword": "..." }`（长度均 8-72 字节）
  - 校验当前密码；不正确返回 `401`，校验失败返回 `422`，成功更新哈希返回 `200 OK` `{ "updated": true }`。

## 2. 打卡大厅排序与筛选扩展

- `GET /api/v1/habit-hall`
  - 原有参数：`day`, `category`, `q`
  - 新增参数：
    - `sort`：`active`（默认，今日点亮最多优先）| `members`（参与人数最多优先）| `newest`（最新创建优先）
    - `joined`：`true` 时仅返回当前登录用户已加入的公开打卡（未登录返回空列表）
- `PATCH /api/v1/habit-hall/:habitId`
  - 发起人可局部更新 `title`, `note`, `category`, `color`, `visibility`, `maxMembers`。

## 3. 专注记录云同步

- `GET /api/v1/focus-sessions`（需鉴权）
  - 返回当前用户的全部已保存专注记录（最多最近 1000 条，按 `completedAt` 升序）：
    `{ "records": [ FocusRecordDTO ] }`
- `PUT /api/v1/focus-sessions`（需鉴权）
  - 请求体：`{ "records": [ FocusRecordDTO ] }`（单次最多 500 条）
  - 服务端按 `(user_id, id)` 幂等插入/保留已有记录，不覆盖或误删其他设备已提交的记录，随后返回合并后的完整记录列表 `{ "records": [...] }`。
- `FocusRecordDTO`：
  ```json
  {
    "id": "uuid",
    "mode": "focus",
    "title": "整理周报",
    "category": "work",
    "taskId": "task-1",
    "durationMs": 1500000,
    "completedAt": "2026-12-18T10:00:00.000Z",
    "activityByDate": { "2026-12-18": 1500000 }
  }
  ```

## 4. 每日回顾感想云同步

- `GET /api/v1/review-notes`（需鉴权）
  - 返回：`{ "notes": { "2026-12-18": "今天推进得很稳" } }`
- `PUT /api/v1/review-notes/:day`（需鉴权）
  - 路径参数 `day` 须为合法 `YYYY-MM-DD`。
  - 请求体：`{ "note": "..." }`（最多 2000 字符；传空字符串时清除该日感想）。
  - 响应：`{ "day": "2026-12-18", "note": "..." }`。

## 5. 回响动态（轻提示收件箱）

- `GET /api/v1/echo-inbox?day=YYYY-MM-DD`（需鉴权）
  - 聚合两类温柔反馈（按时间倒序，最多 40 条）：
    1. 公开打卡大厅中他人送给当前用户的「✨ 给个回响」（`source: "hall_echo"`）
    2. 当前用户所在小队中其他成员产生的最新动态（`source: "team_event"`，排除自己触发的事件）
  - 响应：
    ```json
    {
      "todayReceivedCount": 3,
      "items": [
        {
          "id": "hall:...",
          "source": "hall_echo",
          "title": "早起喝温水",
          "actorName": "阿青",
          "message": "给你的「早起喝温水」打卡送来了一份回响 ✨",
          "habitId": "...",
          "teamId": "",
          "createdAt": "2026-12-18T08:15:00Z"
        }
      ]
    }
    ```
