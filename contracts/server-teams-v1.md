# EchoTodo 服务端小队协作与组队打卡契约（v1）

本契约定义登录用户使用「小队回响」（组队打卡、共享任务清单、小队共同心愿与回响动态）的服务端接口。

- 所有接口挂载在 `/api/v1/teams` 下，**必须携带有效 Bearer Access Token**（与工作区共用同一套 JWT 鉴权）。
- 未登录游客模式继续使用本机工作区，不调用本契约接口；多人小队数据与单人 `/api/v1/workspace` 完全解耦，互不触发单人版本冲突。
- 所有响应使用统一包装 `{ "code": 0, "message": "ok", "data": ... }`。

## 规则与限制

- 每个小队最多 `12` 名成员；每个账号同时最多属于 `10` 个小队。
- 邀请码为 6 位大写无歧义字母数字（`ABCDEFGHJKLMNPQRSTUVWXYZ23456789`），全局唯一，队长可随时刷新。
- 组队打卡遵循「仅支持当天一键打卡、打卡后不可取消」：客户端传入本地日期 `day`（`YYYY-MM-DD`），服务端校验其位于服务器 UTC 日期 `[-1, +1]` 天内以兼容全球时区，并拒绝历史补卡。
- 每条打卡记录每人每天最多对同一队友送出 1 次「✨ 给个回响」，不能给自己点回响。
- 小队共同心愿支持两种目标：
  - `habit_checkins`：指定小队习惯（或全队全部习惯，`habitId == null`）累计点亮人次达到 `targetCount`（`1..10000`）。
  - `tasks_done`：小队累计已完成任务件数达到 `targetCount`（`1..1000`）。
- 只有 `status == 'active' && unlocked == true` 的小队心愿才可兑现，兑现后不可撤销。

## 接口列表

- `GET  /api/v1/teams?day=YYYY-MM-DD`：返回当前用户所属小队摘要 `{ "teams": TeamSummary[] }`。
- `GET  /api/v1/teams/my-tasks?day=YYYY-MM-DD`：返回分配给当前用户、适合展示在「今天」页的小队待办 `{ "items": MyTeamTaskItem[] }`。
- `POST /api/v1/teams`：创建小队 `{ name, motto?, day? }` -> `TeamDetail`。
- `POST /api/v1/teams/join`：凭邀请码加入 `{ inviteCode, day? }` -> `TeamDetail`。
- `GET  /api/v1/teams/:teamId?day=YYYY-MM-DD`：获取小队详情 `TeamDetail`（含成员、习惯及当日点亮墙、共享任务、共同心愿、最近 20 条动态）。
- `PATCH /api/v1/teams/:teamId`：队长更新小队名称与口号 `{ name, motto, day? }` -> `TeamDetail`。
- `POST /api/v1/teams/:teamId/invite-code`：队长刷新邀请码 `{ day? }` -> `TeamDetail`。
- `POST /api/v1/teams/:teamId/leave`：退出小队（队长若仅剩自己可直接解散，否则请先解散小队）-> `{ "left": true }`。
- `DELETE /api/v1/teams/:teamId`：队长解散小队 -> `{ "deleted": true }`。
- `DELETE /api/v1/teams/:teamId/members/:userId?day=YYYY-MM-DD`：队长移除指定队员 -> `TeamDetail`。
- `POST /api/v1/teams/:teamId/habits`：新增组队习惯 `{ title, note?, color?, day? }` -> `TeamDetail`。
- `DELETE /api/v1/teams/:teamId/habits/:habitId?day=YYYY-MM-DD`：删除组队习惯（队长或创建者）-> `TeamDetail`。
- `POST /api/v1/teams/:teamId/habits/:habitId/checkin`：当天一键打卡 `{ day }` -> `TeamDetail`。
- `POST /api/v1/teams/:teamId/habits/:habitId/echo`：给队友当日打卡送出回响 `{ targetUserId, day }` -> `TeamDetail`。
- `POST /api/v1/teams/:teamId/tasks`：新建共享任务 `{ title, note?, scheduledOn?, assignToMe?, day? }` -> `TeamDetail`。
- `PATCH /api/v1/teams/:teamId/tasks/:taskId`：更新、认领/取消认领、完成/撤回共享任务 `{ title?, note?, scheduledOn?, clearScheduledOn?, claim?, unclaim?, status?, day? }` -> `TeamDetail`。
- `DELETE /api/v1/teams/:teamId/tasks/:taskId?day=YYYY-MM-DD`：删除共享任务（队长或创建者）-> `TeamDetail`。
- `POST /api/v1/teams/:teamId/rewards`：设定小队共同心愿 `{ title, note?, targetKind, habitId?, targetCount, day? }` -> `TeamDetail`。
- `POST /api/v1/teams/:teamId/rewards/:rewardId/redeem`：兑现已达成的小队心愿 `{ day, note? }` -> `TeamDetail`。
- `DELETE /api/v1/teams/:teamId/rewards/:rewardId?day=YYYY-MM-DD`：删除小队心愿（队长或创建者）-> `TeamDetail`。
