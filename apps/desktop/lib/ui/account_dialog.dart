import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/backup_transfer.dart';
import '../domain/cloud_sync.dart';
import '../i18n/app_locale.dart';
import '../state/app_updater.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import 'window_chrome.dart';

class AccountDialog extends StatefulWidget {
  final WorkspaceController controller;
  final AppUpdateController? updater;
  const AccountDialog({super.key, required this.controller, this.updater});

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
  final _importInput = TextEditingController();
  bool _registerMode = false;
  bool _showPasswordForm = false;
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
      setState(
        () => _localMessage = dtr(
          '请输入当前密码和新密码',
          'Enter current and new password',
          '現在のパスワードと新しいパスワードを入力してください',
          '현재 비밀번호와 새 비밀번호를 입력하세요',
        ),
      );
      return;
    }
    if (next.length < 8) {
      setState(
        () => _localMessage = dtr(
          '新密码至少 8 位',
          'New password must be at least 8 characters',
          '新しいパスワードは8文字以上にしてください',
          '새 비밀번호는 8자 이상이어야 합니다',
        ),
      );
      return;
    }
    if (next != _confirmPassword.text) {
      setState(
        () => _localMessage = dtr(
          '两次输入的新密码不一致',
          'New passwords do not match',
          '新しいパスワードが一致しません',
          '새 비밀번호가 일치하지 않습니다',
        ),
      );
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
      setState(
        () => _localMessage = dtr(
          '请输入用户名和密码',
          'Enter username and password',
          'ユーザー名とパスワードを入力してください',
          '아이디와 비밀번호를 입력하세요',
        ),
      );
      return;
    }
    if (_registerMode && nickname.isEmpty) {
      setState(
        () => _localMessage = dtr(
          '请输入昵称',
          'Enter a nickname',
          'ニックネームを入力してください',
          '닉네임을 입력하세요',
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dtr(
              '已复制当前工作区 JSON 到剪贴板',
              'Copied workspace JSON to clipboard',
              'ワークスペースの JSON をコピーしました',
              '현재 워크스페이스 JSON을 클립보드에 복사했습니다',
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _localMessage = e is FormatException
            ? e.message
            : dtr('复制失败', 'Copy failed', 'コピーに失敗しました', '복사 실패'),
      );
    }
  }

  Future<void> _pasteImportFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      setState(
        () => _localMessage = dtr(
          '剪贴板中没有文本内容',
          'Clipboard has no text',
          'クリップボードにテキストがありません',
          '클립보드에 텍스트가 없습니다',
        ),
      );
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
      setState(
        () => _localMessage = dtr(
          '请输入备份 JSON 文件路径，或直接粘贴 JSON 内容',
          'Enter a backup JSON file path or paste JSON content',
          'バックアップ JSON のファイルパスを入力するか、JSON を貼り付けてください',
          '백업 JSON 파일 경로를 입력하거나 JSON 내용을 붙여넣으세요',
        ),
      );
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
        label = dtr('粘贴的 JSON 内容', 'Pasted JSON', '貼り付けた JSON', '붙여넣은 JSON 내용');
      } else {
        final cleanedPath = raw.replaceAll('"', '');
        final file = File(cleanedPath);
        if (!await file.exists()) {
          throw FormatException(
            dtr(
              '找不到指定路径的备份文件，请检查路径是否正确',
              'Backup file not found at the specified path',
              '指定されたパスにバックアップファイルが見つかりません',
              '지정한 경로에서 백업 파일을 찾을 수 없습니다',
            ),
          );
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
        () => _localMessage = e is FormatException
            ? e.message
            : dtr(
                '读取备份文件失败',
                'Failed to read backup file',
                'バックアップファイルの読み込みに失敗しました',
                '백업 파일을 읽지 못했습니다',
              ),
      );
    }
  }

  Future<void> _confirmImport() async {
    final pending = _pendingImport;
    if (pending == null) return;
    if (pending.sessionId != _c.sessionId) {
      setState(() {
        _pendingImport = null;
        _localMessage = dtr(
          '登录账号已变化，请重新校验备份文件',
          'Signed-in account changed; please re-validate the backup',
          'ログインアカウントが変更されました。再度検証してください',
          '로그인 계정이 변경되었습니다. 백업 파일을 다시 검증해 주세요',
        );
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
    animation: Listenable.merge([
      _c,
      appLangNotifier,
      if (widget.updater != null) widget.updater!,
    ]),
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
                      child: Text(
                        dtr(
                          '账号与云同步',
                          'Account & Cloud Sync',
                          'アカウントとクラウド同期',
                          '계정 및 클라우드 동기화',
                        ),
                        style: Journal.heading(22),
                      ),
                    ),
                    IconButton(
                      tooltip: dtr('关闭', 'Close', '閉じる', '닫기'),
                      onPressed: busy ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                Text(
                  dtr(
                    '未登录保存在本机；登录后任务、项目、打卡、心愿、专注记录、每日感想与工作区设置均自动同步云端。',
                    'Saved locally when signed out; tasks, projects, habits, wishes, focus logs, daily reflections, and settings sync automatically once signed in.',
                    '未ログイン時はこの端末に保存されます。ログインするとタスク・プロジェクト・習慣・ご褒美・集中記録・振り返り・設定が自動同期されます。',
                    '비로그인 시 기기에 저장되며, 로그인하면 할 일·프로젝트·습관·소원·집중 기록·일일 회고·설정이 클라우드에 자동 동기화됩니다.',
                  ),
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
                if (widget.updater != null) ...[
                  const SizedBox(height: 14),
                  const JournalRule(),
                  const SizedBox(height: 12),
                  _updateSection(context, busy, widget.updater!),
                ],
                if (NativeWindowBridge.isWindows) ...[
                  const SizedBox(height: 12),
                  const JournalRule(),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<bool>(
                    valueListenable: NativeWindowBridge.minimizeToTray,
                    builder: (context, enabled, _) => SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        dtr(
                          '关闭窗口时最小化到系统托盘',
                          'Minimize to system tray on close',
                          'ウィンドウを閉じるときにトレイへ最小化',
                          '창을 닫을 때 시스템 트레이로 최소화',
                        ),
                        style: const TextStyle(fontSize: 13.5),
                      ),
                      subtitle: Text(
                        dtr(
                          '全局快捷键 Alt + Shift + E 随时唤起快速记录',
                          'Global shortcut Alt + Shift + E opens Quick Capture anytime',
                          'Alt + Shift + E でいつでもクイック記録を起動',
                          '전역 단축키 Alt + Shift + E로 언제든 빠른 기록 열기',
                        ),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      value: enabled,
                      onChanged: (v) => NativeWindowBridge.setMinimizeToTray(v),
                    ),
                  ),
                ],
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
                decoration: InputDecoration(
                  isDense: true,
                  labelText: dtr(
                    '显示昵称',
                    'Display nickname',
                    '表示ニックネーム',
                    '표시 닉네임',
                  ),
                  hintText: dtr(
                    '在打卡大厅与小队中显示',
                    'Shown in Habit Hall and Squads',
                    'ハビットホールと小隊チームで表示',
                    '습관 홀과 소대에서 표시됩니다',
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: busy ? null : _saveNickname,
              child: Text(
                dtr('保存昵称', 'Save nickname', 'ニックネーム保存', '닉네임 저장'),
              ),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() => _showPasswordForm = !_showPasswordForm),
              child: Text(
                _showPasswordForm
                    ? dtr('收起改密', 'Hide password', '閉じる', '접기')
                    : dtr('改密码', 'Change password', 'パスワード変更', '비밀번호 변경'),
              ),
            ),
          ],
        ),
        JournalCollapsible(
          expanded: _showPasswordForm,
          reduceMotion: widget.controller.state.settings.reduceMotion,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              TextField(
                controller: _currentPassword,
                enabled: !busy,
                obscureText: true,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: dtr(
                    '当前密码',
                    'Current password',
                    '現在のパスワード',
                    '현재 비밀번호',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _newPassword,
                enabled: !busy,
                obscureText: true,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: dtr(
                    '新密码（至少 8 位）',
                    'New password (min 8 chars)',
                    '新しいパスワード（8文字以上）',
                    '새 비밀번호 (8자 이상)',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _confirmPassword,
                enabled: !busy,
                obscureText: true,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: dtr(
                    '确认新密码',
                    'Confirm new password',
                    '新しいパスワード（確認）',
                    '새 비밀번호 확인',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: busy ? null : _submitChangePassword,
                  child: Text(
                    dtr(
                      '确认修改密码',
                      'Update password',
                      'パスワードを更新',
                      '비밀번호 변경 확인',
                    ),
                  ),
                ),
              ),
            ],
          ),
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
                Text(
                  dtr(
                    '发现本机工作区记录',
                    'Local workspace data found',
                    'この端末のワークスペース記録が見つかりました',
                    '로컬 워크스페이스 기록 발견',
                  ),
                  style: Journal.heading(16),
                ),
                const SizedBox(height: 6),
                Text(
                  dtr(
                    '云端工作区目前为空，本机已有 ${migration.local.projects.length} 个项目、${migration.local.tasks.length} 项任务。迁移前会自动备份本机数据，游客副本仍保留。',
                    'Cloud workspace is empty, while this device has ${migration.local.projects.length} projects and ${migration.local.tasks.length} tasks. Local data will be backed up automatically before migration, and the guest copy remains intact.',
                    'クラウドはまだ空ですが、この端末に ${migration.local.projects.length} 件のプロジェクトと ${migration.local.tasks.length} 件のタスクがあります。移行前に自動バックアップされ、ゲスト用データも保持されます。',
                    '클라우드 워크스페이스가 비어 있으며, 이 기기에 프로젝트 ${migration.local.projects.length}개와 할 일 ${migration.local.tasks.length}개가 있습니다. 이전 전 로컬 데이터를 자동 백업하며 게스트 사본은 유지됩니다.',
                  ),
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
                      child: Text(
                        dtr(
                          '备份并迁移到云端',
                          'Back up & migrate to cloud',
                          'バックアップしてクラウドへ移行',
                          '백업 후 클라우드로 이전',
                        ),
                      ),
                    ),
                    OutlinedButton(
                      key: const Key('use-empty-cloud'),
                      onPressed: busy ? null : () => _c.useCloudWorkspace(),
                      child: Text(
                        dtr(
                          '保留本机，使用空白云端',
                          'Keep local, start empty cloud',
                          '端末に残し、空のクラウドを使う',
                          '로컬 유지하고 빈 클라우드 사용',
                        ),
                      ),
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
                label: Text(
                  dtr(
                    '刷新云端数据核对',
                    'Refresh cloud data',
                    'クラウドデータを再取得',
                    '클라우드 데이터 새로고침',
                  ),
                ),
              )
            else if (_c.isCloudMode)
              OutlinedButton.icon(
                key: const Key('manual-cloud-sync'),
                onPressed: busy ? null : () => _c.syncFromCloud(),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text(
                  dtr('立即同步', 'Sync now', '今すぐ同期', '지금 동기화'),
                ),
              ),
            TextButton(
              key: const Key('cloud-logout'),
              onPressed: busy ? null : () => _c.logout(),
              child: Text(
                dtr('退出登录', 'Sign out', 'ログアウト', '로그아웃'),
              ),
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
        segments: [
          ButtonSegment(
            value: false,
            label: Text(dtr('登录', 'Sign In', 'ログイン', '로그인')),
          ),
          ButtonSegment(
            value: true,
            label: Text(dtr('注册', 'Register', '新規登録', '회원가입')),
          ),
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
        decoration: InputDecoration(
          labelText: dtr('用户名', 'Username', 'ユーザー名', '아이디'),
          hintText: dtr(
            '3–64 位字母、数字或下划线',
            '3–64 letters, digits, or underscores',
            '3〜64文字の英数字・アンダースコア',
            '3–64자 영문, 숫자 또는 밑줄',
          ),
        ),
      ),
      if (_registerMode) ...[
        const SizedBox(height: 10),
        TextField(
          key: const Key('cloud-nickname'),
          controller: _nickname,
          enabled: !busy,
          decoration: InputDecoration(
            labelText: dtr('昵称', 'Nickname', 'ニックネーム', '닉네임'),
          ),
        ),
      ],
      const SizedBox(height: 10),
      TextField(
        key: const Key('cloud-password'),
        controller: _password,
        enabled: !busy,
        obscureText: true,
        onSubmitted: (_) => busy ? null : _submitAuth(),
        decoration: InputDecoration(
          labelText: dtr('密码', 'Password', 'パスワード', '비밀번호'),
          hintText: dtr(
            '至少 8 个字符',
            'At least 8 characters',
            '8文字以上',
            '8자 이상',
          ),
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        key: const Key('cloud-auth-submit'),
        onPressed: busy ? null : _submitAuth,
        child: Text(
          busy
              ? dtr('处理中…', 'Working…', '処理中…', '처리 중…')
              : _registerMode
              ? dtr(
                  '创建账号并登录',
                  'Create account & sign in',
                  'アカウント作成してログイン',
                  '계정 생성 및 로그인',
                )
              : dtr(
                  '登录云端工作区',
                  'Sign in to Cloud Workspace',
                  'クラウドワークスペースにログイン',
                  '클라우드 워크스페이스 로그인',
                ),
        ),
      ),
    ],
  );

  Widget _backupSection(BuildContext context, bool busy) {
    final canImport =
        !busy && _c.ready && _c.syncMode != WorkspaceSyncMode.migration && !_c.hasConflict;
    final pending = _pendingImport;
    final sourceKindLabel = pending == null
        ? ''
        : pending.parsed.sourceKind == BackupSourceKind.cloudSnapshot
        ? dtr('云端快照', 'Cloud snapshot', 'クラウドスナップショット', '클라우드 스냅샷')
        : dtr('工作区备份', 'Workspace backup', 'ワークスペースバックアップ', '워크스페이스 백업');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          dtr('备份与导入', 'Backup & Import', 'バックアップとインポート', '백업 및 가져오기'),
          style: Journal.heading(16),
        ),
        const SizedBox(height: 6),
        Text(
          dtr(
            '可导出当前工作区 JSON；导入前会先校验结构并自动备份旧数据。',
            'Export current workspace JSON; imports are validated and existing data is backed up automatically first.',
            '現在のワークスペースを JSON で書き出せます。インポート時は構造を検証し、既存データを自動バックアップします。',
            '현재 워크스페이스를 JSON으로 내보낼 수 있으며, 가져오기 전 구조를 검증하고 기존 데이터를 자동 백업합니다.',
          ),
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
              label: Text(
                dtr(
                  '导出 JSON 备份',
                  'Export JSON backup',
                  'JSON バックアップを書き出す',
                  'JSON 백업 내보내기',
                ),
              ),
            ),
            TextButton(
              key: const Key('copy-backup-json'),
              onPressed: busy || !_c.ready ? null : _copyExportJson,
              child: Text(
                dtr('复制 JSON', 'Copy JSON', 'JSON をコピー', 'JSON 복사'),
              ),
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
              child: Text(
                _importing
                    ? dtr('收起导入', 'Hide import', 'インポートを閉じる', '가져오기 접기')
                    : dtr(
                        '导入 JSON 备份…',
                        'Import JSON backup…',
                        'JSON バックアップを読み込む…',
                        'JSON 백업 가져오기…',
                      ),
              ),
            ),
          ],
        ),
        JournalCollapsible(
          expanded: _importing,
          reduceMotion: widget.controller.state.settings.reduceMotion,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              TextField(
                key: const Key('import-backup-input'),
                controller: _importInput,
                enabled: !busy,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: dtr(
                    '备份文件路径或 JSON 内容',
                    'Backup file path or JSON content',
                    'バックアップファイルのパスまたは JSON 内容',
                    '백업 파일 경로 또는 JSON 내용',
                  ),
                  hintText: dtr(
                    '粘贴 .json 文件绝对路径，或直接粘贴 JSON 备份全文',
                    'Paste absolute .json file path or full JSON backup text',
                    '.json ファイルの絶対パス、または JSON 全文を貼り付け',
                    '.json 파일 절대 경로 또는 JSON 백업 전문 붙여넣기',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    onPressed: busy ? null : _pasteImportFromClipboard,
                    child: Text(
                      dtr(
                        '从剪贴板粘贴',
                        'Paste from clipboard',
                        'クリップボードから貼り付け',
                        '클립보드에서 붙여넣기',
                      ),
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    key: const Key('validate-import-backup'),
                    onPressed: canImport ? _validateImportInput : null,
                    child: Text(
                      dtr('校验备份', 'Validate backup', 'バックアップを検証', '백업 검증'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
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
                Text(
                  dtr(
                    '确认导入备份',
                    'Confirm backup import',
                    'バックアップのインポート確認',
                    '백업 가져오기 확인',
                  ),
                  style: Journal.heading(15),
                ),
                const SizedBox(height: 6),
                Text(
                  dtr(
                    '来源：${pending.sourceLabel}（$sourceKindLabel）\n'
                    '待导入：${pending.parsed.projectCount} 个项目、${pending.parsed.taskCount} 项任务（已完成 ${pending.parsed.completedCount} 项）\n'
                    '当前有：${_c.state.projects.length} 个项目、${_c.state.tasks.length} 项任务。确认后会先自动备份旧数据再替换。',
                    'Source: ${pending.sourceLabel} ($sourceKindLabel)\n'
                    'To import: ${pending.parsed.projectCount} projects, ${pending.parsed.taskCount} tasks (${pending.parsed.completedCount} completed)\n'
                    'Current: ${_c.state.projects.length} projects, ${_c.state.tasks.length} tasks. Existing data will be backed up automatically before replacing.',
                    '読み込み元：${pending.sourceLabel}（$sourceKindLabel）\n'
                    'インポート対象：プロジェクト ${pending.parsed.projectCount} 件、タスク ${pending.parsed.taskCount} 件（完了 ${pending.parsed.completedCount} 件）\n'
                    '現在：プロジェクト ${_c.state.projects.length} 件、タスク ${_c.state.tasks.length} 件。実行前に既存データを自動バックアップしてから置き換えます。',
                    '출처: ${pending.sourceLabel} ($sourceKindLabel)\n'
                    '가져올 항목: 프로젝트 ${pending.parsed.projectCount}개, 할 일 ${pending.parsed.taskCount}개 (완료 ${pending.parsed.completedCount}개)\n'
                    '현재 항목: 프로젝트 ${_c.state.projects.length}개, 할 일 ${_c.state.tasks.length}개. 확인 시 기존 데이터를 자동 백업한 뒤 교체합니다.',
                  ),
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
                      child: Text(
                        dtr(
                          '备份旧数据并确认导入',
                          'Back up & confirm import',
                          '既存データをバックアップしてインポート',
                          '기존 데이터 백업 후 가져오기 확인',
                        ),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : _exportToFile,
                      child: Text(
                        dtr(
                          '先导出当前副本',
                          'Export current copy first',
                          '現在のコピーを先に書き出す',
                          '현재 사본 먼저 내보내기',
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() => _pendingImport = null),
                      child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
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

  Future<void> _applyUpdate(AppUpdateController updater) async {
    if (updater.status == UpdateStatus.downloading) return;
    if (updater.status != UpdateStatus.readyToInstall) {
      final file = await updater.downloadUpdate();
      if (file == null || !mounted) return;
    }
    final canExit = await _c.requestClose();
    if (!canExit) return;
    final launched = await updater.launchDownloadedUpdate();
    if (launched) {
      if (mounted) Navigator.of(context).pop();
      await NativeWindowBridge.exitApp();
    }
  }

  Widget _updateSection(
    BuildContext context,
    bool busy,
    AppUpdateController updater,
  ) {
    final colors = context.palette;
    final latest = updater.latest;
    final sizeSuffix = (latest != null && latest.setupSize.isNotEmpty)
        ? ' · ${latest.setupSize}'
        : '';
    return Column(
      key: const Key('account-update-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                dtr(
                  '版本与更新',
                  'Version & Updates',
                  'バージョンと更新',
                  '버전 및 업데이트',
                ),
                style: Journal.heading(16),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                'v${updater.currentVersion}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (updater.status == UpdateStatus.checking)
          Row(
            children: [
              const SizedBox(
                width: 15,
                height: 15,
                child: ExcludeSemantics(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                dtr(
                  '正在检查新版本…',
                  'Checking for updates…',
                  '新しいバージョンを確認中…',
                  '새 버전을 확인하는 중…',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          )
        else if (updater.status == UpdateStatus.downloading) ...[
          Text(
            dtr(
              '正在下载新版本 ${latest?.version ?? ''}… ${(updater.downloadProgress * 100).round()}%',
              'Downloading ${latest?.version ?? ''}… ${(updater.downloadProgress * 100).round()}%',
              '新しいバージョン ${latest?.version ?? ''} をダウンロード中… ${(updater.downloadProgress * 100).round()}%',
              '새 버전 ${latest?.version ?? ''} 다운로드 중… ${(updater.downloadProgress * 100).round()}%',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: updater.downloadProgress > 0
                  ? updater.downloadProgress
                  : null,
              minHeight: 6,
            ),
          ),
        ] else if (updater.hasUpdate && latest != null)
          Container(
            key: const Key('update-available-card'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: .48),
              borderRadius: Journal.corners,
              border: Border.all(
                color: colors.primary.withValues(alpha: .35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.system_update_alt_rounded,
                  size: 19,
                  color: colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dtr(
                          '发现新版本 ${latest.version}$sizeSuffix',
                          'New version ${latest.version} available$sizeSuffix',
                          '新しいバージョン ${latest.version} が利用可能$sizeSuffix',
                          '새 버전 ${latest.version} 업데이트 가능$sizeSuffix',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        updater.status == UpdateStatus.readyToInstall
                            ? dtr(
                                '安装包已就绪，点击即可覆盖升级并自动保留本地数据',
                                'Installer ready — click to upgrade while keeping all local data',
                                'ダウンロード完了。ローカルデータを保持したまま更新します',
                                '설치 파일 준비 완료 — 로컬 데이터를 유지한 채 업데이트합니다',
                              )
                            : dtr(
                                '自动下载安装包并覆盖升级，本地记录与设置完整保留',
                                'Downloads installer and upgrades seamlessly without losing local data',
                                '自動でダウンロードして上書き更新します（データは保持されます）',
                                '설치 파일을 받아 덮어쓰며 로컬 기록과 설정은 그대로 유지됩니다',
                              ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  key: const Key('apply-update-btn'),
                  onPressed: busy ? null : () => _applyUpdate(updater),
                  child: Text(
                    updater.status == UpdateStatus.readyToInstall
                        ? dtr('安装并重启', 'Install & Restart', '更新して再起動', '설치 및 재시작')
                        : dtr('立即更新', 'Update Now', '今すぐ更新', '지금 업데이트'),
                  ),
                ),
              ],
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: Text(
                  updater.status == UpdateStatus.upToDate
                      ? dtr(
                          '当前已是最新版本（v${updater.currentVersion}）',
                          'EchoTodo is up to date (v${updater.currentVersion})',
                          '最新バージョン（v${updater.currentVersion}）をお使いです',
                          '현재 최신 버전입니다 (v${updater.currentVersion})',
                        )
                      : updater.status == UpdateStatus.error
                      ? dtr(
                          '暂时无法连接更新节点，请稍后重试',
                          'Could not reach update server; please try again later',
                          '更新サーバーに接続できませんでした。後ほど再試行してください',
                          '업데이트 서버에 연결할 수 없습니다. 잠시 후 다시 시도해 주세요',
                        )
                      : dtr(
                          '启动时自动静默检查新版本，不打扰日常使用',
                          'Silently checks for updates on startup without interrupting your flow',
                          '起動時にバックグラウンドで更新を確認します',
                          '시작 시 방해 없이 백그라운드에서 새 버전을 확인합니다',
                        ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                key: const Key('check-updates-btn'),
                onPressed: busy
                    ? null
                    : () => updater.checkForUpdates(silent: false),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  dtr('检查更新', 'Check for Updates', '更新を確認', '업데이트 확인'),
                ),
              ),
            ],
          ),
      ],
    );
  }

  String _statusLabel() {
    if (_c.hasConflict) {
      return dtr(
        '云端有新版本，请刷新核对',
        'Newer cloud version available; please refresh',
        'クラウドに新しい版があります。更新して確認してください',
        '클라우드에 새 버전이 있습니다. 새로고침해 확인하세요',
      );
    }
    if (_c.syncMode == WorkspaceSyncMode.migration) {
      return dtr(
        '等待确认迁移',
        'Awaiting migration confirmation',
        '移行の確認待ち',
        '이전 확인 대기 중',
      );
    }
    if (_c.syncing) return dtr('同步中…', 'Syncing…', '同期中…', '동기화 중…');
    if (_c.saving) return dtr('保存中…', 'Saving…', '保存中…', '저장 중…');
    return dtr('云端已连接', 'Cloud connected', 'クラウド接続済み', '클라우드 연결됨');
  }
}
