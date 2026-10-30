# 回响 / EchoTodo 更名实施计划

**目标：** 中文产品名为「回响」，英文名为 EchoTodo；保留「记下事情，逐件完成」功能说明，「念念不忘，必有回响」作为品牌寄语。只在本机修改，不提交、不推送、不部署。

**实现方式：** 沿用 Vue / pnpm、SwiftUI、Flutter 和 Go 工程。改动仅限名称、文件引用和对应说明；不增加依赖、不改业务数据、不执行数据库迁移。

## 兼容边界

- 保留 IndexedDB `taskloom`、登录缓存、宠物偏好、番茄钟跨页通信名称。
- 保留 Apple Bundle ID、Apple 与桌面本地数据目录、原生存储 channel，避免现有应用身份与记录失联。
- 保留现用 TASKLOOM 环境变量、MySQL schema/账号、JWT issuer/audience、Redis/队列命名空间、Docker Compose 项目名及 metrics namespace。
- 保留 Git remote、NAS mirror 路径、Jenkins 作业等实际外部部署地址；文档明确它们是兼容标识，不伪造已完成线上迁移。
- 不修改现有历史备份或重新生成数据库 schema 导出。

## 步骤

- [x] 记录改名前稳定标识，运行现有 Apple 工程引用校验；检查 Web 实际标题作为改名前证据。
- [x] Web、桌面窗口、iOS 桌面名称使用「回响」，英文源码类型、包名、Swift target、Go module 和工程引用使用 EchoTodo / echotodo。
- [x] 更新 pnpm workspace 过滤命令、Dockerfile、本地开发说明和当前产品文档；旧发布路径明确保留。
- [x] 核对名称替换后的稳定标识未改变；只检查品牌显示、模块解析、Apple 引用和 Web 构建，不跑全量业务回归。
- [x] 将本地工程目录改为 EchoTodo；若现有依赖或开发环境仍依赖旧绝对路径，保留 Taskloom 目录入口作为兼容 junction，不删除用户数据。
- [x] 只读审查本次改名，报告完成范围、验证结果和仍保留的技术兼容标识。

## 验证记录

- Web：`vue-tsc --noEmit`、Vite production build 通过；宠物 store 的 3 项测试通过。
- Flutter：侧栏品牌 widget 单测试完成红绿验证，通过；使用已有缓存离线解析依赖，未联网安装。
- Go：配置、令牌和 Redis 包的最小测试及 API 编译通过，未连接或迁移数据库。
- Apple：`python apps/apple/scripts/check_project.py` 通过工程引用校验；当前 Windows 环境未验证 Xcode 编译与 iOS/macOS 实机运行。
- `git diff --check` 通过；只读审查已完成。保留的兼容标识见 `docs/branding.md`。
