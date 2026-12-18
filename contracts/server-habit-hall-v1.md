# EchoTodo 服务端打卡大厅契约（v1）

本契约定义「打卡大厅（Public Habit Hall）」接口：用户创建打卡任务时可选择**私密（仅自己，走个人工作区）**或**公开到打卡大厅（大家一起做）**；其他用户可在大厅按分类浏览、搜索并一键加入公开打卡，与同频伙伴每天一键点亮并互送「✨ 给个回响」。

- 所有接口挂载在 `/api/v1/habit-hall` 下，与单人 `/api/v1/workspace`、小队 `/api/v1/teams` 解耦。
- 大厅浏览接口（`GET /api/v1/habit-hall`、`GET /api/v1/habit-hall/:habitId`）支持**可选 Bearer Token**：未登录游客也可浏览公开打卡；登录后自动带回 `joined`、`checkedInToday`、`myCheckins` 与 `myRole`。
- 其余接口（创建、加入、退出、打卡、送回响、修改、删除、查看我加入的大厅打卡）均须携带有效 Bearer Access Token。
- 所有响应统一包装 `{ "code": 0, "message": "ok", "data": ... }`。

## 规则与限制

- 分类 `category`：`morning`（早起）、`study`（学习）、`fitness`（运动）、`reading`（阅读）、`life`（生活）、`other`（其他）。
- 色标 `color`：`ocean`、`amber`、`terracotta`、`sage`、`lavender`。
- 可见性 `visibility`：`public`（公开到大厅，所有人可加入）或 `private`（隐藏，仅已加入成员可见，不再出现在大厅）。
- 人数上限 `maxMembers`：`0` 表示不限，或 `2..500`（默认 `50`）。
- 每个账号最多同时加入 `30` 个大厅公开打卡。
- **当天一键打卡且不可取消**：客户端传本地日期 `day`（`YYYY-MM-DD`），服务端校验其位于服务器 UTC 日期 `[-1, +1]` 天内，拒绝跨天补卡，同日重复打卡幂等成功，打卡后不提供取消接口。
- **轻鼓励回响**：已加入成员每天可对同一位今日已点亮的伙伴送出最多 1 次「✨ 给个回响」，不能给自己点回响。

## 接口列表

- `GET    /api/v1/habit-hall?day=YYYY-MM-DD&category=&q=`（可选鉴权）：浏览公开打卡大厅 `{ "items": PublicHabitSummary[] }`。
- `GET    /api/v1/habit-hall/mine?day=YYYY-MM-DD`（需鉴权）：获取当前账号已创建或已加入的大厅打卡 `{ "items": PublicHabitSummary[] }`（用于「日常习惯」页联动与「今天」页快捷打卡条）。
- `POST   /api/v1/habit-hall`（需鉴权）：发起公开打卡 `{ title, note?, category?, color?, visibility?, maxMembers?, day? }` -> `PublicHabitDetail`（自动以 `owner` 身份加入）。
- `GET    /api/v1/habit-hall/:habitId?day=YYYY-MM-DD`（可选鉴权）：查看大厅打卡详情 `PublicHabitDetail`（含摘要、今日已点亮伙伴列表与回响计数、本人近 28 天打卡日期）。
- `PATCH  /api/v1/habit-hall/:habitId`（需鉴权，仅发起人）：更新标题、说明、分类、色标、公开/隐藏状态或人数上限 `{ title?, note?, category?, color?, visibility?, maxMembers?, day? }` -> `PublicHabitDetail`。
- `DELETE /api/v1/habit-hall/:habitId`（需鉴权，仅发起人）：删除公开打卡 -> `{ "deleted": true }`。
- `POST   /api/v1/habit-hall/:habitId/join`（需鉴权）：一键加入公开打卡 `{ day? }` -> `PublicHabitDetail`。
- `POST   /api/v1/habit-hall/:habitId/leave`（需鉴权）：退出已加入的公开打卡（发起人不可直接退出，请删除或先隐藏）-> `{ "left": true }`。
- `POST   /api/v1/habit-hall/:habitId/checkin`（需鉴权，仅已加入成员）：当天一键打卡 `{ day }` -> `PublicHabitDetail`。
- `POST   /api/v1/habit-hall/:habitId/echo`（需鉴权，仅已加入成员）：给今日已点亮伙伴送出回响 `{ targetUserId, day }` -> `PublicHabitDetail`。
