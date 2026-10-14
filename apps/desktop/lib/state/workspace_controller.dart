import 'package:flutter/foundation.dart';
import '../domain/models.dart';
import '../storage/workspace_repository.dart';
import 'focus_controller.dart';

class WorkspaceController extends ChangeNotifier {
  final WorkspaceRepository repository;
  late final FocusController focus;
  Workspace state = Workspace.empty();
  bool ready = false, loading = false, saving = false;
  String? error;
  Future<void> _chain = Future.value();
  bool _disposed = false;
  int _pendingWrites = 0;
  bool closing = false;
  bool _lastWriteSucceeded = true;
  WorkspaceController(this.repository) {
    focus = FocusController(repository);
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  String _message(Object error) => error is FormatException
      ? error.message
      : error is StateError
      ? error.message.toString()
      : '无法保存或读取本地数据，请检查磁盘和文件权限后重试。';

  Future<void> reload() async {
    if (loading || saving) return;
    loading = true;
    error = null;
    _publish();
    try {
      state = await repository.load();
      ready = true;
      await focus.reload();
    } catch (e) {
      error = _message(e);
      ready = false;
    } finally {
      loading = false;
      _publish();
    }
  }

  Future<bool> mutate(Workspace Function(Workspace) change) {
    if (closing) return Future.value(false);
    _pendingWrites++;
    final operation = _chain.then((_) async {
      if (!ready || loading) {
        _pendingWrites--;
        _lastWriteSucceeded = false;
        error = '请先成功读取本地数据';
        _publish();
        return false;
      }
      saving = true;
      error = null;
      _publish();
      try {
        final candidate = change(state);
        state = await repository.save(candidate, state.revision);
        _lastWriteSucceeded = true;
        return true;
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
    super.dispose();
  }
}
