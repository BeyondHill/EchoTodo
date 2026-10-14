# 服务端关系型任务存储设计

用户已批准项目、任务、设置分表，并补充任务变更历史，保留 Web 登录云端／游客本地双模式。沿用 Go、MySQL 8、database/sql、sqlc、Vue 和现有依赖，不新增依赖、不自动提交、不删除旧数据。

## 存储

- 新增 projects、tasks、user_settings、task_events。users、session_families、sessions、goose_db_version 保留；workspaces 只保留旧快照备份，不再接受业务写入。
- projects/tasks 用 (user_id,id) 联合主键，id 保留客户端稳定字符串，使用 utf8mb4_0900_bin（NO PAD）区分大小写与末尾空格。项目、父任务外键带 user_id。tasks 日期、状态、分类等独立落列，每个总任务、普通任务、子任务都是独立行。
- 每条项目、任务、设置有 version；删除采用 deleted_at 并递增版本，保留历史及删除版本。sort_order 保留既有列表顺序。
- tasks.scheduled_on 是单日安排，start_on/due_on 是跨天区间。每日视图查询这些列，不展开重复任务、不新增每日独立完成语义。
- user_settings 同时保存 server_revision 作为聚合读取同步游标。它不用于普通记录更新的全局冲突检查。所有本账号写入先锁定设置行，在短事务内比较受影响记录版本、更新记录和事件，避免关系校验竞态。
- task_events 保存任务创建、修改、完成、撤回完成、调整安排、删除、恢复和旧数据迁入的事实；同一次更新可写多个分类事件。details 保存必要的前后字段及事件时项目/分类，不能把迁入的已完成任务当作当天新完成；只在真实完成差异上写完成事件。历史从迁移时开始，不伪造历史操作。
- 所有新表、新字段都有中文 COMMENT；账号隔离、枚举、版本、完成状态、日期范围通过数据库／服务端共同校验。业务时间 UTC，日历日期保持本地日期语义。

## API 契约

GET /api/v1/workspace 返回 {serverRevision,workspace,recordVersions}。workspace 的形状继续为 {schemaVersion:1,projects,tasks,settings}，它是分表读取的 DTO，不是数据库快照。

recordVersions 为 {projects:{[id]:number},tasks:{[id]:number},settings:number}，包括删除记录版本，使恢复备份需要显式校验删除版本。未初始化账号返回 serverRevision=0、空映射、settings=0。

POST /api/v1/workspace/changes 请求：
```json
{"projects":[{"id":"project-id","expectedVersion":1,"value":null}],"tasks":[{"id":"task-id","expectedVersion":2,"value":{"id":"task-id","title":"修改后标题","description":"","nextStep":"","kind":"task","status":"todo","important":false,"urgent":false,"category":"work","projectId":null,"parentId":null,"scheduledOn":null,"startOn":null,"dueOn":null,"reminderAt":null,"completedAt":null}}],"settings":{"expectedVersion":1,"value":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}
```

- projects/tasks 是必填数组，可为空；每项必须有 id、expectedVersion、value；value=null 表示删除，创建 expectedVersion=0，更新/恢复/删除使用返回的记录版本。value.id 必须与 id 相同。settings 可省略。
- 可选 expectedServerRevision 只用于用户已确认并备份的整体替换，拒绝覆盖未读取的新记录。正常保存不传这个字段。
- 整个 changes 在一个事务内校验、落库；冲突返回409且任何部分都不保存。不同记录的旧全局版本不阻塞保存。
- 服务端合并变化后校验完整关系、账号归属，重新计算有子任务的总任务状态，状态和完成时刻一并持久化；响应返回事务内一致的最新聚合视图和全部版本。
- POST /api/v1/workspace/import 接受现有 {expectedServerRevision:0,workspace}，仅首次初始化为空时允许。游客上传前仍需用户确认和本地备份；导入标记初始化，即使选空工作区也不重复提示。
- PUT /api/v1/workspace 停用，返回410和中文升级提示，防止旧客户端覆盖新分表。
- 单个 CRUD 操作通过只包含一条记录的 changes 提交；批量接口支持当前 UI 的项目删除、总任务子任务联动和已确认备份恢复，不把整份工作区作为写入载荷。

## 迁移

新增 Goose DDL 只建表，不改历史迁移，不删除 workspaces。启动前／启动初始化执行 Go 数据迁移：逐账号锁定设置及旧快照，先完整校验再保留原 ID、顺序、关联、日期和完成时刻写入分表；旧 server_revision 保留。重复运行已迁账号不重复插入、不覆盖新数据；任何账号迁移失败阻止启用分表，旧快照保留。

## Web

聚合视图和版本映射一同跟随当前会话保存。云端 mutate 计算当前视图到候选视图的差异，只发送变化记录及其版本；成功后使用服务端响应替换视图。错误/409不显示保存成功，不自动覆盖重试。游客仍走 IndexedDB，账号切换和迟到响应防护保留；30秒/前台同步保留。

## 验证范围

只运行本次相关测试：记录差异构造与版本解析、账号隔离/失败不更新 UI、服务端请求校验、事务版本冲突和父子派生状态；MySQL 实际迁移、中文注释与旧快照核对、独立任务并发修改、同任务冲突、删除及事件原子性。统计查询能力通过实际 SQL 验证，不新增报表页面。
