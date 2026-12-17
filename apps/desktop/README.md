# 回响 / EchoTodo 桌面客户端

2026-12-16：窗口显示「回响」，Flutter package、可执行文件、数据目录（`EchoTodoDesktop`）、macOS Bundle ID（`dev.echotodo.echotodoDesktop`）与原生存储通道（`dev.echotodo/storage`）已全部统一为 EchoTodo；见[品牌与运行标识](../../docs/branding.md)。

Windows 和 macOS 共用的 Flutter 客户端；Web 继续位于 `apps/web/`，保留现有 Vue 技术栈。本轮只使用 Flutter SDK 自带包，不引入第三方生产插件。

## 当前功能

- **JSON 备份导出与校验导入**：在「账号与云同步」的「备份与导入」区支持一键导出 JSON 备份文件（保存至数据目录 `backups/`）或复制 JSON，并支持通过文件路径或粘贴 JSON 导入；导入前先校验结构与关联、二次确认，并自动备份旧数据（本地 `workspace.import-backup.json`、云端 `cloud-import-backup-<userId>.json` 且带 `expectedServerRevision` 防覆盖）后再替换。
- **账号与云同步**：点击侧栏底部状态栏打开「账号与云同步」，默认连接 `https://api-echotodo.pdurl.cn/api/v1`（可修改地址用于本地联调）。未登录保存在本机游客文件；登录后项目、任务与工作区设置走服务端按记录版本保存，支持 30 秒定时与返回前台同步、409 冲突阻断与手动刷新；首次登录且云端为空时自动创建 `workspace.migration-backup.json` 备份并由用户确认迁移或保留本机；退出登录恢复游客工作区。番茄钟记录与每日一句继续保存在本机。
- 左侧导航提供清单、工具和项目。右键任务打开操作菜单，宽屏点任务打开右侧详情，今日概况中的迷你月历可直接选日。
- 侧栏底部可选浅色、深色或跟随系统。偏好单独保存在应用数据目录的 `appearance.txt` 中，文件缺失或无效时跟随系统。
- 侧栏搜索或 Ctrl/Cmd+K 查找任务、说明、下一步和项目，包含已完成任务和归档项目。Enter 打开首条结果。
- 新建普通任务并选择安排日期后，可按天、周一至周五、每周或每隔 1～365 天一次生成 2～52 件独立任务。每次单独修改，完成和撤回不增加新任务。
- 应用内提醒支持选日期时间、当天 09:00 和前一天 20:00。未完成任务到期后可延迟 10 分钟或确认清除，重新打开应用会补显示到期提醒。单独改期后请核对提醒时间。
- 每日回顾按本地完成日汇总任务和专注，待办与次日计划跟随当前安排；下方新增**周 / 月回顾趋势**（近 7 天柱状趋势可点选切日，本月完成/推进天数/活动类型分布）与**回响纪念册**（已完成项目与跨天总任务成果纪念卡片，点击直达对应项目或任务）。可点击任务编辑或新增次日任务。每日一句按日期保存在本机（登录模式下按账号独立存储）。

今日清单依次显示正在进行、重点、待办、此前未完成与已完成。星标沿用四象限的重要标记，已完成项默认折叠，展开后可撤回。任务行可直接进入番茄钟并预选任务。右栏按所选日期显示完成比例和累计计时，项目进度只计入可执行事项。

今天、全部任务、未来安排、待安排、已完成；项目创建与状态管理；普通任务、总任务和一级子任务；日期、活动、重要紧急与下一步；本地保存和失败提示；应用内 Ctrl/Cmd+N 新建任务。

0.2.0 补齐：未来安排中的月历（周一开周、切月、选日查看与快速安排）；任务四象限（今天包含此前未完成，拖拽或菜单移动）；番茄钟（专注/休息/正计时、时长设置、关联任务、暂停恢复、跨页面计时、重启恢复与完成记录）。计时完成不自动勾选任务，也不自动开始下一轮。

月历已支持公历、农历（含闰月与悬停完整农历）及元旦、春节、元宵、劳动节、端午、中秋、国庆标注（同日重合合并展示，不代表官方放假或调休安排）；番茄钟支持每日娱乐预算统计（默认 90 分钟，可在「自己的节奏」调整并同步至云端设置）、跨午夜按本地日期拆分、80% 温和提示及 100% 主动确认继续或暂停，暂不提供退出后的系统通知。

2026-12-16 桌面端默认使用「海风来信」。今天页随明暗外观切换海岸日景和夜景，选中的日期以朱红手绘圈标出。Windows x64 预览包位于 `build/EchoTodo-Windows-x64-Coast-20261216.zip`。退出旧版并完整解压后运行 `echotodo_desktop.exe`，保留同目录的 DLL 和 data 文件夹。

历史版本 0.2.1 将桌面 UI 对齐 Web 的轻手绘手帐风：白色纸面、炭黑轮廓、奶油黄与草绿点缀；210px 侧栏、楷体标题、周日期条、小芽插画、任务纸线与便签弹窗；月历和四象限使用纸卡，番茄钟使用圆环计时与右侧统计。今日周条可选日，新任务安排到所选日。小窗口整体滚动，番茄钟保留此前最近 30 条记录入口。Web 代码与技术栈不变。

后续：备份迁移、托盘/菜单栏、全局快捷记录、番茄钟通知、小岛。当前无跨端自动同步，不承诺退出应用后提醒。

## 开发

安装 Flutter stable（最低 Flutter 3.35 / Dart 3.9）及对应平台构建工具。本轮使用 Flutter 3.47.7 / Dart 3.13.5。Windows 需要 Visual Studio C++ 桌面构建组件，macOS 需要 Xcode；Mac 客户端须在 Mac 上构建与验证。

在仓库根目录使用项目本地 SDK：

```powershell
.\.tools\flutter\bin\flutter.bat --version
cd apps/desktop
..\..\.tools\flutter\bin\flutter.bat pub get
..\..\.tools\flutter\bin\flutter.bat analyze
..\..\.tools\flutter\bin\flutter.bat test test/planning_test.dart test/focus_test.dart test/workspace_repository_test.dart test/workspace_page_test.dart
..\..\.tools\flutter\bin\flutter.bat run -d windows
```

已在 PATH 配置 Flutter 的 Mac：

```bash
cd apps/desktop
flutter pub get
flutter analyze
flutter test test/planning_test.dart test/focus_test.dart test/workspace_repository_test.dart test/workspace_page_test.dart
flutter run -d macos
```

## 数据

- Windows：`%APPDATA%/EchoTodoDesktop/workspace.json`。
- macOS：系统 FileManager 返回的 Application Support 下的 `EchoTodoDesktop/workspace.json`；正式沙盒构建位于应用容器内，由自有原生通道定位，无路径插件。非沙盒通常为 `~/Library/Application Support/EchoTodoDesktop/workspace.json`。
- 数据写入成功后更新界面。损坏文件读取失败时禁止覆盖；保存失败保留草稿。
- 写入替换前保留恢复副本，同数据目录使用文件锁禁止并发写入。
- 番茄钟使用同目录独立的 `focus.json`、`focus.previous.json`，共用工作区锁与文件队列，不改变 `workspace.json` 格式。时间戳以 UTC 保存，按本地日期显示记录；只在状态变化和结算时写入。保存失败在所有页面提示，保留已保存状态并允许重试；退出会等待任务与计时写入。
- 桌面、Web、iOS 本地记录彼此独立；请勿把恢复副本当作独立备份。

## 方案和验证状态

- [桌面设计](../../docs/superpowers/specs/2026-10-10-desktop-flutter-design.md)
- [实施计划](../../docs/superpowers/plans/2026-10-10-desktop-flutter-mvp.md)
- [三项功能补齐](../../docs/superpowers/plans/2026-10-10-desktop-feature-parity.md)
- [数据契约](../../contracts/desktop-workspace-v1.md)

2026-10-10（0.2.0）：静态分析无问题；日期/象限规则 2 项、专注规则及恢复 4 项、文件存储及退出 7 项、页面操作 8 项，共 21 项相关测试通过；Windows Release 构建成功。实际界面测试覆盖月历选日添加、四象限拖拽与失败保护、番茄钟跨页暂停结束和错误重试；独立审查发现的时区恢复与后台错误不可见问题已修正。macOS 尚未在 Mac 上验证，尤其要确认沙盒路径、原生通道、文件锁和退出恢复。应用签名、公证和正式安装包发布属于后续交付。

Windows 本机构建产物：`build/windows/x64/runner/Release/echotodo_desktop.exe`。运行和分发必须保留整个 Release 目录，不能只复制 exe；此产物不是安装器，其他电脑可能需要 Microsoft Visual C++ Runtime。

0.1.0 为之前的任务清单增量包；包含三项补齐功能的历史包为 `build/taskloom-windows-x64-0.2.0.zip`，解压后运行旧名 `taskloom_desktop.exe`，保留同目录的 dll 与 data 文件夹。尚未做其他电脑上的启动验证。这些旧安装包不会因源码改名自动更新。

2026-10-10（0.2.1）：12 项直接相关页面测试通过，覆盖 640×480 窗口、同日三项任务的月历、专注历史入口和原有保存失败保护；静态分析无问题；Windows Release 构建成功。独立复核通过。本次手帐风包为 `build/taskloom-windows-x64-0.2.1.zip`。macOS 尚未在 Mac 上构建或验证；标题字体使用系统楷体及衬线回退，两端显示可能有细微差异。
