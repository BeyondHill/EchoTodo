# 跨端契约（规划中）

这里存放未来 Web、iOS、macOS 共用的数据契约与业务规则，包括任务、项目、专注记录、活动类型、完成状态和同步冲突规则。

Web（IndexedDB `echotodo`）、Flutter 桌面端（`EchoTodoDesktop/workspace.json`）与 SwiftUI iOS（`EchoTodo/workspace.json`）均支持双模式保存：未登录使用本机游客工作区；登录后项目、任务、每日安排和工作区设置由服务端 MySQL 保存，并通过记录版本 CAS、30 秒定时及返回前台读取同步。游客与账号工作区独立，首次本机迁移须先备份并确认。番茄钟、每日一句与震动/音效偏好继续保存在本机。远端契约见 [服务端工作区 v1](server-workspace-v1.md)。
