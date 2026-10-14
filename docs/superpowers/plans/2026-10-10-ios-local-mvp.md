# Taskloom iOS 本地 MVP 实施计划

用户已确认先在 Windows 编码，后续在 Mac 编译和调试。技术方案整理后，用户确认继续编码，并确认保持 Web 轻手绘手帐风。

技术方案：[Taskloom iOS 技术栈与技术方案](../specs/2026-10-10-ios-technical-design.md)。下方勾选表示已写入代码或完成静态检查，不表示 Swift 编译和测试通过。

## 范围与约束

- SwiftUI，iOS 17+，Swift 5.9+，无第三方依赖。
- 在 `apps/apple/` 创建 Xcode 应用工程；不修改 Web 代码或浏览器数据。
- 今日、此前未完成、全部任务、待安排、未来、已完成；任务创建、编辑、安排、完成与撤回。
- 项目创建、编辑、暂歇、完成、归档与恢复；跨天总任务和一级子任务，进度派生。
- 原生中文表单，沿用白色、草绿、奶油黄方向，不移植 Web 布局。
- JSON 本地原子保存；写入成功才更新展示，错误保留表单；读取失败禁止覆盖旧文件。
- 本轮不加入云同步、通知、番茄钟、小岛或数据导入导出。
- Windows 无 Swift/Xcode，不安装工具；Swift 测试和 iOS 编译由 Mac 验证。这里只检查工程引用、配置和差异。
- 用户未要求提交，不创建 commit，不推送。
- 用户已移除小岛功能，后续迁移也排除小岛；优先继续任务流程与轻量交互反馈。

## 交互反馈增量（2026-10-10）

- [x] 任务行与快速添加按钮按压，完成勾选、标题淡化、阶段进度过渡。
- [x] 完成保存成功后轻震动与可选完成音效；撤回、保存失败不播放。
- [x] “今天”页交互设置：减少动画、震动、音效及试听；遵循系统减少动态效果和静音。
- [x] 原创短音效随资产目录打包；UIKit / AVFoundation，无第三方依赖，不更改任务 JSON 格式。
- [x] 工程配置检查通过：41 个对象引用、11 个 Swift 源文件；音效资产与 WAV 格式、0.24 秒时长、无削波及首尾静音检查通过。
- [ ] Mac 编译与真机体验：按钮点击互不干扰、三个设置重启保留、静音及音乐混合、失败/撤回无完成反馈。

## 实施顺序

- [x] 1. `Tests/TaskloomCoreTests/WorkspaceTests.swift`：16 项本轮核心测试，包括完成/撤回、一级关系、日期及时区历史跳日、视图、项目限制、真实文件保存恢复、保存失败保留快照、读取损坏文件禁止覆盖、陈旧快照禁止提交；Mac 命令 `cd apps/apple && swift test`，尚未执行成功。
- [x] 2. `Sources/TaskloomCore/Models.swift`、`WorkspaceRules.swift`、`WorkspacePersistence.swift`：模型与本地日期、不可变规则、校验、文件保存和提交后更新的仓库。
- [x] 3. 原生标签导航、清单、表单、项目阶段和错误提示；`NotebookTheme.swift`、`SproutBuddy.swift` 延续手帐风。父任务保存成功后才打开新增子任务表单。
- [x] 4. `Taskloom.xcodeproj`、`Package.swift`、`README.md`：无外部包的 Xcode 工程与独立核心测试包，补 Mac 打开、签名、核心测试与模拟器编译脚本。
- [x] 5. `python apps/apple/scripts/check_project.py` 校验工程解析、41 个对象引用、11 个源文件、scheme、Info.plist 和图标资源；Mac 检查仍未执行。
- [ ] 6. Mac 上执行本轮 Swift 核心测试、一次模拟器 Debug 编译和下述最小人工验收。

## 当前检查记录

- 工程配置静态检查通过：41 个对象引用、11 个源码文件、共享 scheme、单场景 Info.plist、1024px 无透明通道图标。
- Apple 文本文件、shell 的 LF 换行、文档链接检查通过。
- 只读代码审查发现历史时区跳日导致日期校验失败；已分离固定时区的日历日期校验与设备时区的“今天”计算，补测试并通过静态复核。
- 再次运行 `swift test --package-path apps/apple`，结果仍为 `swift` 命令不存在；16 项 XCTest 未执行，iOS 编译和界面未验证。

## Mac 验收步骤

先 `swift test`，再打开 `Taskloom.xcodeproj`，选择 Taskloom scheme 和 iPhone 模拟器运行。真机运行前在 Signing & Capabilities 选择自己的 Team 并修改 Bundle Identifier。

检查两个当天任务、一个跨天阶段及子任务：添加、编辑下一步、完成、撤回、结束 App 后恢复；暂歇和归档恢复；有未完成任务不能完成项目；损坏本地文件后只显示读取错误，不能用空数据覆盖。
