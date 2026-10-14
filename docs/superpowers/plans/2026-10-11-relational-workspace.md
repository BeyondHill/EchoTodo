# 服务端项目任务分表实施计划

**Goal:** 每个项目和任务独立落库，Web 按记录保存，历史事件可供后续统计。

**Architecture:** 新增关系表及按版本提交变化的事务接口，聚合读取保留当前 UI 模型。旧快照留作备份，通过可重入迁移转换后停止旧写入口。

**Tech Stack:** Go、MySQL 8、database/sql、sqlc、Vue、TypeScript；不新增依赖。

**Spec:** ../specs/2026-10-11-relational-workspace-design.md

## 约束

保留所有现有改动；不自动提交、推送或删除数据。表字段注释全部中文。日常保存按记录版本校验；整份恢复必须用户确认并备份。只验证本次相关功能。

## Task 1：数据库结构与迁移文档

- [x] 在 database/migrations/20261011000200_create_relational_workspace.sql 新增 projects/tasks/user_settings/task_events，中文注释、联合外键、统计索引、软删除版本。
- [x] 保留 workspaces 及其历史迁移；运行 Goose up，核对新增约束和中文注释。

## Task 2：服务端事务读写

- [x] 在 internal/modules/workspace 补充 RecordVersions、ChangeSet、合并／校验及测试，先复现无逐条保存、旧全局版本阻止独立修改的问题。
- [x] 新增 mysqlrepo/records.go 与相关测试：可重入旧数据迁移、按 user_id 锁定设置、逐条版本校验、软删除、事件同事务写入、一致读取。
- [x] api 增加 /workspace/changes、/workspace/import，停用 PUT；app 接入分表 repository。
- [x] 只执行 workspace 相关测试和 app 编译，实际 MySQL 验证迁移及版本冲突。

## Task 3：Web 按记录接入

- [x] domain/serverWorkspace.ts 支持严格 recordVersions 解析；新增 workspaceChanges.ts 差异构造与测试。
- [x] serverClient.ts 新增 importWorkspace/applyWorkspaceChanges；useWorkspace.ts 持有会话绑定的版本映射，日常 mutate 提交差异，确认恢复传 expectedServerRevision。
- [x] 更新直接相关 API/运行时测试，确认不上传未变化记录、跨账号防护及失败不更新 UI。
- [x] 执行相关 Node 测试、Web typecheck，不跑无关全项目测试。

## Task 4：联调与结构交付

- [x] 将旧云端快照实际迁入新表，逐项核对 ID、关联、日期、状态及字段；不生成虚假完成历史。
- [x] 验证不同任务可分别更新、同一任务旧版本409，父子状态和事件一致，PUT旧入口410。
- [x] 从实际 SHOW CREATE TABLE 更新 database/schema.sql 与 README 字段字典，更新 contracts/server-workspace-v1.md 和 OpenAPI。
- [x] 审阅增量修改，记录验证及遗留事项。

## 验证与评审记录

- Web 直接相关测试48项和 typecheck 通过；服务端 workspace 测试、工作区业务路由、DSN测试及 app 编译通过。
- 已有本机 mysql:8.0 镜像的 tmpfs 隔离库：8个真实仓储场景通过，覆盖并发、批次/事件回滚、账号隔离、派生状态、删除恢复、精确ID和可重入迁移。
- 临时18083 API搭配真实 Web client 完成注册登录、导入、变化提交、并发/冲突、父子完成撤回、删除恢复、账号隔离及410联调。SQL直接查询状态及事件计数，冲突伴随创建为0行。临时API及tmpfs容器已停止回收。
- 开发库：1个旧工作区、1个项目、10条任务逐字段核对一致，关系、列表顺序、UTC时间和旧版本保留。旧workspaces CHECKSUM为2379958581，迁移前后不变；10条imported事件，无伪造completed事件；重跑迁移不新增事件。
- 最终9张表、75个字段中文注释无遗漏，开发服务18082就绪；未新增依赖、联网安装、自动提交或全项目测试。
- 评审发现并已修正：重复键INSERT升级锁死锁（改无变化ON DUP排他锁及固定ChangedRows）；PAD SPACE编号别名覆盖（新增004改utf8mb4_0900_bin，并复核10个FK）；父阶段完成时间不信任请求中的派生时刻。
- 历史记录从迁移开始，旧系统未保存的操作历史和创建时间无法还原；旧客户端整份PUT需要升级。统计报表、专注记录云端化和重复任务不在本次范围。
