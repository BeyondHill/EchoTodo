import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/backup_transfer.dart';
import '../domain/cloud_sync.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';
import 'window_chrome.dart';

class AccountDialog extends StatefulWidget {
  final WorkspaceController controller;
  const AccountDialog({super.key, required this.controller});

  @override
  State<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<AccountDialog> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  final _editNickname = TextEditingController();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  late final TextEditingController _serverUrl;
  final _importInput = TextEditingController();
  bool _registerMode = false;
  bool _showPasswordForm = false;
  bool _editingServer = false;
  bool _importing = false;
  String? _localMessage;
  String? _syncedUserId;
  ({
    String sourceLabel,
    ParsedBackupImport parsed,
    int expectedRevision,
    String? sessionId,
  })?
  _pendingImport;

  WorkspaceController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _serverUrl = TextEditingController(text: _c.apiBaseUrl);
    _editNickname.text = _c.user?.nickname ?? '';
    _syncedUserId = _c.user?.id;
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _nickname.dispose();
    _editNickname.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    _serverUrl.dispose();
    _importInput.dispose();
    super.dispose();
  }

  Future<void> _saveNickname() async {
    setState(() => _localMessage = null);
    await _c.updateNickname(_editNickname.text.trim());
  }

  Future<void> _submitChangePassword() async {
    final cur = _currentPassword.text;
    final next = _newPassword.text;
    if (cur.isEmpty || next.isEmpty) {
      setState(() => _localMessage = '请输入当前密码和新密码');
      return;
    }
    if (next.length < 8) {
      setState(() => _localMessage = '新密码至少 8 位');
      return;
    }
    if (next != _confirmPassword.text) {
      setState(() => _localMessage = '两次输入的新密码不一致');
      return;
    }
    setState(() => _localMessage = null);
    final ok = await _c.changePassword(
      currentPassword: cur,
      newPassword: next,
    );
    if (!mounted) return;
    if (ok) {
      _currentPassword.clear();
      _newPassword.clear();
      _confirmPassword.clear();
      setState(() => _showPasswordForm = false);
    }
  }

  Future<void> _submitAuth() async {
    final username = _username.text.trim();
    final password = _password.text;
    final nickname = _nickname.text.trim();
    if (username.isEmpty || password.isEmpty) {
      setState(() => _localMessage = '请输入用户名和密码');
      return;
    }
    if (_registerMode && nickname.isEmpty) {
      setState(() => _localMessage = '请输入昵称');
      return;
    }
    setState(() => _localMessage = null);
    final ok = _registerMode
        ? await _c.register(
            username: username,
            password: password,
            nickname: nickname,
          )
        : await _c.login(username: username, password: password);
    if (!mounted) return;
    if (ok) {
      _password.clear();
    }
  }

  Future<void> _saveServerUrl() async {
    setState(() => _localMessage = null);
    final ok = await _c.updateApiBaseUrl(_serverUrl.text);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _editingServer = false;
        _serverUrl.text = _c.apiBaseUrl;
        _pendingImport = null;
      });
    }
  }

  Future<void> _exportToFile() async {
    setState(() => _localMessage = null);
    await _c.exportCurrentBackupToFile();
  }

  Future<void> _copyExportJson() async {
    try {
      final text = formatWorkspaceExportJson(_c.state);
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      setState(() => _localMessage = null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已复制当前工作区 JSON 到剪贴板')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _localMessage = e is FormatException ? e.message : '复制失败');
    }
  }

  Future<void> _pasteImportFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      setState(() => _localMessage = '剪贴板中没有文本内容');
      return;
    }
    setState(() {
      _importInput.text = text;
      _localMessage = null;
      _pendingImport = null;
    });
  }

  Future<void> _validateImportInput() async {
    final raw = _importInput.text.trim();
    if (raw.isEmpty) {
      setState(() => _localMessage = '请输入备份 JSON 文件路径，或直接粘贴 JSON 内容');
      return;
    }
    setState(() {
      _localMessage = null;
      _pendingImport = null;
    });
    try {
      String content;
      String label;
      if (raw.startsWith('{') || raw.startsWith('[')) {
        content = raw;
        label = '粘贴的 JSON 内容';
      } else {
        final cleanedPath = raw.replaceAll('"', '');
        final file = File(cleanedPath);
        if (!await file.exists()) {
          throw const FormatException('找不到指定路径的备份文件，请检查路径是否正确');
        }
        content = await file.readAsString();
        label = file.uri.pathSegments.isEmpty
            ? cleanedPath
            : file.uri.pathSegments.last;
      }
      final parsed = parseBackupImportJson(content);
      if (!mounted) return;
      setState(() {
        _pendingImport = (
          sourceLabel: label,
          parsed: parsed,
          expectedRevision: _c.state.revision,
          sessionId: _c.sessionId,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _localMessage = e is FormatException ? e.message : '读取备份文件失败',
      );
    }
  }

  Future<void> _confirmImport() async {
    final pending = _pendingImport;
    if (pending == null) return;
    if (pending.sessionId != _c.sessionId) {
      setState(() {
        _pendingImport = null;
        _localMessage = '登录账号已变化，请重新校验备份文件';
      });
      return;
    }
    setState(() => _localMessage = null);
    final ok = await _c.importWorkspaceBackup(
      pending.parsed.workspace,
      expectedRevision: pending.expectedRevision,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _pendingImport = null;
        _importing = false;
        _importInput.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final colors = context.palette;
      final busy = _c.authBusy || _c.loading || _c.saving;
      final errorText = _localMessage ?? _c.authError ?? _c.error;
      return NoteDialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('账号与云同步', style: Journal.heading(22)),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: busy ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                Text(
                  '未登录保存在本机；登录后任务、项目、打卡、心愿、专注记录、每日感想与工作区设置均自动同步云端。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                if (errorText != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: Journal.corners,
                    ),
                    child: Text(
                      errorText,
                      style: TextStyle(color: colors.onErrorContainer),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_c.notice != null && errorText == null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: .55),
                      borderRadius: Journal.corners,
                    ),
                    child: Text(
                      _c.notice!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_c.isLoggedIn && _c.user != null) ...[
                  _signedInSection(context, busy),
                ] else ...[
                  _authForm(context, busy),
                ],
                const SizedBox(height: 16),
                const JournalRule(),
                const SizedBox(height: 12),
                _backupSection(context, busy),
                const SizedBox(height: 12),
                const JournalRule(),
                const SizedBox(height: 12),
                if (NativeWindowBridge.isWindows) ...[
                  ValueListenableBuilder<bool>(
                    valueListenable: NativeWindowBridge.minimizeToTray,
                    builder: (context, enabled, _) => SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        '关闭窗口时最小化到系统托盘',
                        style: TextStyle(fontSize: 13.5),
                      ),
                      subtitle: const Text(
                        '全局快捷键 Alt + Shift + E 随时唤起快速记录',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      value: enabled,
                      onChanged: (v) => NativeWindowBridge.setMinimizeToTray(v),
                    ),
                  ),
                  const JournalRule(),
                  const SizedBox(height: 12),
                ],
                _serverSection(context, busy),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _signedInSection(BuildContext context, bool busy) {
    final user = _c.user!;
    if (_syncedUserId != user.id) {
      _syncedUserId = user.id;
      _editNickname.text = user.nickname;
    }
    final migration = _c.pendingMigration;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.cloud_done_outlined, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.nickname.isEmpty ? user.username : user.nickname,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '@${user.username} · ${_statusLabel()}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _editNickname,
                enabled: !busy,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: '显示昵称',
                  hintText: '在打卡大厅与小队中显示',
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: busy ? null : _saveNickname,
              child: const Text('保存昵称'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() => _showPasswordForm = !_showPasswordForm),
              child: Text(_showPasswordForm ? '收起改密' : '改密码'),
            ),
          ],
        ),
        if (_showPasswordForm) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _currentPassword,
            enabled: !busy,
            obscureText: true,
            decoration: const InputDecoration(
              isDense: true,
              labelText: '当前密码',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _newPassword,
            enabled: !busy,
            obscureText: true,
            decoration: const InputDecoration(
              isDense: true,
              labelText: '新密码（至少 8 位）',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _confirmPassword,
            enabled: !busy,
            obscureText: true,
            decoration: const InputDecoration(
              isDense: true,
              labelText: '确认新密码',
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: busy ? null : _submitChangePassword,
              child: const Text('确认修改密码'),
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (_c.syncMode == WorkspaceSyncMode.migration && migration != null) ...[
          Container(
            key: const Key('cloud-migration-card'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.palette.surfaceContainerLow,
              borderRadius: Journal.corners,
              border: Border.all(color: context.palette.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('发现本机工作区记录', style: Journal.heading(16)),
                const SizedBox(height: 6),
                Text(
                  '云端工作区目前为空，本机已有 ${migration.local.projects.length} 个项目、${migration.local.tasks.length} 项任务。迁移前会自动备份本机数据，游客副本仍保留。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      key: const Key('migrate-local-to-cloud'),
                      onPressed: busy ? null : () => _c.migrateLocalToCloud(),
                      child: const Text('备份并迁移到云端'),
                    ),
                    OutlinedButton(
                      key: const Key('use-empty-cloud'),
                      onPressed: busy ? null : () => _c.useCloudWorkspace(),
                      child: const Text('保留本机，使用空白云端'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (_c.hasConflict)
              FilledButton.icon(
                key: const Key('refresh-cloud-conflict'),
                onPressed: busy ? null : () => _c.reload(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('刷新云端数据核对'),
              )
            else if (_c.isCloudMode)
              OutlinedButton.icon(
                key: const Key('manual-cloud-sync'),
                onPressed: busy ? null : () => _c.syncFromCloud(),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text('立即同步'),
              ),
            TextButton(
              key: const Key('cloud-logout'),
              onPressed: busy ? null : () => _c.logout(),
              child: const Text('退出登录'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _authForm(BuildContext context, bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('登录')),
          ButtonSegment(value: true, label: Text('注册')),
        ],
        selected: {_registerMode},
        onSelectionChanged: busy
            ? null
            : (v) => setState(() {
                _registerMode = v.first;
                _localMessage = null;
              }),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('cloud-username'),
        controller: _username,
        enabled: !busy,
        decoration: const InputDecoration(
          labelText: '用户名',
          hintText: '3–64 位字母、数字或下划线',
        ),
      ),
      if (_registerMode) ...[
        const SizedBox(height: 10),
        TextField(
          key: const Key('cloud-nickname'),
          controller: _nickname,
          enabled: !busy,
          decoration: const InputDecoration(labelText: '昵称'),
        ),
      ],
      const SizedBox(height: 10),
      TextField(
        key: const Key('cloud-password'),
        controller: _password,
        enabled: !busy,
        obscureText: true,
        onSubmitted: (_) => busy ? null : _submitAuth(),
        decoration: const InputDecoration(
          labelText: '密码',
          hintText: '至少 8 个字符',
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        key: const Key('cloud-auth-submit'),
        onPressed: busy ? null : _submitAuth,
        child: Text(
          busy
              ? '处理中…'
              : _registerMode
              ? '创建账号并登录'
              : '登录云端工作区',
        ),
      ),
    ],
  );

  Widget _backupSection(BuildContext context, bool busy) {
    final canImport =
        !busy && _c.ready && _c.syncMode != WorkspaceSyncMode.migration && !_c.hasConflict;
    final pending = _pendingImport;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('备份与导入', style: Journal.heading(16)),
        const SizedBox(height: 6),
        Text(
          '可导出当前工作区 JSON；导入前会先校验结构并自动备份旧数据。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('export-backup-file'),
              onPressed: busy || !_c.ready ? null : _exportToFile,
              icon: const Icon(Icons.download_outlined, size: 17),
              label: const Text('导出 JSON 备份'),
            ),
            TextButton(
              key: const Key('copy-backup-json'),
              onPressed: busy || !_c.ready ? null : _copyExportJson,
              child: const Text('复制 JSON'),
            ),
            TextButton(
              key: const Key('toggle-import-backup'),
              onPressed: canImport
                  ? () => setState(() {
                      _importing = !_importing;
                      _pendingImport = null;
                      _localMessage = null;
                    })
                  : null,
              child: Text(_importing ? '收起导入' : '导入 JSON 备份…'),
            ),
          ],
        ),
        if (_importing) ...[
          const SizedBox(height: 10),
          TextField(
            key: const Key('import-backup-input'),
            controller: _importInput,
            enabled: !busy,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: '备份文件路径或 JSON 内容',
              hintText: '粘贴 .json 文件绝对路径，或直接粘贴 JSON 备份全文',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: busy ? null : _pasteImportFromClipboard,
                child: const Text('从剪贴板粘贴'),
              ),
              const Spacer(),
              FilledButton(
                key: const Key('validate-import-backup'),
                onPressed: canImport ? _validateImportInput : null,
                child: const Text('校验备份'),
              ),
            ],
          ),
        ],
        if (pending != null) ...[
          const SizedBox(height: 10),
          Container(
            key: const Key('import-confirm-card'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.palette.surfaceContainerLow,
              borderRadius: Journal.corners,
              border: Border.all(color: context.palette.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('确认导入备份', style: Journal.heading(15)),
                const SizedBox(height: 6),
                Text(
                  '来源：${pending.sourceLabel}（${pending.parsed.sourceKind == BackupSourceKind.cloudSnapshot ? '云端快照' : '工作区备份'}）\n'
                  '待导入：${pending.parsed.projectCount} 个项目、${pending.parsed.taskCount} 项任务（已完成 ${pending.parsed.completedCount} 项）\n'
                  '当前有：${_c.state.projects.length} 个项目、${_c.state.tasks.length} 项任务。确认后会先自动备份旧数据再替换。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      key: const Key('confirm-import-backup'),
                      onPressed: canImport ? _confirmImport : null,
                      child: const Text('备份旧数据并确认导入'),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : _exportToFile,
                      child: const Text('先导出当前副本'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() => _pendingImport = null),
                      child: const Text('取消'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _serverSection(BuildContext context, bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              '服务端地址：${_c.apiBaseUrl}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton(
            key: const Key('toggle-server-url'),
            onPressed: busy
                ? null
                : () => setState(() {
                    _editingServer = !_editingServer;
                    _serverUrl.text = _c.apiBaseUrl;
                  }),
            child: Text(_editingServer ? '收起' : '修改'),
          ),
        ],
      ),
      if (_editingServer) ...[
        const SizedBox(height: 8),
        TextField(
          key: const Key('cloud-server-url'),
          controller: _serverUrl,
          enabled: !busy,
          decoration: const InputDecoration(
            labelText: 'API 基础地址',
            hintText: defaultApiBaseUrl,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: busy
                  ? null
                  : () => _serverUrl.text = defaultApiBaseUrl,
              child: const Text('恢复默认'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('save-server-url'),
              onPressed: busy ? null : _saveServerUrl,
              child: const Text('应用地址'),
            ),
          ],
        ),
      ],
    ],
  );

  String _statusLabel() {
    if (_c.hasConflict) return '云端有新版本，请刷新核对';
    if (_c.syncMode == WorkspaceSyncMode.migration) return '等待确认迁移';
    if (_c.syncing) return '同步中…';
    if (_c.saving) return '保存中…';
    return '云端已连接';
  }
}
