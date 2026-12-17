import 'package:flutter/material.dart';
import '../domain/cloud_sync.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';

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
  late final TextEditingController _serverUrl;
  bool _registerMode = false;
  bool _editingServer = false;
  String? _localMessage;

  WorkspaceController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _serverUrl = TextEditingController(text: _c.apiBaseUrl);
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _nickname.dispose();
    _serverUrl.dispose();
    super.dispose();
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
                  '未登录保存在本机；登录后任务、项目与工作区设置自动同步云端，番茄钟与每日一句仍保存在本机。',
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
