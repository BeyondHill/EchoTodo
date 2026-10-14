# Taskloom服务端首版实施计划

> For agentic workers: 使用 superpowers:subagent-driven-development 按任务实施，遵循测试先行；用户已授权开始实施，不进行提交、推送或部署。

**Goal:** 在指定 Go 模板上交付账号认证与个人工作区保存的服务端闭环。

**Architecture:** 模板导入 apps/server，保留模块化单体和 MySQL/sqlc/Goose。Identity 管理用户与持久化会话，Workspace 保存按用户隔离的 JSON 快照；HTTP 层通过经过验证的身份调用 Service。

**Tech Stack:** Go、Gin、MySQL 8.4、sqlc、Goose；沿用模板锁定依赖。

**Spec:** ../specs/2026-10-10-server-mvp-design.md（2026-10-10 用户确认开始实施）。

## Global Constraints

- 只新增 apps/server 和本轮相关文档；客户端不接入，不覆盖现有改动。
- 不新增生产依赖、不联网安装；GOPROXY=off，依赖缺失时先确认。
- JWT access 15 分钟，refresh 30 天；固定算法并检查 iss/aud/sub/exp；刷新原子轮换，退出即时撤销。
- 请求体最多 1 MiB，版本上限为 JavaScript 安全整数；服务端不接受本地 revision。
- 工作区所有关系、状态与日期完整校验；CAS 写入冲突返回 409。
- 单元测试只替换外部存储；不运行客户端全量测试。

## Task 1: 模板导入与账号模块

Files: apps/server 基座；internal/modules/identity/{service,auth,ports,errors}.go；identity/mysqlrepo/session.go；internal/platform/token；database/{queries,migrations}/sessions。

Interfaces: identity.Service 提供 Register、Login、Refresh、Authenticate、Logout；Principal 包含 User、FamilyID。HTTP 层通过 Service 获得可信身份；认证错误使用 identity 稳定领域错误。

- [x] 导入 main 提交 6452988 的模板并重命名 module 为 github.com/BeyondHill/Taskloom/apps/server，不初始化嵌套 Git。
- [x] 先写用户注册冲突、密码错误、令牌过期/算法限制、刷新重放、退出撤销、禁用用户测试。
- [x] 使用 `go test ./internal/modules/identity/... ./internal/platform/token/...` 确认红灯；仅实现使这些行为通过的代码。
- [x] 写 MySQL sessions 迁移和查询；生成 sqlc 代码，不手改生成目录。
- [x] 运行同一测试子集，检查不泄露 token/password/hash。

注册公开 DTO 示例：`{"username":"reader","password":"a-long-passphrase","nickname":"读者"}`；登录错误统一返回 401；数据库唯一冲突返回 409。

## Task 2: 工作区模块

Files: internal/modules/workspace/{model,validation,service,ports,errors}.go、mysqlrepo/repository.go；database/queries/workspaces.sql；独立 Goose workspaces 迁移。

Interfaces: `workspace.NewService(store Store)`；`Load(ctx context.Context,userID uint64) (Snapshot,error)`；`Save(ctx context.Context,userID uint64,expectedRevision uint64,state Workspace) (Snapshot,error)`。Snapshot JSON 为 serverRevision/workspace；Store 提供按用户 Load 和 CAS Save。

- [x] 写合法保存、失效引用、重复 ID、完成时间、阶段状态、日期、旧版本、并发初始化、失败保护及用户隔离测试。
- [x] `go test ./internal/modules/workspace/...` 确认预期失败。
- [x] 实现严格工作区模型、完整校验、Service、MySQL JSON 快照 CAS adapter。
- [x] 返回空工作区版本 0；失败不更新版本；禁止把其他用户 ID 放入请求体。
- [x] 运行相同工作区测试子集。

快照示例：`{"serverRevision":0,"workspace":{"schemaVersion":1,"projects":[],"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}`。

## Task 3: HTTP、配置、组装与交付

Files: identity/api、workspace/api、internal/transport/httpapi/{router,business_test}.go、internal/config、internal/app/api.go、api/openapi.yaml、configs/config.example.yaml、compose.yaml、README.md。

Consumes: 前两任务 Service；真实 bcrypt/JWT 与测试 Fake 存储。Produces: 完整 `/api/v1/auth/*`、`/api/v1/users/me`、`/api/v1/workspace` 路由。

- [x] 写配置缺密钥拒绝、认证保护、工作区读写、未知字段、冲突和限流的 HTTP 测试；先验证失败。
- [x] 加入 Auth 强类型配置与启动校验，默认关闭业务；启用必须配置 MySQL 和密钥。
- [x] 加认证路由、身份中间件、有容量边界的 IP 限流和密码并发限制；未知字段和 null 必填字段返回明确错误。
- [x] 应用组装业务依赖；健康检查骨架仍可无外部依赖启动。
- [x] 更新 OpenAPI、开发说明、Compose 与本地配置样例；保留原模板来源。
- [x] 生成 sqlc，格式化，仅运行 identity、workspace、token、相关 HTTP/config 子集；编译 cmd/api 与 cmd/migrate。
- [x] 独立审查安全、CAS、事务和规范一致性，修复重要问题后再验证对应子集。
- [x] 若已有可用 MySQL，按新增测试环境验证迁移与真实持久化；没有时明确记录未验证限制，不下载镜像。

## 实施记录

- 2026-10-10：用户批准方案并开始实施；客户端接入留待下一增量。
- 工作目录沿用当前项目，因为三端代码多数尚未提交；修改范围限定 apps/server 和本轮文档，不搬动现有文件。
- 已完成全部任务，未提交或推送。
- 相关单元/HTTP测试：11 个包通过，含子测试共 149 个 pass 事件；未运行客户端回归。
- API 和迁移入口编译通过；真实 API 进程的 readiness、注册、登录、工作区读写、刷新、me 与退出冒烟通过。
- 独立临时 MySQL 8.4 容器：三份迁移通过，初次 8 个并发写入仅 1 个成功，其余 409；后续 CAS、重新连接读取、隔离、刷新重放/并发、注销和禁用验证通过。
- sqlc 重生成无差异；OpenAPI YAML 和 86 个本地引用检查通过；Compose config 校验通过。
- 独立审查发现并修复：工作区错误泛化、MySQL ai_ci 用户名别名绕过账号限流、私有配置进入镜像风险。最终复核通过。
- 真实数据库检查复现并修复上游模板的 DSN time_zone 缺少 SQL 引号问题；最小复现测试由红转绿。
- Docker 排除行为使用 FROM scratch 及虚构标记文件实际构建验证；六个私有文件排除，两份公开示例保留；未构建业务 Docker 镜像或部署。
- Windows CGO 未启用，无法运行 -race；普通并发测试和真实 MySQL 并发验证已执行。
