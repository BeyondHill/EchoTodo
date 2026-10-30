# 回响 / EchoTodo 品牌与兼容标识

2026-10-30 用户确认：中文名「回响」，英文名 EchoTodo。功能说明「记下事情，逐件完成」，品牌寄语「念念不忘，必有回响」。待办是产品核心，慢慢獭继续作为可隐藏的陪伴。

## 当前命名

- Web 标题、导航、计时提醒，iOS 图标名称与页面标题，桌面窗口：回响。
- 本地工程目录、Swift 应用及模块：EchoTodo、EchoTodoCore。
- pnpm workspace / Web：echotodo-workspace、echotodo。
- Flutter package / Windows executable：echotodo_desktop、echotodo_desktop.exe。
- Go module：github.com/BeyondHill/EchoTodo/apps/server；这是本地 Go 模块命名，不表示 GitHub 仓库已改名。
- App Store 中文/英文完整名称待可用性和商标核查后确认；此文档不代表已注册商标或预留商店名称。

## 有意保留的稳定标识

此次是品牌和源码改名，不是数据迁移。保留下面的原值，以便新版本继续读取旧记录并兼容现有部署：

- Web IndexedDB `taskloom`、`taskloom-session-v1:` 登录缓存、`taskloom.pet.preferences.v1` 宠物偏好、`taskloom-pomodoro` 多标签页番茄钟通信。
- iOS `com.example.taskloom` Bundle ID、`Application Support/Taskloom/workspace.json` 和 `taskloom.feedback.*` 偏好。正式签名身份需在 Mac 确认；已有安装不能随意换 Bundle ID。
- 桌面 macOS `dev.taskloom.taskloomDesktop` Bundle ID、Windows/macOS `TaskloomDesktop` 数据目录和 `dev.taskloom/storage` 原生通道。
- 服务端 `TASKLOOM_*` 环境变量、数据库/账号/DSN、JWT issuer/audience、Redis 与队列前缀、metrics namespace。`.env.example`、`config.example.yaml`、Compose 继续使用这些兼容标识；不自动读取 `ECHOTODO_*`。
- Docker Compose 项目名、数据卷、外部开发服务 `go-taskloom-server`，NAS `/volume1/docker/taskloom-git/Taskloom.git`，Jenkins `Taskloom/TaskloomWeb` 与 `Taskloom/TaskloomServer`，Git remote 地址。此次没有在外部系统更名、推送或部署。
- 既有历史备份、SQL 结构导出与旧安装包文件名不重写。旧压缩包中的程序仍是 `taskloom_desktop.exe`；新源码编译出的程序才是 `echotodo_desktop.exe`。

后续若需要消除这些旧标识，必须先确定各环境、完成备份并分别设计迁移与回滚，不做全局字符串替换。

本地目录更名若保留 `Taskloom` 兼容 junction，它只指向 `EchoTodo` 的同一份文件，不是第二份工程，用于兼容已有开发路径和工具缓存。
