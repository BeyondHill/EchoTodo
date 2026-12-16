# 回响 / EchoTodo 品牌与运行标识

2026-10-30 用户确认产品更名为中文「回响」、英文 EchoTodo；2026-12-16 用户批准全项目运行标识与外部部署地址统一切换为 EchoTodo / echotodo，不再保留旧兼容标识。功能说明「记下事情，逐件完成」，品牌寄语「念念不忘，必有回响」。待办是产品核心，首页围绕每日安排与专注展开。

## 当前统一命名

- **展示名称**：Web 标题、导航、计时提醒，iOS 图标名称与页面标题，桌面窗口均为「回响」。
- **代码与包名**：
  - 本地工程目录、Swift 应用及模块：`EchoTodo`、`EchoTodoCore`
  - pnpm workspace / Web：`echotodo-workspace`、`echotodo`
  - Flutter package / Windows executable：`echotodo_desktop`、`echotodo_desktop.exe`
  - Go module：`github.com/BeyondHill/EchoTodo/apps/server`
- **客户端本地存储与标识**：
  - Web IndexedDB：`echotodo`；登录缓存 `echotodo-session-v1:`；番茄钟通信 `echotodo-pomodoro`；外观与场景 `echotodo-appearance` / `echotodo-scene`；每日一句 `echotodo-review-v1`；开发代理覆盖 `ECHOTODO_API_PROXY_TARGET`。
  - iOS Bundle ID：`com.example.echotodo`（正式签名身份在 Mac 确认）；数据路径 `Application Support/EchoTodo/workspace.json`；反馈偏好 `echotodo.feedback.*`。
  - 桌面 macOS Bundle ID：`dev.echotodo.echotodoDesktop`；Windows/macOS 数据目录 `EchoTodoDesktop`；原生通道 `dev.echotodo/storage`。
- **服务端与部署标识**：
  - 环境变量前缀：`ECHOTODO_*`（默认 `app.name=echotodo-server`、`auth.issuer=echotodo-server`、`auth.audience=echotodo-clients`、`redis.key_prefix=echotodo-server:local`、`observability.metrics.namespace=echotodo`）。
  - 线上域名：Web `https://echotodo.pdurl.cn`，API `https://api-echotodo.pdurl.cn/api/v1`。
  - GitHub 仓库：`BeyondHill/EchoTodo`；NAS 裸仓库 `/volume1/docker/echotodo-git/EchoTodo.git`；Jenkins 作业 `EchoTodo/EchoTodoWeb` 与 `EchoTodo/EchoTodoServer`；Docker 镜像 `registry.cn-hangzhou.aliyuncs.com/zdzq/echotodo-{web,api,migrate}`；生产部署账号 `echotodo-deploy`。

App Store 中文/英文完整名称待可用性和商标核查后确认；此文档不代表已注册商标或预留商店名称。
