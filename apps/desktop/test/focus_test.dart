import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/domain/focus.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/state/focus_controller.dart';

void main() {
  final start = DateTime(2026, 10, 10, 12);
  test('持久化计时和完成时刻为带时区的 UTC', () {
    final state = FocusState.empty().start('focus', start);
    expect(state.session!.toJson()['segmentStartedAt'], endsWith('Z'));
    final finished = state.settle(start.add(const Duration(minutes: 25)));
    expect(finished.records.single.toJson()['completedAt'], endsWith('Z'));
    final recovered = FocusState.fromJson(state.toJson());
    expect(
      recovered.session!.elapsed(start.add(const Duration(minutes: 5))),
      300000,
    );
  });
  test('暂停不累计、恢复后到时仅记一次，不自动改变任务', () {
    var state = FocusState.empty().start(
      'focus',
      start,
      task: const TodoTask(id: 't', title: '专注任务'),
    );
    state = state.pause(start.add(const Duration(minutes: 10)));
    expect(state.session!.elapsed(start.add(const Duration(hours: 1))), 600000);
    state = state.resume(start.add(const Duration(hours: 1)));
    state = state.settle(start.add(const Duration(hours: 1, minutes: 15)));
    expect(state.session!.status, 'completed');
    expect(state.records.single.durationMs, 1500000);
    expect(state.records.single.taskId, 't');
    expect(state.settle(start.add(const Duration(days: 1))).records.length, 1);
  });
  test('正计时允许超过三小时，结束记实际时长；休息不记轮次', () {
    var state = FocusState.empty().start('countup', start);
    state = state.stop(start.add(const Duration(hours: 4)));
    expect(state.records.single.durationMs, 14400000);
    expect(
      FocusState.empty()
          .start('break', start)
          .settle(start.add(const Duration(minutes: 5)))
          .records,
      isEmpty,
    );
    expect(
      FocusState.empty()
          .start('focus', start)
          .stop(start.add(const Duration(minutes: 3)))
          .records,
      isEmpty,
    );
  });
  test('重启恢复时间戳，到时写一次记录；损坏专注文件拒绝覆盖', () async {
    final directory = await Directory.systemTemp.createTemp('echotodo-focus-');
    var repo = WorkspaceRepository(directory);
    var now = start;
    var controller = FocusController(repo, now: () => now);
    try {
      await controller.reload();
      expect(await controller.start('focus'), isTrue);
      controller.dispose();
      await repo.close();
      repo = WorkspaceRepository(directory);
      now = start.add(const Duration(minutes: 30));
      controller = FocusController(repo, now: () => now);
      await controller.reload();
      expect(controller.state.records.length, 1);
      await controller.refresh();
      expect(controller.state.records.length, 1);
      expect((await repo.load()).tasks, isEmpty);
      final file = File('${directory.path}/focus.json');
      await file.writeAsString('{broken');
      await controller.reload();
      expect(controller.ready, isFalse);
      expect(await controller.start('focus'), isFalse);
      expect(await file.readAsString(), '{broken');
    } finally {
      controller.dispose();
      await repo.close();
      await directory.delete(recursive: true);
    }
  });
}
