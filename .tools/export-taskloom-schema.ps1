# 从开发数据库导出结构和中文字段字典，不包含业务数据或账号凭据。
$ErrorActionPreference = 'Stop'
$taskloomProjectRoot = Split-Path -Parent $PSScriptRoot
$taskloomDatabaseDirectory = Join-Path $taskloomProjectRoot 'apps/server/database'
$taskloomTables = @('users','session_families','sessions','projects','tasks','user_settings','task_events','workspaces','goose_db_version')
$taskloomStructureQuery = ($taskloomTables | ForEach-Object { 'SHOW CREATE TABLE taskloom_dev.' + $_ + ';' }) -join "`n"
$taskloomStructureRows = $taskloomStructureQuery | docker exec -i docker-develop-mysql-1 sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot --default-character-set=utf8mb4 --batch --raw --skip-column-names'
if ($LASTEXITCODE -ne 0) { throw '读取建表结构失败' }
$taskloomStructureText = $taskloomStructureRows -join "`n"
$taskloomStructureText = [regex]::Replace($taskloomStructureText, '(?m)^\w+\tCREATE TABLE', 'CREATE TABLE')
$taskloomStructureText = [regex]::Replace($taskloomStructureText, ' AUTO_INCREMENT=\d+', '')
$taskloomStructureText = [regex]::Replace($taskloomStructureText, '(?m)^(\) ENGINE=.*)$', '$1;' + "`n")
$taskloomStructureHeader = @'
-- Taskloom MySQL 完整表结构（仅结构，不含业务数据）
-- 2026-10-11：从 taskloom_dev 的 SHOW CREATE TABLE 导出，迁移版本 20261011000400。
-- 当前项目、任务、设置分表保存，workspaces 仅保留旧快照备份。
-- 表和字段全部带中文注释；已省略各表当前自增计数器。
-- 本文件供查看，初始化和升级请使用 database/migrations 与 Goose。

'@
[IO.File]::WriteAllText((Join-Path $taskloomDatabaseDirectory 'schema.sql'), $taskloomStructureHeader + $taskloomStructureText + "`n", [Text.UTF8Encoding]::new($false))
$taskloomMetadataQuery = @'
SELECT JSON_OBJECT('kind','table','table',table_name,'comment',table_comment) FROM information_schema.tables WHERE table_schema='taskloom_dev';
SELECT JSON_OBJECT('kind','column','table',table_name,'name',column_name,'type',column_type,'nullable',is_nullable,'default',column_default,'extra',extra,'comment',column_comment) FROM information_schema.columns WHERE table_schema='taskloom_dev' ORDER BY table_name,ordinal_position;
SELECT JSON_OBJECT('kind','index','table',table_name,'name',index_name,'unique',MIN(non_unique)=0,'columns',GROUP_CONCAT(column_name ORDER BY seq_in_index SEPARATOR ', ')) FROM information_schema.statistics WHERE table_schema='taskloom_dev' GROUP BY table_name,index_name;
SELECT JSON_OBJECT('kind','fk','table',table_name,'name',constraint_name,'columns',GROUP_CONCAT(column_name ORDER BY ordinal_position SEPARATOR ', '),'reference',CONCAT(MAX(referenced_table_name),' (',GROUP_CONCAT(referenced_column_name ORDER BY ordinal_position SEPARATOR ', '),')')) FROM information_schema.key_column_usage WHERE table_schema='taskloom_dev' AND referenced_table_name IS NOT NULL GROUP BY table_name,constraint_name;
SELECT JSON_OBJECT('kind','check','table',tc.table_name,'name',tc.constraint_name,'expression',cc.check_clause) FROM information_schema.table_constraints tc JOIN information_schema.check_constraints cc ON cc.constraint_schema=tc.constraint_schema AND cc.constraint_name=tc.constraint_name WHERE tc.table_schema='taskloom_dev' AND tc.constraint_type='CHECK';
'@
$taskloomMetadataRows = $taskloomMetadataQuery | docker exec -i docker-develop-mysql-1 sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot --default-character-set=utf8mb4 --batch --raw --skip-column-names'
if ($LASTEXITCODE -ne 0) { throw '读取字段字典失败' }
$taskloomMetadata = @($taskloomMetadataRows | ForEach-Object { $_ | ConvertFrom-Json })
$taskloomColumns = @($taskloomMetadata | Where-Object kind -eq 'column')
if (@($taskloomColumns | Where-Object { -not $_.comment }).Count -ne 0) { throw '存在未填写中文注释的字段' }
$taskloomDictionary = [Text.StringBuilder]::new()
[void]$taskloomDictionary.AppendLine('# Taskloom 服务端完整表结构与字段字典')
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine('更新时间：2026-10-11。本文从开发库 MySQL 8.0.46 的实际结构生成；当前迁移版本 `20261011000400`。')
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine(('共 **{0} 张表、{1} 个字段**，所有表和字段均有中文 `COMMENT`。[完整建表 SQL](schema.sql)。' -f $taskloomTables.Count,$taskloomColumns.Count))
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine('当前任务每条对应 `tasks` 一行，项目每条对应 `projects` 一行，账号设置保存在 `user_settings`，任务变化保存在 `task_events`。`workspaces` 仅为旧快照备份，业务写入已停止。番茄钟与宠物偏好仍在客户端本地。')
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine('| 表名 | 中文表注释 | 字段数 |')
[void]$taskloomDictionary.AppendLine('|---|---|---|')
foreach ($taskloomTable in $taskloomTables) {
    $taskloomTableMeta = $taskloomMetadata | Where-Object { $_.kind -eq 'table' -and $_.table -eq $taskloomTable }
    $taskloomTableColumns = @($taskloomColumns | Where-Object table -eq $taskloomTable)
    [void]$taskloomDictionary.AppendLine(('| `{0}` | {1} | {2} |' -f $taskloomTable,$taskloomTableMeta.comment,$taskloomTableColumns.Count))
}
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine('业务时间为 UTC，`DATETIME(3)` 精确到毫秒；日历安排使用 `DATE`，保留用户本地日期语义。记录 ID 使用 `utf8mb4_0900_bin`（NO PAD）区分大小写及末尾空格，用户关系包含 `user_id`；版本最大值为 JavaScript 安全整数 `9007199254740991`。')
foreach ($taskloomTable in $taskloomTables) {
    [void]$taskloomDictionary.AppendLine()
    [void]$taskloomDictionary.AppendLine(('## {0}' -f $taskloomTable))
    [void]$taskloomDictionary.AppendLine()
    [void]$taskloomDictionary.AppendLine('| 字段 | 类型 | 允许 NULL | 默认值 / 自动规则 | 中文注释 |')
    [void]$taskloomDictionary.AppendLine('|---|---|---|---|---|')
    foreach ($taskloomColumn in @($taskloomColumns | Where-Object table -eq $taskloomTable)) {
        $taskloomDefaultText = if ($null -eq $taskloomColumn.default) { if ($taskloomColumn.nullable -eq 'YES') { 'NULL' } else { '无显式默认值' } } elseif ($taskloomColumn.default -eq '') { "''" } else { [string]$taskloomColumn.default }
        if ($taskloomColumn.extra) { $taskloomDefaultText += '；' + $taskloomColumn.extra }
        $taskloomNullableText = if ($taskloomColumn.nullable -eq 'YES') { '是' } else { '否' }
        [void]$taskloomDictionary.AppendLine(('| `{0}` | {1} | {2} | {3} | {4} |' -f $taskloomColumn.name,$taskloomColumn.type,$taskloomNullableText,$taskloomDefaultText,$taskloomColumn.comment))
    }
    [void]$taskloomDictionary.AppendLine()
    foreach ($taskloomIndex in @($taskloomMetadata | Where-Object { $_.kind -eq 'index' -and $_.table -eq $taskloomTable })) {
        $taskloomIndexType = if ($taskloomIndex.name -eq 'PRIMARY') { '主键' } elseif ($taskloomIndex.unique) { '唯一索引' } else { '索引' }
        [void]$taskloomDictionary.AppendLine(('- {0}：`{1} ({2})`。' -f $taskloomIndexType,$taskloomIndex.name,$taskloomIndex.columns))
    }
    foreach ($taskloomForeignKey in @($taskloomMetadata | Where-Object { $_.kind -eq 'fk' -and $_.table -eq $taskloomTable })) {
        [void]$taskloomDictionary.AppendLine(('- 外键：`{0} ({1}) → {2}`。' -f $taskloomForeignKey.name,$taskloomForeignKey.columns,$taskloomForeignKey.reference))
    }
    foreach ($taskloomCheck in @($taskloomMetadata | Where-Object { $_.kind -eq 'check' -and $_.table -eq $taskloomTable })) {
        [void]$taskloomDictionary.AppendLine(('- 检查约束：`{0}`：`{1}`。' -f $taskloomCheck.name,$taskloomCheck.expression))
    }
}
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine('## 保存、历史与统计语义')
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine('- `projects/tasks/user_settings.version` 是记录版本，修改同一记录时校验；`user_settings.server_revision` 是同步游标，普通任务保存不会因为其他任务变化而拒绝。')
[void]$taskloomDictionary.AppendLine('- `deleted_at` 保留删除记录和版本；正常列表排除删除项，已删除记录版本仍随读取响应返回，恢复需明确匹配版本。')
[void]$taskloomDictionary.AppendLine('- 单日安排查 `scheduled_on`；无单日安排的跨天任务按 `start_on/due_on` 区间查，不把一天的展示复制为多条任务。截止日期本身不等同于每日安排。')
[void]$taskloomDictionary.AppendLine('- `task_events` 与任务变化同事务写入；迁入旧数据只记 `imported`，旧 `completed_at` 保留。实际历史从迁移时开始，不能还原此前未记录的完成、撤回或调整操作。')
[void]$taskloomDictionary.AppendLine('- 当前状态统计查 `tasks`；操作历史查 `task_events`。完成操作次数与最终有效完成任务数不同；统计普通任务时通常过滤 `kind=task`，避免总任务与子任务重复计数。')
[void]$taskloomDictionary.AppendLine('- `details` 是历史事件的必要前后信息；当前业务实体字段均已独立落列。分类发生变化后的历史归类应使用事件时信息。')
[void]$taskloomDictionary.AppendLine('- 任务创建到完成的间隔不代表实际耗时。专注耗时与重复任务执行记录不在本次范围。')
[void]$taskloomDictionary.AppendLine()
[void]$taskloomDictionary.AppendLine('接口及迁移说明见 [远端契约](../../../contracts/server-workspace-v1.md) 和 [分表设计](../../../docs/superpowers/specs/2026-10-11-relational-workspace-design.md)。旧数据原始创建时间没有保存，迁入记录的 `created_at` 为迁入时间，不可用作历史创建量统计。')
[IO.File]::WriteAllText((Join-Path $taskloomDatabaseDirectory 'README.md'), $taskloomDictionary.ToString(), [Text.UTF8Encoding]::new($false))
Write-Output ('已导出 {0} 张表、{1} 个字段；字段中文注释无遗漏。' -f $taskloomTables.Count,$taskloomColumns.Count)
