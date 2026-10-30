# EchoTodo Windows / macOS Flutter 客户端设计

日期：2026-10-10（Asia/Shanghai）

状态：用户已确认 Web 保持现有技术栈，Windows 和 macOS 使用独立 Flutter 客户端。本文落实首个可用增量，不表示安装包或平台验证已经完成。

## 1. 技术边界

- Web 的 Vue、Vite、TypeScript、IndexedDB 及现有代码均保持原样。
- 在 `apps/desktop/` 新建 Flutter 工程，Windows 和 macOS 共用 Dart 界面与任务规则。
- iOS SwiftUI 草稿继续独立保留，本轮不迁移 iOS。
- `contracts/` 记录双方字段与业务语义；不让 Flutter 调用 Web 页面，不强行把 Dart 和 TypeScript 合成一套运行时。
- 首版本地使用 JSON 工作区快照，无账号、服务端、云同步或 AI。
- 只使用 Flutter SDK、flutter_localizations 和 flutter_test；新增插件或联网安装须先确认。
- 最低 Flutter 3.35 / Dart 3.9；本次使用 Flutter 3.47.7 / Dart 3.13.5 stable。

## 2. 首个增量

1. 今天、全部任务、未来安排、待安排、已完成视图。
2. 快速记录与任务编辑：标题、说明、下一步、重要/紧急、活动类型、状态、安排/开始/截止日期、项目。
3. 项目创建、编辑、暂歇、结束、归档和恢复。
4. 总任务与一级子任务，完成及撤回同步派生总任务状态。
5. 本地持久化与启动恢复；保存成功后才更新界面，失败保留草稿。
6. 应用内 Ctrl/Cmd+N 新建任务，桌面侧栏和清单界面。

补齐增量：月历选日安排、四象限拖拽与菜单分类、番茄专注/休息/正计时及独立本地记录。番茄钟按时间戳计算，跨页面继续计时，重启恢复；暂停不累计，普通专注提前结束不记完成轮次，正计时和娱乐任务记录实际时间，休息不记专注记录。不自动完成任务或开始下一轮。

后续独立增量：版本化备份导入导出、系统托盘/菜单栏、全局快捷键、单实例、系统提醒、小岛。月历暂不提供农历/节日，番茄钟暂不提供娱乐预算提醒；不承诺窗口退出后的提醒。

## 3. 结构

```text
apps/desktop/
  pubspec.yaml
  lib/main.dart                  应用入口、中文本地化、主题
  lib/domain/models.dart         不可变字段模型、序列化、ID和日期
  lib/domain/workspace_rules.dart 校验、任务变化、项目变化、清单选择
  lib/storage/workspace_repository.dart 文件提交与损坏保护
  lib/state/workspace_controller.dart 保存后的唯一状态发布入口
  lib/ui/workspace_page.dart      桌面导航、快速记录、任务清单
  lib/ui/task_editor.dart         任务草稿与日期选择
  lib/ui/project_editor.dart      项目草稿与状态编辑
  test/                          本轮规则、真实文件存储和界面闭环测试
  windows/、macos/                Flutter SDK 生成的平台 runner
```

## 4. 数据与规则

沿用 Web 工作区 `schemaVersion: 1` 字段；源码工程使用 `echotodo`，既有数据库和存储身份保留 Taskloom 兼容，见 ../../branding.md。工作区包含 revision、projects、tasks、settings；日期为设备本地日历的 `YYYY-MM-DD`，完成时间为 UTC ISO 8601。

- 项目状态：active、paused、completed、archived；建筑字段保留 house、lighthouse、garden。
- 任务类型：task、stage；状态：todo、doing、done；活动：work、study、life、entertainment。
- 父任务必须是没有父级的 stage，子任务必须是 task，并属于同一项目。
- 总任务有子任务时状态从子任务派生，不允许直接完成；没有子任务时可直接完成。
- 完成同一任务两次保持原 completedAt；撤回清除 completedAt 并修正总任务状态。
- 项目有未完成事项时不能结束；已完成项目须先恢复才能新增未完成事项或撤回。
- 今天包含安排在当天的完成事项，与 Web 一致；此前未完成单独列出，完成后进入已完成视图。总任务有子任务时不重复进入每日可执行清单。
- 快速记录在今天视图安排到今天，在未来安排的月历模式安排到所选日，其余视图进入待安排；项目页关联当前项目。
- 所有保存和读取都校验唯一 ID、日期、字段枚举、关系与状态；遇到未知版本或损坏文件禁止覆盖。

## 5. 本地文件与写入

Windows 使用 `%APPDATA%/TaskloomDesktop/workspace.json`。macOS 由自有 MethodChannel 调用系统 FileManager 的 Application Support 目录，在沙盒内保存 `TaskloomDesktop/workspace.json`，不直接依赖 HOME 环境变量，不引入路径插件。非沙盒通常位于 `~/Library/Application Support/TaskloomDesktop/`，沙盒运行位于应用容器内；实际路径须在 Mac 上确认。两端文件、Web IndexedDB 和 iOS 文件互相独立，没有自动迁移和同步。

仅支持一个工作区；持久化仓库持有应用级文件锁，同一数据目录的第二个进程不能写入。写入过程：校验候选快照和旧 revision，写入同目录临时文件并 flush，再替换文件。针对 Windows 的替换兼容性，在旧文件更名为恢复副本后提交新文件；启动时若主文件缺失则恢复旧副本，主文件损坏时不自动重置。成功提交后发布内存状态；失败时保留已保存快照及表单输入。文件锁关闭前不会发布未确认保存的状态。

首版只提供本地恢复副本，不将其称为用户备份。外部备份和导入需另行校验、确认并提供旧数据导出。

关闭窗口或退出时等待在途保存；若写入失败，取消本次退出并保留错误提示与草稿，不提前关闭仓库。

番茄钟存于同目录独立 `focus.json`，共用应用锁与写入队列、恢复副本和损坏拒绝覆盖机制，不改变工作区格式。计时时刻统一 UTC，记录按设备本地日显示。状态变化成功保存后才发布；后台结算失败在任务页也显示提示，支持重试保存；退出等待两个控制器的写入。

## 6. 界面

沿用EchoTodo白色留白、炭黑文字、草绿和奶油黄点缀。固定侧栏与主清单，列表行有完成、编辑、添加子任务入口；总任务显示子任务进度。表单限制窗口内宽高并支持滚动，中文日期选择器；保留有意义的键盘操作与控件标签。

桌面视觉以 Web `apps/web/src/sketch.css` 的轻手绘手帐风为准：白底、炭黑轮廓、奶油黄选中、草绿状态、楷体标题、虚线分隔与不对称圆角。复用原创小芽与木牌插画；210px 侧栏、今日周日期条及宽屏右栏、月历/四象限纸卡、番茄圆环及右侧统计、胶带便签表单。窄窗侧栏收缩，低高度整页滚动；字体使用系统字体回退，不增加依赖。今日周条可选日，新增任务按所选日安排。番茄保留今日与此前最近 30 条记录。Web 保持现有实现。

无自动演示数据、惩罚式反馈或复杂经营。暂歇和归档保留事项。日期随计时和恢复前台刷新，不自动改期。

## 7. 验证与交付

只运行桌面端本轮测试与 `flutter analyze`，不运行 Web 全量回归。针对真实任务关系、重复完成、撤回、项目结束限制、日期边界、保存失败、损坏读取和文件恢复编写最小测试；界面验证快速记录和重启恢复。

Flutter SDK 未安装时可保存源码与测试，但不得称为已编译或可运行客户端。平台 runner 必须由已确认版本的 SDK 生成。Windows 在本机执行 `flutter build windows`；macOS runner、Apple Silicon/Intel 架构和构建在 Mac 上验证。正式分发的签名、公证、自动更新不属于首个增量。

2026-10-10 验证记录：SDK 已获用户授权安装，官方 SHA256 校验通过；Windows/macOS runner 已生成；`flutter analyze --no-pub` 无问题；规则 7 项、文件存储及退出 6 项、界面 3 项测试全部通过；Windows Release 构建成功。独立代码审查指出的保存失败仍退出风险已修复，并通过复现测试。macOS 尚未编译或运行，不能称为已验证客户端。

0.2.0 补齐验证：日期/象限 2 项、专注及恢复 4 项、文件存储及退出 7 项、页面 8 项，共 21 项相关测试通过；静态分析无问题；Windows Release 构建成功并生成完整分发 zip。计时 UTC 持久化与后台失败提示均经复现测试和独立复核。macOS 仍未验证。

0.2.1 UI 对齐验证：12 项相关页面测试通过，包含周条选日新建、640×480 全入口、多任务月历、历史专注记录与保存失败保护；静态分析无问题，Windows Release 构建成功，独立复核通过。未修改持久化与退出逻辑，未运行 Web 回归。macOS 仍须在 Mac 上构建与检查系统字体和窗口效果。
