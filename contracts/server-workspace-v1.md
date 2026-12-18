# EchoTodo 远端工作区 v1（关系型分表）

服务端接口以 `apps/server/api/openapi.yaml` 为事实来源；本文件说明 Web 双模式保存、按记录版本和迁移边界。结构见 `apps/server/database/README.md`。

## 读取

`GET /api/v1/workspace`，认证后返回统一 envelope，data 为：

```json
{
  "serverRevision": 3,
  "workspace": {"schemaVersion":1,"projects":[],"tasks":[],"habits":[],"rewards":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}},
  "recordVersions": {"projects":{},"tasks":{},"habits":{},"rewards":{},"settings":1}
}
```

- workspace 是从 projects/tasks/habits/habit_checkins/rewards/user_settings 在一致事务内读取并组装的 DTO；不代表数据库整份 JSON 保存。
- 未初始化账号返回 serverRevision=0，空项目任务、默认设置和 `{projects:{},tasks:{},settings:0}`。
- recordVersions 含所有当前及软删除记录版本。空列表不一定表示从未初始化，应以 serverRevision 判断。
- ID 保留客户端稳定字符串，以 utf8mb4_0900_bin 精确区分大小写及末尾空格。日期与父子语义继续遵循 desktop-workspace-v1.md。

## 按记录保存

`POST /api/v1/workspace/changes`，请求为：

```json
{
  "projects": [],
  "tasks": [{"id":"existing-task","expectedVersion":2,"value":null}]
}
```

- projects/tasks 是必填数组，habits 和 rewards 为可选数组（分别支持一键打卡习惯与目标心愿奖励同步），每条变化包含 id、expectedVersion、value。value 为完整实体或 null（删除）；实体 ID 必须与变化 ID 相同。
- 创建 expectedVersion=0；修改、删除和恢复用 GET 返回的该记录版本。恢复已删除 ID 也必须匹配删除版本，不能当新 ID 盲写。
- 可选 settings 为 `{expectedVersion,value:{reduceMotion,dailyEntertainmentMinutes}}`；不改变设置时省略。
- 普通保存只提交差异，不传整份 workspace，也不比较全局 serverRevision；两端改不同任务可分别成功。同一记录旧版本返回409，全批次及历史事件全部回滚。
- 涉及多个记录的项目/总任务操作在一个 changes 内提交。服务端在事务内合并、校验关系、计算阶段派生状态并写入相应变化和历史。
- 已确认并备份的整体恢复才传可选 expectedServerRevision。它与所有受影响记录版本一起校验，拒绝覆盖用户未读取的新记录。
- 成功返回完整最新聚合 DTO 和记录版本。前端仅在成功后更新页面；失败不显示已保存，409不自动覆盖重试。

## 首次导入

`POST /api/v1/workspace/import` 接受 `{expectedServerRevision:0,workspace}`。仅尚未初始化的账号允许；已初始化返回409。首次游客记录迁入前须确认并创建本地备份；游客副本独立保留。选择空云端也通过 import 标记初始化，避免重复迁移提示。

旧 `PUT /api/v1/workspace` 已停用，返回410及中文升级提示。历史客户端的整份写入不能覆盖新表。

## 存储与历史

- 每个项目、任务有独立行；每日安排是 tasks 的日期列，跨天任务不重复展开为每天一条。
- 删除为软删除并递增记录版本，保留 task_events 和删除版本。
- task_events 与任务修改同事务写入，支持 created/updated/completed/reopened/rescheduled/deleted/restored/imported。迁入或恢复已完成任务不当作当天新完成操作。
- 旧快照启动时校验后迁入分表；原记录保留作为备份，不再业务写入。迁移保留 ID、顺序、关系和完成时间，可重复执行；无法还原旧系统未记录的历史操作或原创建时间。
- 所有路由认证；userId 由登录会话决定，请求体不能指定。项目及父任务引用必须属于同一用户。记录版本与数据库迁移版本是不同概念。
- 普通任务完成数与总任务完成数应分别统计，避免父子重复计数；当前状态统计与完成操作次数也需区分。

Web 保留30秒及返回前台读取同步，未登录仍本地保存。番茄钟与宠物偏好仍本地；离线写入队列、自动冲突合并、实时推送、重复任务执行记录和统计报表页面不在本次范围。
