# EchoTodo 自动发布

2026-12-16：全项目与外部部署标识统一为回响 / EchoTodo（含 GitHub、NAS mirror、Jenkins 作业、镜像名、部署用户与线上域名 `echotodo.pdurl.cn` / `api-echotodo.pdurl.cn`）。详见[品牌与运行标识](../../docs/branding.md)。

push 到 GitHub master 后，Actions 将完整提交同步到 NAS mirror（`/volume1/docker/echotodo-git/EchoTodo.git`）；NAS hook 按组件路径触发 Jenkins。Web 和 Server 在 NAS 从精确 SHA 构建，生产仅接收 SSH stream 镜像并切换组件。

- Web：apps/web、contracts、根 package/lock/workspace 文件及 Web 构建配置。
- Server：apps/server、contracts 及 Server 构建配置。
- 文档、Apple/桌面端不触发 Web/Server 发布。
- 构建失败或存在更新的组件源码时，禁止发布旧产物；服务端迁移前备份，失败回滚应用，数据库只向前迁移。
- pnpm 使用 frozen lockfile；Go 使用已核验 vendor 缓存，依赖清单变化时按 go.mod/go.sum 下载并生成 vendor，禁止隐式改写锁文件。
- 镜像以完整 APP_SHA 标记，独立更新 SERVER_SHA/WEB_SHA。私钥、数据库与签名密钥均不入 Git。

Jenkins：`EchoTodo/EchoTodoWeb`、`EchoTodo/EchoTodoServer`。手动重发时选择 BRANCH=master、目标 APP_SHA 和 DEPLOY=true；留空 APP_SHA 使用 NAS master。自动触发的 HTTP 结果不明确时 hook 会阻断重复请求，需要核对 Jenkins 队列后人工处理。

GitHub Actions 的绿色结果表示 mirror 成功，生产发布结果以 Jenkins 和运行版本核验为准。
