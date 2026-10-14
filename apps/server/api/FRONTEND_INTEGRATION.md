# Taskloom 服务端前端对接指南

本文是 Web、桌面端和其他客户端的快速对接入口。完整机器可读定义见同目录的 [openapi.yaml](openapi.yaml)，数据表见 [数据库字段字典](../database/README.md)，工作区边界见 [跨端契约](../../../contracts/server-workspace-v1.md)。

## 本地地址

| 环境 | API 基地址 | 说明 |
|---|---|---|
| docker-develop | `http://127.0.0.1:18082/api/v1` | 当前项目开发服务 |
| Web Vite | `/api/v1` | Vite 已代理到 `http://127.0.0.1:18082`，可用 `TASKLOOM_API_PROXY_TARGET` 覆盖 |
| 独立 Compose | `http://127.0.0.1:8080/api/v1` | 可选环境 |

## 通用响应和认证

成功响应统一为 `{"code":0,"message":"success","data":{}}`。需要认证的请求带 `Authorization: Bearer <accessToken>` 和 `Content-Type: application/json`。登录后保存 access/refresh 两个令牌；刷新接口会轮换两个令牌，必须整体替换本地缓存。刷新请求要串行。

## 账号接口

- `POST /auth/register`：`{"username":"alice_01","password":"至少8位密码","nickname":"小拾"}`。用户名 3–64 位 ASCII，服务端按小写保存；密码 8–72 UTF-8 字节。成功 HTTP 201，重复用户名 HTTP 409。
- `POST /auth/login`：`{"username":"alice_01","password":"至少8位密码"}`。成功返回 `accessToken`、`refreshToken`、`tokenType`、`accessExpiresAt`、`refreshExpiresAt`。
- `POST /auth/refresh`：`{"refreshToken":"..."}`。响应会轮换两个令牌。
- `POST /auth/logout`：Bearer 认证，成功 HTTP 204，无响应体。
- `GET /users/me`：Bearer 认证，读取当前用户资料。

## 读取云端工作区

`GET /workspace` 返回：

```json
{
  "code": 0,
  "message": "success",
  "data": {
    "serverRevision": 3,
    "workspace": {"schemaVersion":1,"projects":[],"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}},
    "recordVersions": {"projects":{"project-1":2},"tasks":{"task-1":4,"deleted-task":3},"settings":1}
  }
}
```

`workspace` 是服务端从分表组装的聚合 DTO，不是整份 JSON 存储。`recordVersions` 包括当前记录和软删除记录；删除记录不会出现在项目/任务数组中，但其版本用于恢复校验。未初始化账号返回 `serverRevision:0`、空数组、默认设置和空映射。

## 首次导入本机工作区

首次云端为空时，先备份本机数据并确认，再调用 `POST /workspace/import`：

```json
{"expectedServerRevision":0,"workspace":{"schemaVersion":1,"projects":[],"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}
```

只有未初始化账号允许，成功后即使导入空工作区也会标记已初始化；再次导入返回 HTTP 409。迁移旧任务只写入 `imported` 历史事件，不伪造当天完成事件。

## 日常按记录保存

`POST /workspace/changes` 只发送发生变化的记录：

```json
{
  "projects": [],
  "tasks": [{
    "id":"task-1",
    "expectedVersion":4,
    "value": {
      "id":"task-1","title":"更新后的任务","description":"","nextStep":"完成第一步",
      "kind":"task","status":"doing","important":false,"urgent":true,"category":"work",
      "projectId":null,"parentId":null,"scheduledOn":"2026-10-11","startOn":null,"dueOn":"2026-10-12",
      "reminderAt":null,"completedAt":null
    }
  }]
}
```

规则：

1. `projects`、`tasks` 必须存在，没有变化也传空数组。
2. 新建使用 `expectedVersion:0`；修改使用读取到的版本。
3. `value:null` 表示软删除；恢复已删除记录时传完整实体和删除后的版本。
4. `value.id` 必须等于外层 `id`，请求体不能传 `userId`。
5. `settings` 可选，格式为 `{expectedVersion,value}`。
6. 一次请求内全部成功或全部回滚；服务端校验引用、父子关系、日期和阶段状态，并写入 `task_events`。
7. 不同任务可并行修改；同一任务版本过期返回 HTTP 409，重新读取后让用户核对，不能自动覆盖。

成功返回和 `GET /workspace` 相同的聚合数据，前端只在成功后替换本地状态。

整体恢复时才额外传 `expectedServerRevision`，并且仍需传受影响记录的 `expectedVersion`；日常单条保存不要传全局版本。

## 错误处理

| HTTP | 前端处理 |
|---:|---|
| 401 | 尝试刷新；刷新失败要求重新登录 |
| 409 | 重新读取后核对，禁止自动覆盖 |
| 410 | 旧版 `PUT /workspace` 已停用，升级使用 changes/import |
| 422 | 读取 `details[].field/reason` 展示字段校验错误 |
| 429 | 按 `Retry-After` 等待 |
| 5xx | 不显示保存成功，提示稍后重试 |

## 本地模式边界

未登录时任务继续保存在浏览器 IndexedDB；登录后项目、任务、每日安排和工作区设置以云端分表为准，页面重新获得焦点及约每30秒检查其他设备更新。番茄钟和宠物偏好目前仍保存在本地。完整字段定义和所有响应状态见 [openapi.yaml](openapi.yaml)。
