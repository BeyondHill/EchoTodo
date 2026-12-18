import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/models.dart';
import '../domain/focus.dart';
import '../storage/workspace_repository.dart';

class FocusController extends ChangeNotifier {
  final WorkspaceRepository repository;
  final DateTime Function() now;
  Future<void> Function(List<FocusRecord> added)? onRecordsAdded;
  FocusState state = FocusState.empty();
  bool ready = false, loading = false, saving = false, closing = false;
  String? error;
  bool _disposed = false;
  Future<void> _chain = Future.value();
  FocusState Function(FocusState)? _failedChange;
  late final Timer _timer;
  FocusController(this.repository, {DateTime Function()? now})
    : now = now ?? DateTime.now {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!ready || loading || saving || closing || error != null) return;
      unawaited(refresh());
    });
  }
  void _publish() {
    if (!_disposed) notifyListeners();
  }

  String _message(Object e) => e is FormatException
      ? e.message
      : e is StateError
      ? e.message.toString()
      : '无法保存或读取专注数据，请检查磁盘和权限后重试。';
  Future<void> reload() async {
    if (loading || saving || closing) return;
    loading = true;
    error = null;
    _publish();
    try {
      state = await repository.loadFocus();
      _failedChange = null;
      ready = true;
    } catch (e) {
      ready = false;
      error = _message(e);
    } finally {
      loading = false;
      _publish();
    }
    if (ready) await refresh();
  }

  Future<bool> _change(FocusState Function(FocusState) change) {
    if (closing || !ready || loading) return Future.value(false);
    saving = true;
    _publish();
    final operation = _chain.then((_) async {
      try {
        final previousCount = state.records.length;
        final next = change(state);
        if (!identical(next, state)) {
          state = await repository.saveFocus(next, state.revision);
          if (state.records.length > previousCount) {
            final added = state.records.sublist(previousCount);
            final hook = onRecordsAdded;
            if (hook != null) unawaited(hook(added));
          }
        }
        error = null;
        _failedChange = null;
        return true;
      } catch (e) {
        _failedChange = change;
        error = _message(e);
        return false;
      }
    });
    // Keep saving true until all accepted operations finish.
    final end = operation.then<void>((_) {});
    _chain = end;
    return operation.whenComplete(() {
      if (identical(_chain, end)) saving = false;
      _publish();
    });
  }

  Future<bool> start(String mode, {TodoTask? task}) =>
      _change((s) => s.start(mode, now(), task: task));
  Future<bool> pause() => _change((s) => s.pause(now()));
  Future<bool> resume() => _change((s) => s.resume(now()));
  Future<bool> acknowledgeEntertainment() =>
      _change((s) => s.acknowledgeEntertainment(now()));
  Future<bool> stop() => _change((s) => s.stop(now()));
  Future<bool> settings(int focus, int rest) =>
      _change((s) => s.settings(focus, rest));

  Future<void> replaceRecordsFromMerge(List<FocusRecord> merged) async {
    if (!ready || loading || saving || closing) return;
    if (merged.length == state.records.length) return;
    await _change(
      (s) => FocusState(
        revision: s.revision,
        focusMinutes: s.focusMinutes,
        breakMinutes: s.breakMinutes,
        session: s.session,
        records: merged,
      ),
    );
  }
  Future<void> retry() async {
    final change = _failedChange;
    if (ready && change != null) {
      await _change(change);
    } else {
      await reload();
    }
  }

  Future<bool> refresh() {
    if (!ready || loading || closing) return Future.value(false);
    if (identical(state.settle(now()), state)) {
      _publish();
      return Future.value(true);
    }
    return _change((s) => s.settle(now()));
  }

  Future<bool> prepareClose() async {
    closing = true;
    await _chain;
    if (error != null && ready) {
      closing = false;
      _publish();
      return false;
    }
    return true;
  }

  void cancelClose() {
    closing = false;
    _publish();
  }

  Future<void> drain() => _chain;
  @override
  void dispose() {
    _disposed = true;
    _timer.cancel();
    super.dispose();
  }
}
