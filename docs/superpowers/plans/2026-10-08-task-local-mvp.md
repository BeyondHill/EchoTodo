# EchoTodo首轮任务与本地保存 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task in the current session. Steps use checkbox (`- [ ]`) syntax for tracking. 不自动创建其他对话或派发子代理。

**Goal:** 交付可实际录入、安排、完成任务并刷新恢复的浏览器版本，为后续小岛联动提供可靠任务数据。

**Architecture:** Vue 单页应用用响应式状态展示任务，纯函数负责状态转换与进度计算。IndexedDB 以带 revision 的单份快照事务保存所有数据，事务成功后更新界面；建筑以后从任务数据派生，不维护独立奖励账本。

**Tech Stack:** Vue 3、Vite、TypeScript、Vue Router、Pinia、Tailwind CSS 4、@tailwindcss/vite、@vitejs/plugin-vue、vue-tsc；原生 IndexedDB、CSS Variables 和 SVG，不加大型 UI 框架、游戏引擎或存储封装依赖。用户已批准基础依赖安装；版本锁定在 package-lock.json，不使用未锁定 CDN。

**Spec:** `docs/superpowers/specs/2026-10-08-echotodo-design.md`

## 2026-10-08 执行记录

- [x] Task 1：Vue/Vite 工程、任务模型、日期筛选和进度规则；采用用户后续批准的 Router、Pinia 和 Tailwind CSS 4。
- [x] Task 2：IndexedDB 单快照事务、revision 冲突保护、失败提示；浏览器验证冲突刷新保留草稿，重新保存成功，刷新后数据保留。
- [x] Task 3：日常清单视觉、项目/阶段/子任务表单、完成与撤回、设置及移动布局；已在 390px 宽度操作新增任务。
- [x] 本轮最小验证：4 个领域测试、TypeScript 检查、静态产物构建；实际浏览器走通三天阶段、独立任务、完成/撤回、刷新恢复与并发冲突。
- [x] 只读代码审查发现的两项问题已修正：刷新卸载表单草稿、失败残留上次保存提示；新增字段级草稿合并规则，拒绝同字段并发覆盖。
- [ ] Git 提交、远端配置与部署：用户尚未要求，保持未提交，不执行。

下文保留原任务拆分供回溯，执行状态以上述记录为准。未验证存储配额耗尽或真实手机软键盘；不宣称提醒、备份或建筑联动已实现。

## Global Constraints

- 本工程是独立的浏览器端个人待办与小岛养成工具。
- 任务管理是核心，小岛是任务进展的展示与反馈层。
- 支持一天多项任务、跨天总任务和一级子任务，不强制限定每天只做一个任务。
- 首版只做当前浏览器本地保存，不接账号、云同步、服务端或 AI。
- 不监控游戏、浏览记录或屏幕，不自动阻断其他软件。
- 不承诺网页关闭后仍能准时提醒。
- 不做惩罚式养成：延期不扣等级，离开不导致岛屿衰败。
- 持久化失败必须明确提示，不得把未保存的修改显示为已保存。
- 新增生产依赖、联网安装、破坏性操作或大范围重构前先确认。
- 默认分支为 master；不自动配置远端、推送或发布。

## 本轮范围与后续边界

本轮实现产品设计推进顺序的第 1 项。保留首页小岛视觉，但标注为预览，不宣称建筑已与任务联动。提醒、备份、项目成果纪念和今日收尾另行增量实现；没有备份前必须提示用户当前为早期本地试用，重要事项另留副本。

## 文件职责

- `package.json`、`package-lock.json`、`index.html`、`vite.config.ts`、`tsconfig.json`：启动与检查入口。
- `src/main.ts`、`src/App.vue`、`src/styles.css`：应用壳、视图切换和预览视觉落地。
- `src/domain/model.ts`：项目、任务、快照类型。
- `src/domain/tasks.ts`：新增、编辑、完成、撤回、父子关系和阶段进度。
- `src/domain/views.ts`：本地日期、今日/待处理/未来/待安排/已完成筛选。
- `src/storage/database.ts`：IndexedDB 读写和 revision 冲突。
- `src/state/useWorkspace.ts`：加载、串行保存、错误与刷新处理。
- `src/components/TaskForm.vue`、`TaskList.vue`、`ProjectPanel.vue`、`IslandPreview.vue`：对应单一用户操作区域。
- `tests/tasks.test.ts`、`tests/views.test.ts`：只测试本次领域增量，使用 Node 内置测试运行器。

## 统一接口

```ts
export type TaskStatus = 'todo' | 'doing' | 'done';
export type ProjectStatus = 'active' | 'paused' | 'completed' | 'archived';
export interface Project {
  id: string; title: string; description: string;
  status: ProjectStatus; building: 'house' | 'lighthouse' | 'garden';
}
export interface Task {
  id: string; title: string; description: string; nextStep: string;
  kind: 'task' | 'stage'; status: TaskStatus; important: boolean;
  projectId: string | null; parentId: string | null;
  scheduledOn: string | null; startOn: string | null; dueOn: string | null;
  reminderAt: string | null; completedAt: string | null;
}
export interface Workspace {
  schemaVersion: 1; revision: number;
  projects: Project[]; tasks: Task[];
  settings: { reduceMotion: boolean };
}
```

日期为合法本地 `YYYY-MM-DD`，完成时间为 ISO 时间；禁止用 `toISOString().slice(0, 10)` 计算本地今天。`kind: 'stage'` 是总任务，仅允许其直接子任务，不允许子任务成为父节点。阶段完成状态由子任务派生；无子任务才可直接完成。

### Task 1: 任务规则与可运行入口

**Files:** 创建工程配置、入口、`src/domain/model.ts`、`src/domain/tasks.ts`、`src/domain/views.ts`、两个领域测试文件。

**Interfaces:**
- Produces: `createTask(input: Partial<Task> & Pick<Task, 'title'>): Task`。
- Produces: `setTaskCompletion(state: Workspace, id: string, done: boolean, now: string): Workspace`。
- Produces: `stageProgress(tasks: Task[], stageId: string): { completed: number; total: number; ratio: number }`。
- Produces: `selectTasks(tasks: Task[], view: 'today' | 'overdue' | 'future' | 'inbox' | 'done', today: string): Task[]`。

- [ ] 确认依赖安装后，检查 Node 版本与 Vue/Vite 的兼容要求；生成锁文件，提供 `dev`、`typecheck`、`build`、`test:domain` 脚本。领域测试以兼容所选 Node 的 TypeScript 编译后运行方式执行，不额外安装测试框架。
- [ ] 先写两个固定测试，导入尚未创建的规则模块，运行确认失败：

```ts
import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, stageProgress } from '../src/domain/tasks.js';
import { selectTasks } from '../src/domain/views.js';
test('下一步不改变完成进度', () => {
  const stage = { ...createTask({title: '作品集'}), kind: 'stage' as const };
  const child = createTask({title: '首页', parentId: stage.id, nextStep: '做卡片'});
  assert.equal(stageProgress([stage, child], stage.id).ratio, 0);
});
test('此前未完成任务不自动挪到今天', () => {
  const task = createTask({title: '首页', scheduledOn: '2026-10-07'});
  assert.equal(selectTasks([task], 'today', '2026-10-08').length, 0);
  assert.equal(selectTasks([task], 'overdue', '2026-10-08').length, 1);
  assert.equal(task.scheduledOn, '2026-10-07');
});
```

- [ ] 按统一类型实现纯函数。用 `crypto.randomUUID()` 生成 ID；标题 trim 后非空；检查真实日历日期及开始/截止先后；检查项目引用、父节点种类、同项目和一级深度。拒绝直接完成有未完成子任务的阶段；子任务变化同步派生父状态；撤回清除完成时间。输入错误抛用户可读 Error，不修改原对象。
- [ ] 补同文件最小断言：多个今日任务都保留、跨天父任务不复制、勾选两次不重复累计、撤回恢复进度、无日期进入待安排。运行 `npm run test:domain` 与 `npm run typecheck`，只检查本增量。
- [ ] 用户要求提交时才提交：`feat: 初始化任务领域与前端入口`。

### Task 2: 本地可靠保存

**Files:** 创建 `src/storage/database.ts`、`src/state/useWorkspace.ts`。

**Interfaces:**
- Consumes: `Workspace` 和 Task 1 的不可变规则。
- Produces: `loadWorkspace(): Promise<Workspace>`。
- Produces: `saveWorkspace(next: Workspace, expectedRevision: number): Promise<Workspace>`。
- Produces: `useWorkspace()` 返回 `state`、`loading`、`saving`、`error`、`reload()` 与 `mutate(change: (current: Workspace) => Workspace): Promise<void>`。

- [ ] 使用数据库 `echotodo` version 1、对象仓库 `workspace`、固定 key `current`；首次建立空数据，不把演示任务当作用户数据。
- [ ] 保存用单个 readwrite 事务：读取当前 revision，对比 expectedRevision；冲突则 abort 并提示“其他页面已更新，请刷新后重试”。一致时写 revision + 1；仅在 transaction.oncomplete 后 resolve；onerror/onabort 都 reject。升级阻塞时提示关闭旧标签页，不删除数据库。
- [ ] mutate 串行执行，保存成功才替换已展示快照；失败保留旧数据与表单草稿，允许明确重试；加载失败显示错误和重试入口，不用空快照覆盖数据库。标签页重新获得焦点时检查 revision，旧数据禁止覆盖。
- [ ] 浏览器验证仅覆盖：新建任务后刷新恢复；两个标签先后写同一旧 revision，后者出现冲突；模拟写入失败不显示已保存。无需外网、数据库服务或全量回归。
- [ ] 用户要求提交时才提交：`feat: 增加本地任务保存与冲突保护`。

### Task 3: 日常清单视觉与实际任务交互

**Files:** 修改 `src/App.vue`、`src/styles.css`，创建四个组件并更新 `README.md`。

**Interfaces:**
- Consumes: `useWorkspace()`、`selectTasks()`、`stageProgress()`。
- Produces: 今日/待处理/未来/待安排/已完成/项目视图与任务表单；所有写入通过 mutate，不在组件中直接写数据库。

- [ ] 落地已确认的日常清单优先布局：左侧导航、日期、任务列表与小岛预览；320px 下自然堆叠，不固定页面高度；表单均有 label，错误可被读屏，减少动画设置生效。
- [ ] 快速创建仅填标题；详情可编辑项目、安排日期、开始/截止、重点、说明与下一步。项目可创建、编辑、暂歇和归档恢复；归档不删除任务。项目结束若有未完成事项则阻止并明确列出，不暗中视为全部完成。本轮不提供硬删除入口。
- [ ] 总任务详情可添加一级子任务，显示真实进度；今日展示当天子任务并关联阶段，不每日复制阶段。项目筛选和导航只切换视图，不修改任务日期。
- [ ] 完成/撤回通过统一规则；非空 nextStep 在任务详情显示。提醒字段保留数据接口，本轮不显示“提醒已生效”的控件。岛屿标注预览，不伪造真实联动。
- [ ] 用当天两个任务、一个跨三天阶段及三个子任务走一遍新增→安排→编辑下一步→完成→撤回→刷新；在窄屏检查同流程。运行 `npm run test:domain`、`npm run typecheck`，正式交付静态试用包时仅执行一次 `npm run build`。
- [ ] README 写入实际启动命令、当前交付范围及本地数据风险；用户要求提交时才提交：`feat: 实现日常任务管理首轮可用界面`。

## 计划自检

- 本轮覆盖设计第 4 节任务模型、第 7 节任务相关视图、第 8 节保存与冲突，以及验收 1/3/7；进度计算覆盖验收 2 的数据部分，不宣称建筑动画已实现。
- 验收 4/5/8、建筑真实联动与项目纪念在后续增量，不能作为本轮已完成结果。
- 不安装前置未确认依赖，不做自动推送、生产部署或额外子代理流程。
