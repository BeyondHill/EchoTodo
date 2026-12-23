# EchoTodo 项目管理与小队协作项目契约（v1）

## 1. 个人项目字段扩展（向后兼容）

`Project` 新增以下可选字段（旧客户端省略时自动补默认值，不影响旧版本与旧 JSON 备份）：

- `color`: `'ocean' | 'amber' | 'terracotta' | 'sage' | 'lavender'`（默认 `'ocean'`）
- `startOn`: `YYYY-MM-DD | null`（计划开始日期）
- `dueOn`: `YYYY-MM-DD | null`（目标截止日期；若 `startOn` 与 `dueOn` 同时存在，须满足 `startOn <= dueOn`）
- `notes`: `string`（项目备忘与结项复盘笔记，最多 10000 字符，默认 `""`）

## 2. 小队协作项目（Teams 扩展）

### 2.1 新增聚合接口与路由

- `GET /api/v1/teams/my-projects?day=YYYY-MM-DD`（需鉴权）
  - 返回当前用户所在全部小队的协作项目列表：`{ "items": [ MyTeamProjectItem ] }`，供「我的项目」页跨小队总览与直达。
- `POST /api/v1/teams/:teamId/projects`（需鉴权，小队成员可创建）
  - 请求体：`{ "title", "description?", "color?", "startOn?", "dueOn?", "notes?", "initialTasks?", "day" }`
  - `initialTasks` 可选数组（最多 20 条，`{ "title", "stageTitle?" }`），用于按项目模板一键创建初始任务。
  - 返回更新后的 `TeamDetail`。
- `PATCH /api/v1/teams/:teamId/projects/:projectId`（需鉴权，小队成员可更新）
  - 请求体支持局部更新：`title`, `description`, `color`, `status` (`active|paused|completed|archived`), `startOn`, `clearStartOn`, `dueOn`, `clearDueOn`, `notes`, `day`。
  - 当项目改为 `completed` 时，若仍有未完成关联任务则拒绝并返回 `422`；成功时写入小队回响动态。
- `DELETE /api/v1/teams/:teamId/projects/:projectId?day=YYYY-MM-DD`（需鉴权，队长或项目创建者可删除）
  - 软删除小队项目，并保留或解绑关联任务（`project_id = NULL`）。

### 2.2 小队任务扩展（支持项目关联与三态看板）

- `TeamDetail` 新增 `projects: TeamProject[]`（含 `totalTasks`, `doingTasks`, `doneTasks`, `overdueTasks` 统计）。
- `TeamTask` 新增：`projectId: string | null`, `projectTitle?: string | null`, `stageTitle: string`, `dueOn: string | null`，且 `status` 支持 `'todo' | 'doing' | 'done'`。
- `POST /api/v1/teams/:teamId/tasks` 支持传入可选 `projectId`, `stageTitle`, `dueOn`。
- `PATCH /api/v1/teams/:teamId/tasks/:taskId` 支持传入可选 `projectId`, `clearProjectId`, `stageTitle`, `dueOn`, `clearDueOn`, `status: 'todo' | 'doing' | 'done'`。
- `GET /api/v1/teams/my-tasks` 同时返回 `status in ('todo', 'doing')` 的进行中认领任务及今日已完成认领任务。
