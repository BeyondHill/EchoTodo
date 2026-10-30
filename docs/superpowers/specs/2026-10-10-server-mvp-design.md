# EchoTodo服务端首版方案草案

日期：2026-10-10（Asia/Shanghai）。状态：用户已确认开始实施；本轮交付服务端，客户端接入留待下一增量。

## 基座与已核对事实

- 用户指定基座：https://github.com/chenbb0128/go-template.git。
- 本次从 GitHub 官方 archive 接口取得 `main` 源码，归档对应提交前缀 `6452988`。
- 模板采用 Gin、MySQL 8.4、database/sql、sqlc、Goose；具备 Viper 配置、slog 日志、统一 JSON 响应、请求校验、健康检查、CORS、Metrics、Tracing、Docker Compose。
- Redis 和 Asynq 已有基础设施实现，默认可关闭；没有注册、登录、鉴权或业务队列处理器。
- `identity` 已有 users 表、领域模型、UserStore Port、sqlc 查询及 MySQL adapter，可继续扩展。
- 模板 go.mod 声明 Go 1.24.3，本机 Go 为 1.26.6；本次未验证模板编译或测试。
- EchoTodo已有 Web、Flutter 桌面和 SwiftUI iOS 源码；任务、项目语义相近，存储分别为 IndexedDB 和设备本地 JSON。
- 客户端 revision 是本地提交序号；番茄钟跨端格式尚未统一。

## 三种首版路径

| 路径 | 交付 | 取舍 |
|---|---|---|
| 仅业务 API | 任务、项目接口与数据库保存 | 身份和数据归属需要另定，难以直接用于个人多设备保存 |
| 账号与个人工作区（推荐） | 注册、登录、认证、个人工作区读取与保存 | 最快完成可认证、可持久化、有冲突保护的服务端闭环；冲突要求明确处理 |
| 完整多端离线同步 | 账号、实体增量、离线队列、删除记录、冲突合并及三端接入 | 范围明显更大，需要先定义并验证完整同步协议 |

建议选择第二条路径。本草案描述服务端交付，客户端接入单独确认；推荐后续首先接 Web。首版不宣称支持自动多端离线合并。

## 工程结构

- `apps/server/`：从指定模板导入源码，保留独立 go.mod、go.sum、OpenAPI、迁移、Compose 和 Go 工具链。
- Go module 使用 `github.com/BeyondHill/EchoTodo/apps/server`；本地模块已更名，外部仓库与部署地址不自动改名，见 ../../branding.md。
- 保留 `cmd/api`、`cmd/migrate`、`cmd/worker` 入口和 `internal/app` 组装方式。
- 扩展 `internal/modules/identity`；新增 `internal/modules/workspace`，各自使用 model、errors、ports、service、api、mysqlrepo 的结构。
- Handler 负责 DTO 和协议转换；Service 使用模块 Port，不依赖 Gin、sqlc 或数据库事务对象；MySQL adapter 负责持久化。
- 使用模板已锁定依赖，不引入 ORM、额外 HTTP 框架或新的生产依赖；已有间接依赖被业务直接使用时同步调整 go.mod。
- 2026-10-30 品牌与模块名更新为 EchoTodo，配置前缀、数据库、JWT/Redis 与可观测性命名空间继续兼容 Taskloom；不运行模板自动初始化 Git、提交或推送步骤。
- Redis、Worker、Tracing 保留但不作为此闭环的必要运行依赖。

## 账号认证

沿用模板 users 表的 username 与 password_hash，不接邮箱、短信或第三方登录。

接口采用 `/api/v1`：

- `POST /auth/register`：校验用户名和密码，bcrypt 保存密码哈希；用户名由数据库唯一索引保证唯一。返回公开用户信息，不返回密码哈希。
- `POST /auth/login`：用户名或密码错误返回同一错误；禁用账号不能登录。
- `POST /auth/refresh`：轮换 refresh token，原令牌不能重复使用。
- `POST /auth/logout`：撤销当前会话。
- `GET /users/me`：通过认证读取当前用户公开信息。

认证使用模板设计中的短期 JWT access token（15 分钟）和至少 256-bit 随机 refresh token（30 天）。JWT 固定允许的算法并验证 issuer、audience、subject、expiry；签名密钥从私有配置读取并在启动时校验，不能使用模板示例或固定默认密钥。

为减少首版必要依赖，refresh token 的哈希、family、有效期和轮换状态保存在 MySQL 会话表；原值只返回客户端，不存库、不写日志。刷新在事务中原子轮换；重复使用已轮换令牌时撤销该 family。受保护请求同时检查会话与用户状态，使退出、撤销和禁用立即生效。

公开认证接口应限制请求频率和并发密码计算，超限返回 429；单实例首版可使用有容量边界的进程内限流。未实现共享限流前不宣称支持多实例统一限流。

客户端 token 保存、Cookie/CSRF 方案及 CORS 来源在客户端接入时明确，本草案不修改现有客户端身份状态。

## 个人工作区与数据契约

每个用户一个工作区；保留当前任务、项目和设置字段，以及稳定字符串 ID、一级子任务和兼容 building 字段。日期继续采用 Gregorian `YYYY-MM-DD`；完成与提醒时刻采用带时区的 RFC3339。

首版使用 MySQL JSON 工作区快照：user_id 为唯一归属，独立保存 server_revision 和 updated_at。读取和保存接口分别为：

- `GET /api/v1/workspace`：返回 `{ serverRevision, workspace }`；从未保存的用户返回空工作区和服务端版本 0。
- `PUT /api/v1/workspace`：接收 `{ expectedServerRevision, workspace }`，完整校验后原子保存，成功返回递增的服务端版本及已保存快照。

远端 workspace 包含 schemaVersion、projects、tasks、settings；客户端本地 revision 不进入远端工作区契约。未知远端 schemaVersion 拒绝保存；服务端不将各设备的 revision 相互比较。

保存必须满足：

- 所有归属从经过验证的认证身份取得，请求体不能指定其他用户。
- expectedServerRevision 必须是非负安全整数；版本不匹配返回 409，客户端不能自行改版本强行重试。
- 新建版本 0 的并发写入以 user_id 唯一约束处理；后续写入使用比较版本的原子更新，防止并发覆盖。
- 校验字段类型、枚举、标题、ID 唯一性、真实日期、日期范围、项目引用、父子关系和同项目约束。
- 校验完成状态与 completedAt 一致、阶段状态由子任务派生、已完成项目不含未完成任务。
- 服务端拒绝不一致快照并返回明确错误，不偷偷修改任务状态或覆盖用户输入。
- 请求体和字段长度设定明确上限；超限返回 413 或 422，不部分保存。
- 保存失败不返回成功、不递增版本，客户端接入时继续区分本地已保存和远端已保存。

本轮不提供任务或项目删除 API；不直接拆分为实体增量协议。此路径支持读取最新快照并提交基于该快照的修改，不包含自动合并、后台轮询或多端实时同步。

## 客户端与旧数据边界

- 此服务端增量不改 Web IndexedDB 数据库名称、不迁移现有设备文件、不自动上传本地数据。
- 首次关联账号时，后续客户端方案必须明确空远端初始化、已有远端数据、冲突和退出账号后的数据隔离。
- 任何整体替换前先提供旧数据备份并由用户确认；未经确认不以云端快照覆盖本地记录。
- 番茄钟、运行中会话、娱乐统计、宠物隐藏偏好、震动音效偏好不进入本轮远端契约。
- 不开发通知推送、管理员后台、多人协作、AI、生产部署或发布。

## 验证与验收

只验证本次服务端增量直接涉及的模块及配置/路由组装：

- Identity：注册冲突、密码验证、用户禁用、令牌过期、算法限制、刷新轮换与重放、退出撤销、限流。
- Workspace：合法任务与项目保存、错误引用和阶段状态拒绝、用户间隔离、旧版本冲突、初次并发保存和持久化失败保护。
- HTTP：401、409、422、429 的统一响应、严格 JSON、业务路由与模块组装。
- 编译 API 和迁移入口；OpenAPI 更新与实际请求响应保持一致。
- 若已有可用 MySQL，再验证迁移、保存和重启读取；没有 MySQL 时明确报告适配层未做真实数据库验证，不能以 Fake 测试冒充持久化验证。

不默认运行 Web、Flutter、iOS 回归，不自动联网安装新依赖、下载 Docker 镜像或操作既有数据库。模板已声明依赖如本机缓存缺失，需要实际下载前说明并确认。

## 已确认范围

1. 账号认证 + 个人工作区读写作为本轮首个闭环。
2. 客户端接入留待下一增量，推荐先接 Web。

实施计划：../plans/2026-10-10-server-mvp.md。基座及业务位于 apps/server，实际接口以 api/openapi.yaml 为准。

## 实施与验证结果

账号与个人工作区服务端闭环已完成，11 个直接相关测试包、API/迁移入口编译、真实 API 进程冒烟通过。独立临时 MySQL 8.4 验证迁移、持久化、CAS 并发、身份隔离、刷新重放/并发撤销、退出及禁用。独立代码审查发现的问题已修复并复核通过。验证细节见实施计划末尾。

本輪未接入客户端、部署或发布；没有运行客户端回归或完整 Docker 镜像构建。Windows 未启用 CGO，-race 无法执行。
