# EchoTodo Flutter 桌面首版实施计划

> **For agentic workers:** Use superpowers:executing-plans to implement this plan task-by-task. 本轮在现有工作区只新增桌面文件，不提交、不修改或覆盖已有改动；用户确认的 MVP 优先及最小验证规则优先。

**Goal:** 使用同一套 Flutter 源码提供 Windows/macOS 任务管理与可靠本地保存闭环。

**Architecture:** 不可变 Dart 模型与纯规则处理候选工作区，文件仓库先完成提交，Controller 再发布状态。Flutter 页面只管理表单草稿，通过 Controller 保存；Web 和 Apple 草稿保持现状。

**Tech Stack:** Flutter stable、Dart、Material、SDK 中文本地化、dart:io JSON；无第三方生产插件。

**Spec:** `docs/superpowers/specs/2026-10-10-desktop-flutter-design.md`

## 全局约束

- `apps/web/` 不改；新增代码位于 `apps/desktop/`。
- 只支持一级子任务，本地日历日期采用 YYYY-MM-DD；持久化成功后更新界面。
- 无账号、同步、服务端、AI、托盘、后台提醒或小岛增量。
- SDK 联网安装等待用户确认；不安装未批准的生产依赖。
- 无 Flutter 时记录验证受阻，不能将源码交付宣称为已运行应用。
- 不自动提交、推送或发布，不运行无关 Web 测试。

### 任务 1：工程和任务规则

文件：`pubspec.yaml`、`lib/domain/models.dart`、`lib/domain/workspace_rules.dart`、`test/workspace_rules_test.dart`。

接口：`Workspace.empty()`；`WorkspaceRules.upsertTask(state, task, now)`、`complete(state,id,done,now)`、`upsertProject(state,project)`、`select(state,view,today)`，候选快照不增加 revision。

- [x] 先编写真实 stage/child 完成和撤回测试，预期完成计数 1、重复完成时间不变、撤回后父任务恢复 todo。
- [x] 运行 `flutter test test/workspace_rules_test.dart`；SDK 缺失则记录具体限制。
- [x] 实现字段解析及校验，复用 Web 的规则语义。
- [x] 验证无效日期、二级嵌套、失效项目、项目结束限制和日清单去重。

### 任务 2：文件持久化和保存状态

文件：`lib/storage/workspace_repository.dart`、`lib/state/workspace_controller.dart`、`test/workspace_repository_test.dart`。

接口：`WorkspaceRepository.load()`、`save(next,expectedRevision)`、`close()`；Controller 的 `reload()`、`mutate(change)`，失败保留已保存 state。

- [x] 用临时目录写测试：保存/重新读取、旧 revision 拒绝、损坏文件不覆盖、恢复副本恢复。
- [x] 用真实文件锁测试同目录第二个仓库禁止写入。
- [x] 实现先写临时文件、恢复副本、提交和恢复机制。
- [x] `flutter test test/workspace_repository_test.dart`。

### 任务 3：桌面操作闭环

文件：`lib/main.dart`、`lib/ui/workspace_page.dart`、`lib/ui/task_editor.dart`、`lib/ui/project_editor.dart`、`test/workspace_page_test.dart`。

- [x] 先写界面测试：今天快速录入后保存文件，失败保留输入，父子任务入口按真实关系展示。
- [x] 实现固定侧栏、五种清单、项目页、项目设置和归档恢复。
- [x] 编辑表单支持任务类型、状态、项目、活动、重要紧急和三个日期；保存失败保持草稿。
- [x] 支持应用内 Ctrl/Cmd+N、中文日期选择、此前未完成区域。
- [x] `flutter test test/workspace_page_test.dart`。

### 任务 4：平台生成与最小交付验证

文件：`README.md`、`analysis_options.yaml`、`.gitignore`、Windows/macOS SDK runner。

- [x] 用户同意后安装 Flutter SDK；若现有 SDK 已可用则直接复用。
- [x] 在新桌面目录执行 `flutter create --platforms=windows,macos --org=dev.echotodo --project-name=echotodo_desktop .`，保留自定义源码及 pubspec。
- [x] 执行 `flutter pub get`，SDK 内置依赖之外不增加插件。
- [x] 执行 `flutter analyze` 与上面三个测试文件，仅验证桌面增量。
- [x] Windows Release 构建成功，相关界面和文件保存测试通过。
- [ ] 在 Windows 实际窗口中试用；Mac 上验证 macOS runner、构建、存储恢复与中文界面。
- [x] README 准确写明已完成与未验证部分，以及数据路径、迁移限制、开发命令。

## 当前环境记录

2026-10-10：用户已同意联网安装 Flutter SDK；Flutter 3.47.7 / Dart 3.13.5 安装完成，官方 SHA256 校验通过。Windows/macOS runner 已生成，新增任务规则、存储和桌面页面已实现；静态分析无问题，16 项桌面相关测试通过，Windows Release 构建成功。独立审查发现的在途保存失败仍退出风险已修复。没有修改 Web 或 Apple 源码，没有提交、推送或发布。Mac 构建、运行、沙盒存储和签名分发仍待对应环境验证。

