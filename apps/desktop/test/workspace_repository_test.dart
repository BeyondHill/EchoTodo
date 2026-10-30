import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/domain/workspace_rules.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';

void main() {
  late Directory directory;
  late WorkspaceRepository repository;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('echotodo-desktop-test-');
    repository = WorkspaceRepository(directory);
  });
  tearDown(() async {
    await repository.close();
    await directory.delete(recursive: true);
  });
  Workspace candidate() => WorkspaceRules.upsertTask(
    Workspace.empty(),
    const TodoTask(id: 't', title: '持久任务'),
    DateTime.utc(2026, 10, 10),
  );

  test('保存后重启读取，旧revision不能覆盖新数据', () async {
    expect((await repository.load()).tasks, isEmpty);
    final saved = await repository.save(candidate(), 0);
    expect(saved.revision, 1);
    await expectLater(repository.save(candidate(), 0), throwsStateError);
    await repository.close();
    repository = WorkspaceRepository(directory);
    expect((await repository.load()).tasks.single.title, '持久任务');
  });

  test('损坏文件加载失败，后续保存不能覆盖原内容', () async {
    final file = File(
      '${directory.path}${Platform.pathSeparator}workspace.json',
    );
    await file.writeAsString('{broken');
    await expectLater(repository.load(), throwsFormatException);
    await expectLater(repository.save(candidate(), 0), throwsStateError);
    expect(await file.readAsString(), '{broken');
  });

  test('主文件缺失时恢复替换前副本，不误读为新工作区', () async {
    final recovery = File(
      '${directory.path}${Platform.pathSeparator}workspace.previous.json',
    );
    await recovery.writeAsString(
      jsonEncode(candidate().copyWith(revision: 7).toJson()),
    );
    final recovered = await repository.load();
    expect(recovered.revision, 7);
    expect(recovered.tasks.single.id, 't');
    expect(
      await File(
        '${directory.path}${Platform.pathSeparator}workspace.json',
      ).exists(),
      isTrue,
    );
  });

  test('文件锁阻止另一个仓库同时打开同目录', () async {
    await repository.load();
    final other = WorkspaceRepository(directory);
    try {
      await expectLater(other.load(), throwsStateError);
      expect((await repository.load()).tasks, isEmpty);
    } finally {
      await other.close();
    }
  });

  test('保存中请求退出而写入失败时取消退出，修复后仍能重试', () async {
    final controller = WorkspaceController(repository);
    await controller.reload();
    final blocked = Directory(
      '${directory.path}${Platform.pathSeparator}workspace.pending.json',
    );
    await blocked.create();
    final saving = controller.mutate(
      (state) => WorkspaceRules.upsertTask(
        state,
        const TodoTask(id: 'draft', title: '未保存草稿'),
        DateTime.utc(2026, 10, 10),
      ),
    );
    final exiting = controller.requestClose();
    expect(await saving, isFalse);
    expect(await exiting, isFalse);
    expect(controller.state.tasks, isEmpty);
    expect(controller.error, isNotNull);
    await blocked.delete();
    expect(
      await controller.mutate(
        (state) => WorkspaceRules.upsertTask(
          state,
          const TodoTask(id: 'draft', title: '未保存草稿'),
          DateTime.utc(2026, 10, 10),
        ),
      ),
      isTrue,
    );
    expect(await controller.requestClose(), isTrue);
    controller.dispose();
  });

  test('番茄状态写入失败时取消退出，修复后可重试，任务数据独立', () async {
    final controller = WorkspaceController(repository);
    await controller.reload();
    final blocked = Directory('${directory.path}/focus.pending.json');
    await blocked.create();
    final saving = controller.focus.start('focus');
    final exiting = controller.requestClose();
    expect(await saving, isFalse);
    expect(await exiting, isFalse);
    expect(controller.focus.state.session, isNull);
    expect(controller.focus.error, isNotNull);
    expect(controller.state.tasks, isEmpty);
    await blocked.delete();
    expect(await controller.focus.start('focus'), isTrue);
    expect(await controller.requestClose(), isTrue);
    controller.dispose();
  });

  test('保存失败保持已保存状态，修复后重试不会丢草稿', () async {
    final controller = WorkspaceController(repository);
    await controller.reload();
    final temp = Directory(
      '${directory.path}${Platform.pathSeparator}workspace.pending.json',
    );
    await temp
        .create(); // A real filesystem failure at the staging-file boundary.
    final change = (Workspace state) => WorkspaceRules.upsertTask(
      state,
      const TodoTask(id: 'draft', title: '草稿'),
      DateTime.utc(2026, 10, 10),
    );
    expect(await controller.mutate(change), isFalse);
    expect(controller.state.tasks, isEmpty);
    expect(controller.error, isNotEmpty);
    await temp.delete();
    expect(await controller.mutate(change), isTrue);
    expect(controller.state.tasks.single.title, '草稿');
    expect(controller.error, isNull);
    controller.dispose();
  });
}
