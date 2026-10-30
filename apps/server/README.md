# 回响 / EchoTodo 服务端

2026-10-30：源码模块更名为 EchoTodo；实际数据库、TASKLOOM 环境变量、JWT/Redis/监控标识与外部开发/发布服务仍保持原值，不需要因品牌更名重建账号或数据库。见[品牌兼容说明](../../docs/branding.md)。Git remote 和外部仓库未随 Go module 改名。

基于用户指定的 [chenbb0128/go-template](https://github.com/chenbb0128/go-template) main 归档（提交前缀 6452988）开发，沿用 Gin、MySQL 8.4、database/sql、sqlc、Goose、Viper、slog、OpenAPI、Metrics/Tracing，以及可选 Redis/Asynq。未新增第三方依赖版本。

## 本轮交付

- 注册、登录、刷新令牌、退出、当前用户资料。
- bcrypt 密码哈希、固定 HS256 JWT、256-bit 随机 refresh token（仅保存哈希）。
- MySQL 会话 family 原子轮换、重放撤销和退出撤销；禁用与撤销立即阻止后续认证。
- 注册/登录/刷新共用 IP 限流，登录另有账号限流，密码计算限制并发，超限返回 429。
- 项目、任务、设置分表，每个普通任务、总任务和一级子任务独立落库。
- 按记录版本保存变化，冲突返回 409；父子状态、软删除与任务历史在同一事务内保存。不同任务更新不因全局版本变化互相冲突。
- MySQL migrations、sqlc 查询和 [OpenAPI](api/openapi.yaml)。

前端对接请先看 [前端接口对接指南](api/FRONTEND_INTEGRATION.md)，机器可读定义见 [OpenAPI](api/openapi.yaml)。完整表结构见 [中文表结构与字段字典](database/README.md) 和 [完整 CREATE TABLE SQL](database/schema.sql)。当前共 9 张表、75 个字段，全部带中文注释。`projects`、`tasks`、`user_settings`、`task_events` 保存业务记录；`workspaces` 仅保留旧快照备份。任务日期、状态、分类独立落列，支持直接 SQL 查询和后续统计。

Web 已接入账号与双模式保存：未登录保存到本机，登录后项目、任务、每日安排和工作区设置自动保存到当前账号的 MySQL 工作区。首次云端为空且本机有记录时须确认并备份再迁移；退出恢复独立的游客工作区，云端保存不覆盖游客数据。页面可见时每 30 秒及返回前台读取其他设备更新，409 保留错误并停止自动刷新，要求用户核对。Flutter 和 iOS 尚未接入；番茄钟、宠物偏好、离线队列、自动合并、实时推送及生产部署不在范围内。

## 本地开发

Go 最低 1.24.3，本次验证使用 Go 1.26.6、MySQL 8.4。Go module 独立于 pnpm。

以下命令在 apps/server 工作目录执行。无外部数据库时可启动健康检查骨架，业务路由默认关闭：

```powershell
go run ./cmd/api
```

业务 API 必须启用数据库与认证，并使用随机私有签名密钥。当前终端设置示例：

```powershell
$taskloomSigningBytes = New-Object byte[] 32
$taskloomRandom = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$taskloomRandom.GetBytes($taskloomSigningBytes)
$taskloomRandom.Dispose()
$env:TASKLOOM_AUTH_SIGNING_KEY = [Convert]::ToBase64String($taskloomSigningBytes)
$env:TASKLOOM_DATABASE_ENABLED = 'true'
$env:TASKLOOM_DATABASE_DSN = 'taskloom:taskloom_pass@tcp(127.0.0.1:3306)/taskloom'
$env:TASKLOOM_AUTH_ENABLED = 'true'
go run ./cmd/migrate -command up
go run ./cmd/api
```

DSN 是本地示例，需要先创建开发数据库和账号；不要指向既有生产数据库。数据库会话使用 UTC，日历日期保持 YYYY-MM-DD。关闭终端后环境变量不保留；实际环境使用稳定私有密钥，不提交真实密码或密钥。

可复制 configs/config.example.yaml 为已忽略的 configs/config.local.yaml，以 -config 显式读取。示例启用业务并将密钥留空，未注入私有密钥时启动明确失败。.env.example 仅供参考，Go 不自动读取 .env。

## Docker 开发环境

### 使用现有 docker-develop（本机已配置）

开发基座为 `C:\Develop\Docker\docker-develop`，项目登记名 `taskloom-server`，服务名 `go-taskloom-server`，API 地址 [http://127.0.0.1:18082](http://127.0.0.1:18082)。共享已有 MySQL，使用独立 `taskloom_dev` 数据库及限定该库权限的 `taskloom_local` 账号；不需要 Redis。

当前配置使用 Docker Desktop 引擎。本次没有切换 Ubuntu 引擎或修改原 WSL 启停入口；两套引擎的数据与镜像分别管理，不能把此处的数据库视为已在 Ubuntu 初始化。

在基座目录执行以下命令，仅启动 EchoTodo 与已存在的共享 MySQL：

```powershell
cd C:\Develop\Docker\docker-develop
docker start docker-develop-mysql-1
docker compose up -d --no-build --pull never --no-deps go-taskloom-server
docker compose logs --tail 80 go-taskloom-server
Invoke-RestMethod http://127.0.0.1:18082/ready
```

启动命令为 `sh scripts/docker-develop-start.sh`，会复用已有 Go 镜像和模块缓存离线编译 API/migrate，执行 `up` 迁移，成功后启动 API。迁移或编译失败会停止启动，不下载镜像、模块或新工具链；缓存缺失时需先按项目协作规则确认联网安装。修改服务端代码后，执行 `docker compose restart go-taskloom-server` 重新编译并启动。仅停止 EchoTodo 使用 `docker compose stop go-taskloom-server`，共享 MySQL 可继续供其他项目使用。

随机数据库密码和稳定签名密钥保存于 `configs/config.docker-develop.local.yaml`，已被 Git 和 Docker 构建忽略。启动时显式读取该文件，原有基座 `.env` 不需改动。不要提交、删除或重新生成正在使用的私有配置，替换签名密钥会使已有 access token 失效。当前仅授予 `up` 迁移需要的权限，未授予 `DROP`。

基座 `projects.json` 和主 Compose 仅追加本项目，`docker-compose.override.yml` 为 EchoTodo 指定本机已有镜像并将 API 绑定 loopback；修改前的三份配置已保存到基座 `backups/taskloom-setup-*`。面板重新生成项目服务后，该 override 仍生效。不要执行全栈 `up` 或 `--remove-orphans` 来启动 EchoTodo。

### 独立 Compose（可选）

先设置 TASKLOOM_AUTH_SIGNING_KEY，再执行：

```powershell
docker compose up -d --build
```

默认启动 MySQL、迁移和 API。API 地址 http://127.0.0.1:8080，MySQL 主机映射端口 13306，默认端口绑定 loopback。--profile background 可额外启动 Redis/Worker，当前没有业务队列任务。

Compose 是开发配置，示例密码不能用于生产。独立 Compose 构建会下载已锁定依赖和镜像，本次未执行；已有 docker-develop 接入使用上面的离线方式。

## 接口

| 方法 | 路径 | 认证 |
|---|---|---|
| POST | /api/v1/auth/register | 无 |
| POST | /api/v1/auth/login | 无 |
| POST | /api/v1/auth/refresh | refreshToken |
| POST | /api/v1/auth/logout | Bearer |
| GET | /api/v1/users/me | Bearer |
| GET | /api/v1/workspace | Bearer |
| POST | /api/v1/workspace/changes | Bearer |
| POST | /api/v1/workspace/import | Bearer |
| PUT（已停用，410） | /api/v1/workspace | Bearer |

成功响应 {code:0,message:"success",data:...}，注册 201，退出 204 无响应体。用户 ID 为十进制字符串。

用户名限定 ASCII 3–64 字符，保存和查找使用小写。密码按 UTF-8 字节计 8–72，不 trim。Access 默认 15 分钟，Refresh 默认 30 天且不滑动延期。客户端必须串行刷新；重放旧 refresh 会撤销整条 family，需重新登录。退出仅撤销当前会话。

首次读取返回版本 0、空工作区和空记录版本。首次导入使用 `POST /api/v1/workspace/import`，示例：

```json
{
  "expectedServerRevision": 0,
  "workspace": {
    "schemaVersion": 1,
    "projects": [],
    "tasks": [],
    "settings": { "reduceMotion": false, "dailyEntertainmentMinutes": 90 }
  }
}
```

成功返回 `{serverRevision,workspace,recordVersions:{projects,tasks,settings}}`。日常保存使用 `POST /workspace/changes`，只提交变化的记录及其 `expectedVersion`；创建版本为 0，删除使用 `value:null`，恢复使用删除后的版本。`serverRevision` 是聚合读取同步游标，不是普通任务更新的全局锁。已确认并备份的整体替换额外传 `expectedServerRevision`，避免覆盖未读取的新记录。用户归属由会话确定，body 不接受 `userId`；409 后应重新读取并核对，不自动覆盖。详见 [契约](../../contracts/server-workspace-v1.md)。

启动时逐账号校验并迁入旧 `workspaces`，保留原 ID、顺序、关系、日期、完成时刻和版本；重复启动不覆盖新表。迁入仅记录 `imported`，不伪造当天完成历史；旧快照保留且不更新。迁移失败停止启动，请检查错误及备份，不手动删除记录绕过。请先运行 Goose up 再启用新 API；旧 PUT 返回中文升级提示，旧客户端需同步升级。

JSON 对象必须严格匹配字段；必填字段缺失或 null 返回 422；nullable 关系和日期可缺省或 null。字段长度、数组数量和 1 MiB 请求体有限制，详见 OpenAPI。任务校验返回字段路径及稳定原因，例如 workspace.tasks[0].dueOn / date_range。

## 验证

仅运行本轮相关范围，不运行客户端回归：

```powershell
go tool sqlc generate
go test ./internal/modules/workspace/... -count=1
go test ./internal/platform/database -run TestNormalizeMySQLDSN -count=1
go test ./internal/transport/httpapi -run TestBusinessWorkspaceAuthenticationAndRecordChanges -count=1
go test ./internal/app -run '^$'
```

关系存储真实 MySQL 集成测试为显式 opt-in，数据库名必须以 _test 结尾，须使用已执行迁移的专用临时测试数据库：

```powershell
$env:TASKLOOM_TEST_MYSQL_DSN = 'test_user:test_password@tcp(127.0.0.1:13384)/taskloom_test'
go test ./internal/modules/workspace/mysqlrepo -run TestRecordsMySQLIntegration -count=1 -v
```

测试创建随机账号和任务，不自动 drop 数据库；测试容器由创建者回收，不得指向业务库。

2026-10-10：在本机已有 MySQL 8.4 镜像的独立 tmpfs 容器中验证三份迁移、账号与会话轮换/重放/退出/禁用、并发 CAS、重新连接读取和用户隔离。本轮没有验证生产环境、Docker 构建或客户端联调。当前 Windows 环境未启用 CGO，-race 无法执行。

2026-10-11：使用现有 docker-develop Go 1.25.13 镜像、离线模块缓存及共享 MySQL 8.0.46 启动EchoTodo，三份迁移通过。真实 HTTP 冒烟验证健康、注册、登录、当前用户、工作区初始化/保存/版本冲突、重启就绪、工作区持久化与签名密钥稳定、刷新、退出撤销；测试账号及关联数据已清理。Compose 生效配置确认 API 只监听本机 `18082`，未注入共享 MySQL root 密码。未运行客户端回归、全项目测试或联网安装。

## 边界

- Service 不依赖 Gin、sqlc 或数据库事务对象；adapter 使用现有 sqlc 和 database/sql，生成代码不手改。
- 业务组装位于 internal/app/api.go，保留上游 DEVELOPMENT.md 作为参考；EchoTodo 实际接口以本 README 和 OpenAPI 为准。
- 限流为单实例进程内状态，重启重置，不支持多实例共享限流。
- 会话历史用于重放检测，本轮未实现过期清理、找回密码或用户删除。
- 未自动提交、推送、配置远端或发布。
