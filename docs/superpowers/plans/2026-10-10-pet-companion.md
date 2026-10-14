# 慢慢獭 Web 陪伴实施计划

> **For agentic workers:** 使用 superpowers:executing-plans 在当前会话逐项执行；本轮不自动提交，不创建会遗漏现有未跟踪业务代码的工作树。

**Goal:** 用可隐藏的六状态宠物和轻动画替代 Web 小岛，保留任务、项目、计时与本地数据。

**Architecture:** 纯函数负责完成差异和状态优先级；独立 Pinia store 负责短暂反馈及本地 UI 偏好。工作区和计时的成功提交触发反馈，加载与失败不触发；展示组件复用派生透明素材。

**Tech Stack:** Vue 3、Pinia、TypeScript、CSS、TDesign；本地已有 Python/Pillow 生成素材，不新增运行时依赖。

**Spec:** `docs/superpowers/specs/2026-10-10-pet-companion-design.md`（用户已审核批准）。

## Global Constraints

- 本轮仅 Web；不修改已有 Apple/Flutter 客户端。
- 不迁移 IndexedDB `taskloom`，不删除项目或建筑兼容字段。
- 原图保留；不新增生产依赖、不联网安装。
- 不喂养、不扣成长、不监控闲置、不自动完成任务、不自动开启计时。
- 4 秒短暂反馈；减少动态效果时静态切图，专注期间不循环动画。
- 只验证本轮宠物测试、类型和一次构建；不提交、推送、发布。

### Task 1：素材与可验证状态规则

**Files:** 新增 `apps/web/scripts/prepare-pet.py`、`apps/web/tests/pet.test.ts`、`apps/web/src/domain/pet.ts`；派生图位于 `apps/web/src/assets/pet/`。

**Interfaces:** `completionFeedback(before:Workspace,after:Workspace):'happy'|'celebrate'|null`；`focusFeedback(before:FocusState,after:FocusState):'tired'|null`；`resolvePetState(session:FocusSession|null,feedback:PetFeedback|null,now:number):PetState`。

- [x] 测试先覆盖普通/重要完成、阶段派生、重复/撤回/新建已完成不触发、专注结算与取消、反馈优先级和到期。
- [x] 运行测试确认缺少实现失败，并完成领域实现。
- [x] 最小实现：比较原已存在任务状态；新完成阶段优先 celebration；计时只有同一活动轮新增成功记录才反馈；`now>=expiresAt` 忽略反馈。
- [x] Python/Pillow 使用边缘连通白色蒙版，只保存独立派生图，512px 方形相同脚底基线；生成浅/深底检查拼图。
- [x] 运行新增测试并检查素材拼图，原图内容不变。

### Task 2：反馈与偏好

**Files:** 新增 `apps/web/src/state/usePet.ts`；修改 `useWorkspace.ts`、`usePomodoro.ts`、`App.vue`。

**Interfaces:** `show(state)` 4 秒自动清理；`setHidden(value)` 先持久化成功再发布；`startRuntime()` 加载偏好并返回清理函数；偏好键 `taskloom.pet.preferences.v1`。

- [x] 通过 Pinia store 行为测试验证新事件替代旧超时、隐藏存储失败不更新、损坏偏好显示错误、退出清理反馈。
- [x] 完成反馈位于 `saveWorkspace` resolve 后，计时反馈位于 `saveFocusState` resolve 后；原加载、重载、失败分支不调用反馈。
- [x] `App` 挂载启动宠物 UI 偏好监听，卸载清理；运行针对性 store 测试。

### Task 3：页面与轻动画

**Files:** 新增 `PetAvatar.vue`、`PetCompanion.vue`、`PetView.vue`、`pet.css`；修改 `router.ts`、`main.ts`、`WorkspaceView.vue`、`FocusView.vue`、`ProjectPanel.vue`、`App.vue`。

- [x] 可视组件按状态导入对应图，固定容器与脚底基线；失败显示文案，不无限重试。
- [x] 今日清单和四象限均保留小型陪伴区；专注侧栏使用相同状态；窄屏放清单下方。
- [x] `/island` redirect `/pet`，不再引用地图模块；项目地块插画改为简短项目列表，移除建筑选择；旧 building 数据保留。
- [x] 宠物页当前状态和手动预览区分，预览不写业务数据；提供鼓励、隐藏设置及可见错误。
- [x] idle 5 秒 1% 呼吸，happy/celebrate 进入时弹一次；CSS 同时支持应用和系统减少动态效果。

### Task 4：交付核对

**Files:** 更新 `README.md`、`AGENTS.md`、宠物素材说明及设计状态。

- [x] `pnpm --filter taskloom exec node --test --test-isolation=none tests/pet.test.ts tests/pet-store.test.ts`。
- [x] `pnpm typecheck`，一次 `pnpm build`。
- [x] 刷新实际 Web 页面，确认入口和布局；隔离站点验证入口、宠物页、任务保存和陪伴区。
- [ ] 检查窄屏与素材边缘，报告未验证项；不清空用户真实任务，不提交或发布。
