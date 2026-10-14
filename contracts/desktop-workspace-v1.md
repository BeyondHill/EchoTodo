# Web / Flutter 桌面工作区 v1

日期：2026-10-10。这里只约定数据语义，不修改 Web 存储，也不表示已有跨端同步或导入功能。

## 工作区

`schemaVersion` 为整数 1；`revision` 为当前存储中的非负本地提交序号，不用于跨设备比较；`tasks` 和 `projects` 为数组；`settings` 包含 `reduceMotion` 和 `dailyEntertainmentMinutes`（0–720）。

项目字段：`id`、`title`、`description`、`status`（active / paused / completed / archived）、`building`（house / lighthouse / garden）。

任务字段：`id`、`title`、`description`、`nextStep`、`kind`（task / stage）、`status`（todo / doing / done）、`important`、`urgent`、`category`（work / study / life / entertainment）、`projectId`、`parentId`、`scheduledOn`、`startOn`、`dueOn`、`reminderAt`、`completedAt`。

ID 为稳定字符串，新桌面记录生成 UUID v4。关联和日期字段缺省为 null；旧数据的 `urgent` 缺省为 false、`category` 缺省为 work、`dailyEntertainmentMinutes` 缺省为 90。已存在但类型或枚举无效的值不能静默修复。提醒字段保留，但桌面首个增量不实际触发提醒。

日期为有效本地 Gregorian Calendar `YYYY-MM-DD`；换时区不重写安排日期。完成和提醒为带时区的 ISO 8601 实际时刻。任务完成保留首次 completedAt，撤回清空。

## 必须一致的行为

- ID 在各自实体集合中唯一；项目和父任务引用必须存在。
- 父级为无父级的 stage，子级为 task，父子属于同一项目；仅一级。
- 有子任务的 stage：全 done 则 done；否则有非 todo 子任务则 doing；其余 todo。
- 有子任务的阶段不重复进入今天、未来、待安排、此前未完成和完成清单。
- 今天可包含安排在当天的完成事项，与现有 Web 一致；此前任务完成后进入已完成清单，不改变今日安排的统计分母；未完成任务不自动改期。
- 有未完成任务的项目不能结束；已完成项目要先恢复再新增未完成任务或撤回完成。
- 写入失败保留上一份已保存状态，不把候选状态标为已保存。

## 复用与迁移边界

月历按 scheduledOn 展示当天的可执行任务，包含已完成项；新建安排到所选日期。四象限仅修改 important/urgent，保留其他字段和任务关联。

桌面番茄钟以独立 `focus.json` 保存 schemaVersion、revision、focusMinutes、breakMinutes、session、records。计时模式 focus/break/countup，状态 running/paused/completed；时刻使用 UTC ISO 8601，时长为毫秒。暂停保留累计时间，恢复新计时片段；记录按 session.id 去重，不修改任务完成状态。该文件格式与 Web 番茄存储不同，不支持直接复制文件迁移；当前也没有备份导入入口。

Flutter 重新实现 Dart 规则，Vue TypeScript 代码原样保留。桌面文件和浏览器 IndexedDB 独立，不能复制数据库名称就当作共享数据。后续备份应另建包含格式版本、导出时间和工作区的外层封装，先完整校验再确认替换，提供旧数据备份；不得把本地工作区 revision 当作跨端同步版本。
