import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import '../domain/backup_transfer.dart';
import '../domain/cloud_sync.dart';
import '../domain/models.dart';
import '../domain/focus.dart';

class WorkspaceRepository {
  final Directory directory;
  static final Set<String> _ownedPaths = {};
  RandomAccessFile? _lock;
  bool _blocked = false, _closed = false;
  bool _focusBlocked = true;
  Future<void> _chain = Future.value();
  WorkspaceRepository(this.directory);

  static Future<WorkspaceRepository> desktop() async {
    final env = Platform.environment;
    if (Platform.isWindows) {
      final root = env['APPDATA'];
      if (root == null || root.isEmpty) throw StateError('无法找到本机应用数据目录');
      return WorkspaceRepository(
        Directory('$root${Platform.pathSeparator}EchoTodoDesktop'),
      );
    }
    if (Platform.isMacOS) {
      // FileManager resolves the correct Application Support path inside the
      // macOS sandbox; HOME from the environment may point outside it.
      final root = await const MethodChannel(
        'dev.echotodo/storage',
      ).invokeMethod<String>('applicationSupport');
      if (root == null || root.isEmpty) throw StateError('无法找到本机应用数据目录');
      return WorkspaceRepository(Directory(root));
    }
    throw UnsupportedError('回响桌面端目前支持 Windows 和 macOS');
  }

  File _file(String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');
  String get _lockKey => Platform.isWindows
      ? directory.absolute.path.toLowerCase()
      : directory.absolute.path;

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final pending = _chain.then((_) => operation());
    _chain = pending.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return pending;
  }

  Future<void> _ensureLock() async {
    if (_closed) throw StateError('工作区已经关闭');
    if (_lock != null) return;
    // POSIX file locks can be process-scoped; guard aliases within this process too.
    if (!_ownedPaths.add(_lockKey)) throw StateError('另一个回响窗口正在使用本地数据，请先关闭该窗口');
    RandomAccessFile? handle;
    try {
      await directory.create(recursive: true);
      handle = await _file('workspace.lock').open(mode: FileMode.append);
      await handle.lock(FileLock.exclusive);
      _lock = handle;
    } catch (error) {
      await handle?.close();
      _ownedPaths.remove(_lockKey);
      if (error is FileSystemException && handle != null) {
        throw StateError('无法锁定本地数据，可能已由另一个回响进程打开');
      }
      rethrow;
    }
  }

  Future<Workspace> _read() async {
    final current = _file('workspace.json');
    final previous = _file('workspace.previous.json');
    if (!await current.exists()) {
      if (!await previous.exists()) return Workspace.empty();
      // Validate recovery before moving it. Corrupt recovery must remain untouched.
      final restored = Workspace.fromJson(
        jsonDecode(await previous.readAsString()),
      );
      await previous.rename(current.path);
      return restored;
    }
    return Workspace.fromJson(jsonDecode(await current.readAsString()));
  }

  Future<Workspace> load() => _serialize(() async {
    try {
      await _ensureLock();
      final state = await _read();
      _blocked = false;
      return state;
    } catch (_) {
      _blocked = true;
      rethrow;
    }
  });

  Future<Workspace> save(Workspace next, int expectedRevision) =>
      _serialize(() async {
        if (_blocked) throw StateError('本地数据尚未成功读取，禁止覆盖；请保留原文件并重试读取');
        await _ensureLock();
        validateWorkspace(next);
        late Workspace current;
        try {
          current = await _read();
        } catch (_) {
          _blocked = true;
          rethrow;
        }
        if (current.revision != expectedRevision)
          throw StateError('本地数据版本已变化，请重新读取后核对草稿');
        final saved = next.copyWith(revision: current.revision + 1);
        final pending = _file('workspace.pending.json');
        final target = _file('workspace.json');
        final previous = _file('workspace.previous.json');
        await pending.writeAsString(jsonEncode(saved.toJson()), flush: true);
        var movedPrevious = false;
        try {
          if (await target.exists()) {
            if (await previous.exists()) await previous.delete();
            await target.rename(previous.path);
            movedPrevious = true;
          }
          await pending.rename(target.path);
        } catch (_) {
          if (movedPrevious && !await target.exists())
            await previous.rename(target.path);
          rethrow;
        }
        return saved;
      });

  Future<void> backupForMigration(int expectedRevision) => _serialize(() async {
    if (_blocked) throw StateError('本地数据尚未成功读取，无法创建迁移备份');
    await _ensureLock();
    final current = await _read();
    if (current.revision != expectedRevision) {
      throw StateError('本地记录已发生变化，请刷新并重新确认迁移；没有上传旧数据');
    }
    final pending = _file('workspace.migration-backup.pending.json');
    final target = _file('workspace.migration-backup.json');
    await pending.writeAsString(jsonEncode(current.toJson()), flush: true);
    if (await target.exists()) await target.delete();
    await pending.rename(target.path);
  });

  Future<String> backupForImport(int expectedRevision) => _serialize(() async {
    if (_blocked) throw StateError('本地数据尚未成功读取，无法创建导入前备份');
    await _ensureLock();
    final current = await _read();
    if (current.revision != expectedRevision) {
      throw StateError('本地记录已发生变化，请重新确认导入；没有覆盖当前数据');
    }
    final pending = _file('workspace.import-backup.pending.json');
    final target = _file('workspace.import-backup.json');
    await pending.writeAsString(formatWorkspaceExportJson(current), flush: true);
    if (await target.exists()) await target.delete();
    await pending.rename(target.path);
    return target.path;
  });

  Future<String> saveCloudImportBackup(
    String userId,
    ServerSnapshot snapshot,
  ) => _serialize(() async {
    await _ensureLock();
    final safeUser = userId.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
    final pending = _file('cloud-import-backup-$safeUser.pending.json');
    final target = _file('cloud-import-backup-$safeUser.json');
    final payload = {
      'serverRevision': snapshot.serverRevision,
      'workspace': toServerWorkspaceJson(snapshot.workspace),
      'recordVersions': snapshot.recordVersions.toJson(),
    };
    await pending.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      flush: true,
    );
    if (await target.exists()) await target.delete();
    await pending.rename(target.path);
    return target.path;
  });

  Future<String> exportBackupFile(Workspace workspace) => _serialize(() async {
    await _ensureLock();
    final backupsDir = Directory(
      '${directory.path}${Platform.pathSeparator}backups',
    );
    await backupsDir.create(recursive: true);
    final now = DateTime.now();
    String pad(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${pad(now.month)}${pad(now.day)}-${pad(now.hour)}${pad(now.minute)}${pad(now.second)}';
    final target = File(
      '${backupsDir.path}${Platform.pathSeparator}echotodo-backup-$stamp.json',
    );
    await target.writeAsString(formatWorkspaceExportJson(workspace), flush: true);
    return target.path;
  });

  Future<FocusState> _readFocus() async {
    final current = _file('focus.json'),
        previous = _file('focus.previous.json');
    if (!await current.exists()) {
      if (!await previous.exists()) return FocusState.empty();
      final restored = FocusState.fromJson(
        jsonDecode(await previous.readAsString()),
      );
      await previous.rename(current.path);
      return restored;
    }
    return FocusState.fromJson(jsonDecode(await current.readAsString()));
  }

  Future<FocusState> loadFocus() => _serialize(() async {
    try {
      await _ensureLock();
      final state = await _readFocus();
      _focusBlocked = false;
      return state;
    } catch (_) {
      _focusBlocked = true;
      rethrow;
    }
  });

  Future<FocusState> saveFocus(FocusState next, int expectedRevision) =>
      _serialize(() async {
        if (_focusBlocked) throw StateError('专注数据尚未成功读取，禁止覆盖；请重试读取');
        await _ensureLock();
        FocusState.fromJson(next.toJson());
        late FocusState current;
        try {
          current = await _readFocus();
        } catch (_) {
          _focusBlocked = true;
          rethrow;
        }
        if (current.revision != expectedRevision)
          throw StateError('专注数据版本已变化，请重新读取');
        final saved = next.copy(revision: current.revision + 1);
        final pending = _file('focus.pending.json'),
            target = _file('focus.json'),
            previous = _file('focus.previous.json');
        await pending.writeAsString(jsonEncode(saved.toJson()), flush: true);
        var moved = false;
        try {
          if (await target.exists()) {
            if (await previous.exists()) await previous.delete();
            await target.rename(previous.path);
            moved = true;
          }
          await pending.rename(target.path);
        } catch (_) {
          if (moved && !await target.exists())
            await previous.rename(target.path);
          rethrow;
        }
        return saved;
      });

  Future<void> close() => _serialize(() async {
    if (_closed) return;
    _closed = true;
    final handle = _lock;
    _lock = null;
    if (handle == null) return;
    try {
      await handle.unlock();
    } finally {
      await handle.close();
      _ownedPaths.remove(_lockKey);
    }
  });
}
