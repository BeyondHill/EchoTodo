# 登录后云端工作区实施记录

**目标：** 按用户确认的规则，未登录保存本机，登录后项目、任务、每日安排与工作区设置以当前账号的服务端 MySQL 为准，并支持多设备读取同一工作区。

**架构：** 复用已有账号客户端、工作区快照和服务端 `serverRevision` CAS，不新增依赖或服务端接口。`useWorkspace` 负责 local/cloud/migration 切换，云端保存不写入游客工作区；番茄钟与宠物偏好保持本地。

**约束：** 首次云端为空且本机有任务、项目或自定义设置时，先确认并备份准确的本地版本；失败保留原数据。账号变化立即禁止写入旧工作区并重新读取，旧请求不得写入新账号。断网与 409 不显示保存成功，不自动合并或覆盖；Flutter/iOS 和生产部署不在本次范围。

- [x] `domain/workspaceSync.ts` 与 `state/useWorkspace.ts`：登录状态驱动加载，串行保存/迁移，账号与读取版本检查；每 30 秒及返回前台读取更新。409 需手动刷新核对。
- [x] `storage/database.ts`：迁移前在同一事务中校验本机版本并创建备份，避免上传过期本地数据。
- [x] `components/AccountPanel.vue`、`App.vue`、`views/WorkspaceView.vue`：迁移入口、备份导出、准确保存状态；账号切换关闭旧表单，云端读取失败仍能进入账号页退出/重试。
- [x] `api/serverClient.ts`：恢复会话资料时保留刚轮换的 token，避免刷新页面复写旧 refresh token。
- [x] 所有云端读取/写入和退出均绑定展示中的会话 ID，阻止跨标签页通知延迟导致旧工作区使用新账号令牌发请求；选择保留本机并使用云端时初始化空云端版本，刷新不重复要求迁移。
- [x] `tests/runtime/workspace-store.test.ts`：复现并修复本地库故障、游客数据覆盖、迟到响应串号、同步版本回退、迁移时换账号、读取失败后继续写入等边界；补充本地写入、迁移版本和 409 检查。
- [x] 真正通过 Vite 代理的登录、迁移、新增任务、第二页面/独立来源登录读取和退出恢复本机记录联调。
- [x] 最终类型检查、相关测试、生产构建和交付说明。

验证命令：`pnpm typecheck`；在 `apps/web` 执行 `pnpm test:workspace` 与 `node --test --test-isolation=none tests/server-client.test.ts tests/server-workspace.test.ts tests/workspace-sync.test.ts`；`pnpm build`。不运行无关全项目回归，不自动提交或推送。
