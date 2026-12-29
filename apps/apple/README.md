# 回响 / EchoTodo Apple 客户端（iOS & macOS SwiftUI 双端工程）

2026-10-30：应用显示「回响」，工程与 scheme 为 EchoTodo，核心模块为 EchoTodoCore。Bundle ID、存储路径与反馈偏好见[品牌与运行标识](../../docs/branding.md)。

使用原生 Swift + SwiftUI 单 Target 双平台架构（Multiplatform），最低支持 **iOS 17** 与 **macOS 14（Sonoma）**，无第三方生产依赖：
- **macOS 端**：原生 `NavigationSplitView` 侧边栏布局、菜单栏快捷键（`⌘N` 新建今日任务、`⇧⌘N` 新建待安排任务、`⌘1`～`⌘5` 切换栏目、`⌘R` 立即同步云端、`⌘,` 打开账号与设置窗口），完整支持明暗外观与多尺寸程序坞图标。
- **iOS 端**：底部五栏 `TabView` 导航、手势与触觉反馈。

- [技术栈与技术方案](../../docs/superpowers/specs/2026-10-10-ios-technical-design.md)
- [首版实施计划](../../docs/superpowers/plans/2026-10-10-ios-local-mvp.md)

已提供 SwiftUI 界面、核心规则、本地保存、Xcode 工程、共享 scheme 和应用图标。界面采用「海风来信」的暖纸底和海蓝色，周条用朱红手绘圈标出选中日期。今天页的海岸插画随系统明暗外观切换，正文使用系统字体。

**当前 Windows 环境没有 Swift/Xcode，代码尚未通过 Swift 编译、XCTest 或模拟器验证。不要把工程配置静态检查视为 iOS 编译通过。**

## 本轮范围

- **账号与云同步**：“今天”页右上角进入「账号与设置」，支持注册、登录、退出与服务器地址配置（默认 `https://api-echotodo.pdurl.cn/api/v1`，会话令牌存系统 Keychain）。未登录保存在设备本地；登录后项目、任务与工作区设置按记录版本同步服务端（每 30 秒及返回前台拉取、409 冲突保护、首次迁移前自动备份 `workspace.migration-backup.json`）；退出登录恢复本机游客数据。震动与音效偏好保存在本机。
- **回响纪念与周/月回顾**：底部新增「回响」标签页，支持切换近 7 天完成柱状趋势（点选任意一天查看完成清单）与本月累计完成/推进天数/活动类型分布，并自动汇总已完成项目与跨天总任务为「回响纪念册」卡片，点击直达项目详情或任务编辑。
- 今天按正在进行、重点、待办、此前未完成和已完成分组。可滑动切周、点选日期，快速输入或使用右下角按钮添加到所选日。
- 任务页可搜索和切换清单，支持滑动完成、撤回和改期，点任务进入编辑面板。
- 标题、说明、下一步、活动类型、重要/紧急、安排/开始/截止日期和进行中状态。
- 完成与撤回；总任务和一级子任务，状态与进度派生。
- 项目创建、编辑、暂歇、完成、归档和恢复。
- 本地文件原子保存；成功后更新展示，失败保留草稿，读取错误禁止覆盖。
- 任务行与快速添加按钮按压反馈、完成勾选与进度过渡；遵循系统及应用减少动画设置。
- 完成保存成功后轻震动、可选完成音效；“今天”页右上角进入交互设置，音效默认关闭，可试听。

首版暂不包含番茄钟、通知、四象限、月历、备份导入导出、账号或云同步。用户已移除小岛功能，本轮及后续迁移计划不开发小岛。

## 在 Mac 打开运行（macOS 原生桌面 & iOS）

1. 使用支持 iOS 17 / macOS 14 / Swift 5.9 或更新版本的完整 Xcode（Xcode 15.3+ / Xcode 16+）。
2. 从仓库根目录执行：
   ```bash
   open apps/apple/EchoTodo.xcodeproj
   ```
3. **运行 macOS 桌面端**：
   - 在 Xcode 顶部栏选择 **EchoTodo** scheme，运行目标选择 **My Mac**，按 **⌘R** 直接编译运行（本地开发默认使用 Sign to Run Locally，无需付费开发者证书即可在本机运行与登录云端）。
   - 如需正式打包 `.app` 分发：在 **Signing & Capabilities** 选择你的 **Team** 并修改唯一 Bundle Identifier（如 `com.yourteam.echotodo`），随后点击菜单 **Product → Archive → Distribute App**（自用可选 Copy App，对外分发选 Developer ID 签名与公证或 App Store Connect）。
4. **运行 iOS 端**：
   - 将顶部运行目标切换为 **iPhone 模拟器**，按 **⌘R** 编译运行；真机运行前同样在 **Signing & Capabilities** 选择自己的 **Team** 与唯一 Bundle Identifier。

应用 target 同时支持 `macosx`、`iphoneos` 和 `iphonesimulator`，编译 `EchoTodo/` 和 `Sources/EchoTodoCore/` 的源码。Swift Package 单独编译核心规则用于测试；Xcode 应用 scheme 中没有测试 target，⌘U 不会执行下面的核心测试。

## 核心测试与命令行编译检查

在具备完整 Xcode 的 Mac 上，从仓库根目录运行核心规则测试：

```bash
swift test --package-path apps/apple
```

一键执行核心测试 + **macOS 原生 Debug 编译验证**（不签名、不改动本机用户数据）：

```bash
bash apps/apple/scripts/check-macos.sh
```

一键执行核心测试 + **iOS 模拟器 Debug 编译验证**：

```bash
bash apps/apple/scripts/check-ios.sh
```

若 `xcodebuild` 指向 Command Line Tools 而非完整 Xcode，在 Xcode 的 Settings → Locations 中选择已安装 Xcode 的 Command Line Tools 后再运行。

## Windows 可执行检查

```powershell
python apps/apple/scripts/check_project.py
```

检查 `.pbxproj` 格式与对象引用、源文件 target membership、scheme、Info.plist、图标文件及海岸、信封的日夜图片集。只用 Python 标准库，不验证 Swift 语法或 UI 行为。

## Mac 上的最小人工检查

1. 创建两件今天的任务和一件待安排任务，修改日期与下一步，完成后撤回。
2. 创建项目及跨天总任务，添加两个子任务；完成、撤回步骤后检查父任务状态与进度。
3. 在父任务详情修改标题或项目后点击“保存并添加子任务”，检查保存成功后子任务归属一致。
4. 项目仍有未完成事项时不能结束；暂歇和归档不丢任务，恢复后可继续。
5. 结束 App 并重新打开，检查任务与项目恢复；检查深色模式、字体放大及窄屏布局。
6. 读取/写入故障在开发测试环境检查，保留用户文件；失败不能显示已保存或清空原数据。
7. 在“今天”页交互设置中检查震动默认开启、音效默认关闭，开启音效并试听。真机完成任务时反馈一次，撤回或保存失败时不播放；开启静音开关后无音效，播放音乐时不被中断。
8. 分别开启系统/应用减少动态效果，按钮仍有明暗反馈但不缩放，完成不播放过渡动画。重新打开 App 检查三个设置保留；模拟器无法确认真机震动。

震动和声音偏好通过 `UserDefaults` 保存，减少动画沿用工作区设置；未修改任务 JSON 格式。完成音效为项目生成的原创 0.24 秒双音提示，使用系统 `AVFoundation` 播放，无下载素材或第三方依赖。

本地文件位于对应平台的应用支持目录（macOS 为 `~/Library/Application Support/EchoTodo/workspace.json`，iOS 为应用沙盒 `Application Support/EchoTodo/workspace.json`）。登录后与 Web、桌面端共享同一份云端工作区。
