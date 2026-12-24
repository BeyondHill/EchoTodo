import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/cloud_sync.dart';
import '../domain/focus.dart';
import '../domain/journal.dart';
import '../domain/models.dart';
import '../storage/cloud_client.dart';
import '../storage/session_storage.dart';
import '../storage/workspace_repository.dart';
import 'focus_controller.dart';
import 'hall_controller.dart';
import 'team_controller.dart';

class PendingMigration {
  final Workspace local;
  final ServerSnapshot remote;
  const PendingMigration({required this.local, required this.remote});
}

class _CloudContext {
  final String sessionId;
  final ServerSnapshot snapshot;
  const _CloudContext({required this.sessionId, required this.snapshot});
}

class WorkspaceController extends ChangeNotifier {
  final WorkspaceRepository repository;
  late final FocusController focus;
  late final TeamController teams;
  late final HallController hall;
  late final CloudClient _cloud;
  late final LocalReviewNotesStorage _reviewNotes;
  Workspace state = Workspace.empty();
  bool ready = false, loading = false, saving = false;
  bool authBusy = false, syncing = false, hasConflict = false;
  String? error;
  String? authError;
  String? notice;
  WorkspaceSyncMode syncMode = WorkspaceSyncMode.local;
  PendingMigration? pendingMigration;
  CloudSession? _session;
  String? _loadedSessionId;
  _CloudContext? _cloudContext;
  bool _storageLoaded = false;
  int _loadGeneration = 0;
  Future<void> _chain = Future.value();
  bool _disposed = false;
  int _pendingWrites = 0;
  bool closing = false;
  bool _lastWriteSucceeded = true;
  bool _focusSyncing = false;
  EchoInbox echoInbox = const EchoInbox();
  bool inboxLoading = false;
  String? inboxError;
  DateTime? _inboxReadAt;

  WorkspaceController(
    this.repository, {
    CloudClient? cloudClient,
    LocalReviewNotesStorage? reviewNotesStorage,
  }) {
    focus = FocusController(repository);
    focus.onRecordsAdded = _pushFocusRecordsToCloud;
    _reviewNotes =
        reviewNotesStorage ?? LocalReviewNotesStorage(repository.directory);
    if (cloudClient != null) {
      _cloud = cloudClient;
    } else {
      final storage = FileCloudSessionStorage(repository.directory);
      _cloud = CloudClient(storage: storage, onSession: _onSessionUpdated);
    }
    _session = _cloud.session;
    teams = TeamController(_cloud, () => _session?.id);
    hall = HallController(_cloud, () => _session?.id);
  }

  CloudUser? get user => _session?.user;
  String? get sessionId => _session?.id;
  String get apiBaseUrl => _cloud.baseUrl;
  bool get isLoggedIn => _session != null;
  bool get isCloudMode => syncMode == WorkspaceSyncMode.cloud;
  int get unreadInboxCount {
    if (!isLoggedIn) return 0;
    final cutoff = _inboxReadAt;
    if (cutoff == null) return echoInbox.items.length;
    return echoInbox.items.where((i) => i.createdAt.isAfter(cutoff)).length;
  }

  void _onSessionUpdated(CloudSession? next) {
    final changed = _session?.id != next?.id;
    _session = next;
    if (changed && next == null) {
      teams.clear();
      hall.clearUserState();
      echoInbox = const EchoInbox();
      inboxError = null;
      _inboxReadAt = null;
    }
    _publish();
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  String _message(Object err) => err is ApiException
      ? err.message
      : err is FormatException
      ? err.message
      : err is StateError
      ? err.message.toString()
      : '无法保存或读取数据，请检查网络或磁盘权限后重试。';

  Future<void> _ensureSessionLoaded() async {
    if (_storageLoaded) return;
    await _cloud.storage.load();
    _session = _cloud.session;
    _storageLoaded = true;
  }

  void _assertSession(String? expected) {
    if (sessionId != expected) {
      throw const ApiException(401, '登录账号已发生变化，请重新读取工作区；没有向新账号保存数据');
    }
  }

  Future<Workspace> _withLocalReviewNotes(
    Workspace remote,
    String? userId,
    String? activeSessionId,
  ) async {
    final local = await _reviewNotes.load(_cloud.baseUrl, userId);
    final merged = {...local};
    if (activeSessionId != null) {
      try {
        final cloudNotes = await _cloud.listReviewNotes(
          expectedSessionId: activeSessionId,
        );
        for (final entry in cloudNotes.entries) {
          if (entry.value.trim().isNotEmpty) {
            merged[entry.key] = entry.value;
          }
        }
      } catch (_) {
        /* keep local review notes when offline or mock omits endpoint */
      }
    }
    return remote.copyWith(reviewNotes: merged);
  }

  Future<void> _selectCloud(ServerSnapshot snapshot, String activeSessionId) async {
    final activeUser = _session?.user.id;
    final hydrated = await _withLocalReviewNotes(
      snapshot.workspace,
      activeUser,
      activeSessionId,
    );
    _assertSession(activeSessionId);
    state = hydrated;
    _cloudContext = _CloudContext(sessionId: activeSessionId, snapshot: snapshot);
    syncMode = WorkspaceSyncMode.cloud;
    pendingMigration = null;
    hasConflict = false;
  }

  Future<void> reload() async {
    if (saving || closing) return;
    await _ensureSessionLoaded();
    final generation = ++_loadGeneration;
    loading = true;
    error = null;
    _publish();
    try {
      if (_session != null) {
        try {
          _session = await _cloud.restore();
        } on ApiException catch (e) {
          if (e.status == 401) {
            // Session expired/revoked: return cleanly to local guest mode with explanation.
            _session = null;
            authError = e.message;
          } else {
            rethrow;
          }
        }
      }
      if (_loadGeneration != generation) return;
      final activeSession = _session;
      if (activeSession != null) {
        final remote = await _cloud.getWorkspace(
          expectedSessionId: activeSession.id,
        );
        if (_loadGeneration != generation || sessionId != activeSession.id) {
          return;
        }
        Workspace? local;
        String? localReadError;
        if (remote.serverRevision == 0) {
          try {
            local = await repository.load();
          } catch (e) {
            localReadError = _message(e);
          }
          if (_loadGeneration != generation || sessionId != activeSession.id) {
            return;
          }
        }
        if (local != null &&
            resolveWorkspaceSyncMode(local, remote, true) ==
                WorkspaceSyncMode.migration) {
          state = local;
          syncMode = WorkspaceSyncMode.migration;
          pendingMigration = PendingMigration(local: local, remote: remote);
          _cloudContext = null;
          hasConflict = false;
          notice = '检测到本机记录，请先确认是否迁移到云端';
        } else {
          await _selectCloud(remote, activeSession.id);
          notice = localReadError != null
              ? '已读取云端；$localReadError，本机记录未迁移'
              : '已从云端同步';
        }
        _loadedSessionId = activeSession.id;
        ready = true;
        error = null;
      } else {
        final local = await repository.load();
        if (_loadGeneration != generation || sessionId != null) return;
        state = local;
        syncMode = WorkspaceSyncMode.local;
        pendingMigration = null;
        _cloudContext = null;
        hasConflict = false;
        _loadedSessionId = null;
        ready = true;
        error = null;
        notice = null;
      }
      await focus.reload();
      if (_session != null && isCloudMode) {
        final today = localDay(DateTime.now());
        unawaited(_syncFocusWithCloud());
        unawaited(refreshEchoInbox(day: today));
        unawaited(hall.refreshMine(today));
        unawaited(teams.refreshMyTasks(today));
        unawaited(teams.refreshMyProjects(today));
      }
    } catch (e) {
      if (_loadGeneration == generation) {
        error = _message(e);
        if (_loadedSessionId != sessionId) ready = false;
      }
    } finally {
      if (_loadGeneration == generation) {
        loading = false;
        _publish();
      }
    }
  }

  Future<void> syncFromCloud() async {
    if (loading ||
        saving ||
        closing ||
        syncing ||
        hasConflict ||
        syncMode != WorkspaceSyncMode.cloud) {
      return;
    }
    final activeSessionId = sessionId;
    if (activeSessionId == null || _loadedSessionId != activeSessionId) return;
    syncing = true;
    try {
      final remote = await _cloud.getWorkspace(
        expectedSessionId: activeSessionId,
      );
      if (loading ||
          saving ||
          closing ||
          hasConflict ||
          sessionId != activeSessionId) {
        return;
      }
      await _selectCloud(remote, activeSessionId);
      error = null;
      notice = '已同步云端最新记录';
    } on ApiException catch (e) {
      if (e.status == 401 && sessionId == null) {
        authError = e.message;
        await reload();
        return;
      }
      // Background sync failure keeps current view readable without hiding the error.
      if (sessionId == activeSessionId) {
        error = e.message;
      }
    } catch (e) {
      if (sessionId == activeSessionId) {
        error = _message(e);
      }
    } finally {
      syncing = false;
      _publish();
    }
  }

  Future<bool> login({
    required String username,
    required String password,
  }) async {
    if (authBusy || closing) return false;
    await _ensureSessionLoaded();
    authBusy = true;
    authError = null;
    error = null;
    _publish();
    try {
      final next = await _cloud.login(
        username: username.trim(),
        password: password,
      );
      _session = next;
      notice = '已登录，正在读取云端工作区';
      authBusy = false;
      _publish();
      await reload();
      return error == null;
    } catch (e) {
      authError = _message(e);
      authBusy = false;
      _publish();
      return false;
    }
  }

  Future<bool> register({
    required String username,
    required String password,
    required String nickname,
  }) async {
    if (authBusy || closing) return false;
    await _ensureSessionLoaded();
    authBusy = true;
    authError = null;
    error = null;
    _publish();
    try {
      await _cloud.register(
        username: username.trim(),
        password: password,
        nickname: nickname.trim(),
      );
      final next = await _cloud.login(
        username: username.trim(),
        password: password,
      );
      _session = next;
      notice = '账号已创建并登录，正在读取云端工作区';
      authBusy = false;
      _publish();
      await reload();
      return error == null;
    } catch (e) {
      authError = _message(e);
      authBusy = false;
      _publish();
      return false;
    }
  }

  Future<void> logout() async {
    if (authBusy || closing) return;
    authBusy = true;
    authError = null;
    _publish();
    try {
      final currentId = sessionId;
      if (currentId != null) {
        try {
          await _cloud.logout(expectedSessionId: currentId);
        } catch (_) {
          // Even if network fails, local session is already invalidated in CloudClient.logout finally.
        }
      }
      _session = null;
      _cloudContext = null;
      pendingMigration = null;
      hasConflict = false;
      echoInbox = const EchoInbox();
      inboxError = null;
      _inboxReadAt = null;
      notice = '已退出登录，恢复为本机工作区';
    } finally {
      authBusy = false;
      _publish();
    }
    await reload();
  }

  Future<bool> updateNickname(String nickname) async {
    final sid = sessionId;
    if (sid == null || authBusy || closing) return false;
    authBusy = true;
    authError = null;
    notice = null;
    _publish();
    try {
      final updated = await _cloud.updateProfile(
        nickname.trim(),
        expectedSessionId: sid,
      );
      if (sessionId == sid && _session != null) {
        _session = CloudSession(
          id: _session!.id,
          user: updated,
          tokens: _session!.tokens,
        );
      }
      notice = '昵称已更新，小队与打卡大厅已同步';
      return true;
    } catch (e) {
      authError = _message(e);
      return false;
    } finally {
      authBusy = false;
      _publish();
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final sid = sessionId;
    if (sid == null || authBusy || closing) return false;
    authBusy = true;
    authError = null;
    notice = null;
    _publish();
    try {
      await _cloud.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
        expectedSessionId: sid,
      );
      notice = '密码已修改，下次登录请使用新密码';
      return true;
    } catch (e) {
      authError = _message(e);
      return false;
    } finally {
      authBusy = false;
      _publish();
    }
  }

  Future<void> _pushFocusRecordsToCloud(List<FocusRecord> added) async {
    final sid = sessionId;
    if (sid == null || added.isEmpty) return;
    try {
      await _cloud.mergeFocusSessions(added, expectedSessionId: sid);
    } catch (_) {
      /* offline-tolerant; will merge on next reload */
    }
  }

  Future<void> _syncFocusWithCloud() async {
    final sid = sessionId;
    if (sid == null || _focusSyncing || !focus.ready) return;
    _focusSyncing = true;
    try {
      final local = focus.state.records;
      final remote = local.isEmpty
          ? await _cloud.listFocusSessions(expectedSessionId: sid)
          : await _cloud.mergeFocusSessions(
              local.length > 500 ? local.sublist(local.length - 500) : local,
              expectedSessionId: sid,
            );
      if (sessionId != sid) return;
      final merged = mergeFocusRecords(focus.state.records, remote);
      await focus.replaceRecordsFromMerge(merged);
    } catch (_) {
      /* ignore when offline or mock server omits /focus-sessions */
    } finally {
      _focusSyncing = false;
    }
  }

  Future<void> refreshEchoInbox({String? day}) async {
    final sid = sessionId;
    if (sid == null) {
      echoInbox = const EchoInbox();
      _publish();
      return;
    }
    inboxLoading = true;
    inboxError = null;
    _publish();
    try {
      final data = await _cloud.getEchoInbox(
        day ?? localDay(DateTime.now()),
        expectedSessionId: sid,
      );
      if (sessionId != sid) return;
      echoInbox = data;
    } catch (e) {
      if (sessionId == sid) {
        inboxError = _message(e);
      }
    } finally {
      inboxLoading = false;
      _publish();
    }
  }

  void markInboxRead() {
    _inboxReadAt = echoInbox.items.isNotEmpty
        ? echoInbox.items.first.createdAt
        : DateTime.now().toUtc();
    _publish();
  }

  Future<bool> updateApiBaseUrl(String rawUrl) async {
    if (authBusy || saving || closing) return false;
    await _ensureSessionLoaded();
    authBusy = true;
    authError = null;
    _publish();
    try {
      await _cloud.setBaseUrl(rawUrl);
      _session = null;
      _cloudContext = null;
      pendingMigration = null;
      hasConflict = false;
      notice = '已更新服务器地址';
      authBusy = false;
      _publish();
      await reload();
      return true;
    } catch (e) {
      authError = _message(e);
      authBusy = false;
      _publish();
      return false;
    }
  }

  Future<bool> migrateLocalToCloud() {
    if (closing) return Future.value(false);
    final activeSessionId = sessionId;
    final pending = pendingMigration;
    _pendingWrites++;
    final op = _chain.then((_) async {
      saving = true;
      error = null;
      authError = null;
      _publish();
      try {
        _assertSession(activeSessionId);
        if (pending == null || pending != pendingMigration || loading) {
          throw StateError('没有待迁移的本地工作区，请重新读取');
        }
        await repository.backupForMigration(pending.local.revision);
        _assertSession(activeSessionId);
        final snapshot = await _cloud.importWorkspace(
          pending.local,
          expectedServerRevision: pending.remote.serverRevision,
          expectedSessionId: activeSessionId,
        );
        _assertSession(activeSessionId);
        if (pending.local.reviewNotes.isNotEmpty) {
          await _reviewNotes.save(
            _cloud.baseUrl,
            _session?.user.id,
            pending.local.reviewNotes,
          );
        }
        await _selectCloud(snapshot, activeSessionId!);
        notice = '本地记录已备份并迁移到云端，本机游客副本仍保留';
        _lastWriteSucceeded = true;
        return true;
      } catch (e) {
        _lastWriteSucceeded = false;
        if (sessionId == activeSessionId) {
          error = _message(e);
          notice = '迁移未完成，本地记录仍保留';
        }
        return false;
      } finally {
        _pendingWrites--;
        saving = false;
        _publish();
      }
    });
    _chain = op.then<void>((_) {});
    return op;
  }

  Future<bool> useCloudWorkspace() {
    if (closing) return Future.value(false);
    final activeSessionId = sessionId;
    final pending = pendingMigration;
    _pendingWrites++;
    final op = _chain.then((_) async {
      saving = true;
      error = null;
      authError = null;
      _publish();
      try {
        _assertSession(activeSessionId);
        if (pending == null || pending != pendingMigration || loading) {
          throw StateError('没有待处理的迁移，请重新读取');
        }
        await repository.backupForMigration(pending.local.revision);
        _assertSession(activeSessionId);
        var remote = await _cloud.getWorkspace(
          expectedSessionId: activeSessionId,
        );
        _assertSession(activeSessionId);
        if (remote.serverRevision == 0) {
          remote = await _cloud.importWorkspace(
            remote.workspace,
            expectedServerRevision: 0,
            expectedSessionId: activeSessionId,
          );
          _assertSession(activeSessionId);
        }
        await _selectCloud(remote, activeSessionId!);
        notice = '已切换到云端工作区，本机记录与备份仍保留';
        _lastWriteSucceeded = true;
        return true;
      } catch (e) {
        _lastWriteSucceeded = false;
        if (sessionId == activeSessionId) {
          error = _message(e);
        }
        return false;
      } finally {
        _pendingWrites--;
        saving = false;
        _publish();
      }
    });
    _chain = op.then<void>((_) {});
    return op;
  }

  Future<String?> exportCurrentBackupToFile() async {
    if (!ready || loading || closing) {
      error = '数据尚未读取成功，暂时无法导出备份';
      _publish();
      return null;
    }
    try {
      final path = await repository.exportBackupFile(state);
      notice = '已导出备份：$path';
      error = null;
      _publish();
      return path;
    } catch (e) {
      error = _message(e);
      _publish();
      return null;
    }
  }

  Future<bool> importWorkspaceBackup(
    Workspace imported, {
    required int expectedRevision,
  }) {
    if (closing) return Future.value(false);
    final activeSessionId = sessionId;
    _pendingWrites++;
    final operation = _chain.then((_) async {
      if (!ready || loading || _loadedSessionId != activeSessionId) {
        _pendingWrites--;
        _lastWriteSucceeded = false;
        error = '请先成功读取工作区数据后再导入';
        _publish();
        return false;
      }
      if (syncMode == WorkspaceSyncMode.migration) {
        _pendingWrites--;
        _lastWriteSucceeded = false;
        error = '请先完成首次云端迁移后再导入备份';
        _publish();
        return false;
      }
      if (hasConflict) {
        _pendingWrites--;
        _lastWriteSucceeded = false;
        error = '云端已有更新，请先刷新云端数据后再导入';
        _publish();
        return false;
      }
      saving = true;
      error = null;
      _publish();
      try {
        _assertSession(activeSessionId);
        final current = state;
        if (current.revision != expectedRevision) {
          throw StateError('工作区已有更新，请重新确认备份后再导入；没有覆盖当前数据');
        }
        validateWorkspace(imported);
        if (syncMode == WorkspaceSyncMode.cloud) {
          final ctx = _cloudContext;
          final currentUser = _session?.user;
          if (ctx == null ||
              ctx.sessionId != activeSessionId ||
              currentUser == null) {
            throw StateError('云端缺少当前记录版本，请重新读取工作区后导入');
          }
          final backupPath = await repository.saveCloudImportBackup(
            currentUser.id,
            ctx.snapshot,
          );
          _assertSession(activeSessionId);
          final changes = buildWorkspaceChanges(
            current,
            imported,
            ctx.snapshot.recordVersions,
            expectedServerRevision: current.revision,
          );
          final snapshot = await _cloud.applyWorkspaceChanges(
            changes,
            expectedSessionId: activeSessionId,
          );
          _assertSession(activeSessionId);
          if (imported.reviewNotes.isNotEmpty) {
            await _reviewNotes.save(
              _cloud.baseUrl,
              currentUser.id,
              imported.reviewNotes,
            );
          }
          await _selectCloud(snapshot, activeSessionId!);
          notice = '已备份云端旧数据（$backupPath）并完成导入';
        } else {
          final backupPath = await repository.backupForImport(expectedRevision);
          state = await repository.save(imported, current.revision);
          notice = '已备份本地旧数据（$backupPath）并完成导入';
        }
        _lastWriteSucceeded = true;
        return true;
      } on ApiException catch (e) {
        _lastWriteSucceeded = false;
        if (e.status == 409) hasConflict = true;
        error = e.message;
        return false;
      } catch (e) {
        _lastWriteSucceeded = false;
        error = _message(e);
        return false;
      } finally {
        _pendingWrites--;
        saving = false;
        _publish();
      }
    });
    _chain = operation.then<void>((_) {});
    return operation;
  }

  Future<bool> mutate(Workspace Function(Workspace) change) {
    if (closing) return Future.value(false);
    final activeSessionId = sessionId;
    _pendingWrites++;
    final operation = _chain.then((_) async {
      if (!ready || loading || _loadedSessionId != activeSessionId) {
        _pendingWrites--;
        _lastWriteSucceeded = false;
        error = '请先成功读取工作区数据';
        _publish();
        return false;
      }
      if (syncMode == WorkspaceSyncMode.migration) {
        _pendingWrites--;
        _lastWriteSucceeded = false;
        error = '请先在账号与云同步中完成首次本地记录迁移';
        _publish();
        return false;
      }
      if (hasConflict) {
        _pendingWrites--;
        _lastWriteSucceeded = false;
        error = '云端已有更新，请先刷新云端数据并核对后再保存';
        _publish();
        return false;
      }
      saving = true;
      error = null;
      _publish();
      try {
        _assertSession(activeSessionId);
        final current = state;
        final candidate = change(current);
        validateWorkspace(candidate);
        if (syncMode == WorkspaceSyncMode.cloud) {
          final ctx = _cloudContext;
          if (ctx == null || ctx.sessionId != activeSessionId) {
            throw StateError('云端缺少当前记录版本，请重新读取工作区后保存');
          }
          final notesChanged = !mapEquals(
            current.reviewNotes,
            candidate.reviewNotes,
          );
          final changes = buildWorkspaceChanges(
            current,
            candidate,
            ctx.snapshot.recordVersions,
          );
          if (!changes.isEmpty) {
            final snapshot = await _cloud.applyWorkspaceChanges(
              changes,
              expectedSessionId: activeSessionId,
            );
            _assertSession(activeSessionId);
            if (notesChanged) {
              await _reviewNotes.save(
                _cloud.baseUrl,
                _session?.user.id,
                candidate.reviewNotes,
              );
            }
            await _selectCloud(snapshot, activeSessionId!);
            notice = '已保存到云端';
          } else if (notesChanged) {
            await _reviewNotes.save(
              _cloud.baseUrl,
              _session?.user.id,
              candidate.reviewNotes,
            );
            state = current.copyWith(reviewNotes: candidate.reviewNotes);
            var cloudSaved = false;
            try {
              final changedDays = <String>{
                ...current.reviewNotes.keys,
                ...candidate.reviewNotes.keys,
              }.where((d) => current.reviewNotes[d] != candidate.reviewNotes[d]);
              for (final d in changedDays) {
                await _cloud.saveReviewNote(
                  d,
                  candidate.reviewNotes[d] ?? '',
                  expectedSessionId: activeSessionId,
                );
              }
              cloudSaved = true;
            } catch (_) {
              /* local review note is already safely persisted */
            }
            notice = cloudSaved ? '每日回顾已同步到云端' : '每日回顾已保存在本机';
          }
        } else {
          state = await repository.save(candidate, current.revision);
          notice = null;
        }
        _lastWriteSucceeded = true;
        return true;
      } on ApiException catch (e) {
        _lastWriteSucceeded = false;
        if (e.status == 409) {
          hasConflict = true;
        }
        error = e.message;
        return false;
      } catch (e) {
        _lastWriteSucceeded = false;
        error = _message(e);
        return false;
      } finally {
        _pendingWrites--;
        saving = false;
        _publish();
      }
    });
    _chain = operation.then<void>((_) {});
    return operation;
  }

  Future<bool> requestClose() async {
    if (closing) return false;
    final hadPendingWrites = _pendingWrites > 0;
    closing = true;
    _publish();
    final focusSaved = await focus.prepareClose();
    await _chain;
    if (!focusSaved || (hadPendingWrites && !_lastWriteSucceeded)) {
      closing = false;
      focus.cancelClose();
      _publish();
      return false;
    }
    try {
      await repository.close();
      return true;
    } catch (e) {
      closing = false;
      focus.cancelClose();
      error = _message(e);
      _publish();
      return false;
    }
  }

  /// Used when the application closes so queued writes finish before releasing the lock.
  Future<void> close() async {
    await _chain;
    await focus.drain();
    await repository.close();
  }

  @override
  void dispose() {
    _disposed = true;
    focus.dispose();
    teams.dispose();
    hall.dispose();
    super.dispose();
  }
}
