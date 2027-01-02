import 'dart:convert';
import 'dart:io';
import 'package:echotodo_desktop/domain/backup_transfer.dart';
import 'package:echotodo_desktop/domain/cloud_sync.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';
import 'package:echotodo_desktop/storage/cloud_client.dart';
import 'package:echotodo_desktop/storage/session_storage.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _envelope(Object? data) => {
  'code': 0,
  'message': 'success',
  'data': data,
};

void main() {
  test('parseBackupImportJson 支持工作区导出、云端快照与旧字段，并拒绝损坏数据', () {
    const project = TodoProject(id: 'p1', title: '项目一');
    const task = TodoTask(
      id: 't1',
      title: '任务一',
      projectId: 'p1',
      scheduledOn: '2026-12-17',
    );
    final ws = Workspace(
      revision: 4,
      projects: const [project],
      tasks: const [task],
      reviewNotes: const {'2026-12-17': '保持耐心'},
    );
    final parsed = parseBackupImportJson(formatWorkspaceExportJson(ws));
    expect(parsed.sourceKind, BackupSourceKind.workspace);
    expect(parsed.projectCount, 1);
    expect(parsed.taskCount, 1);
    expect(parsed.hasReviewNotes, isTrue);

    final cloudRaw = jsonEncode({
      'serverRevision': 2,
      'workspace': toServerWorkspaceJson(ws),
      'recordVersions': {
        'projects': {'p1': 1},
        'tasks': {'t1': 2},
        'settings': 1,
      },
    });
    final cloudParsed = parseBackupImportJson(cloudRaw);
    expect(cloudParsed.sourceKind, BackupSourceKind.cloudSnapshot);
    expect(cloudParsed.taskCount, 1);

    expect(() => parseBackupImportJson('{bad'), throwsFormatException);
    expect(
      () => parseBackupImportJson(
        jsonEncode({
          'schemaVersion': 1,
          'projects': const [],
          'tasks': [task.toJson()],
          'settings': const WorkspaceSettings().toJson(),
        }),
      ),
      throwsFormatException,
    );
    expect(
      () => parseBackupImportJson(
        jsonEncode({
          'schemaVersion': 1,
          'projects': const [],
          'tasks': const [],
          'settings': const WorkspaceSettings().toJson(),
          'extraUnknown': 1,
        }),
      ),
      throwsFormatException,
    );
  });

  test('本地模式导出备份文件、校验版本并自动备份旧数据后再导入', () async {
    final dir = await Directory.systemTemp.createTemp('echotodo-backup-local-');
    addTearDown(() => dir.delete(recursive: true));

    final repo = WorkspaceRepository(dir);
    final controller = WorkspaceController(repo);
    addTearDown(() async {
      controller.dispose();
      await controller.close();
    });

    await controller.reload();
    expect(
      await controller.mutate(
        (s) => s.copyWith(
          tasks: const [TodoTask(id: 'old-1', title: '原有本地任务')],
        ),
      ),
      isTrue,
    );

    final exportedPath = await controller.exportCurrentBackupToFile();
    expect(exportedPath, isNotNull);
    expect(await File(exportedPath!).exists(), isTrue);

    final imported = Workspace(
      tasks: const [TodoTask(id: 'new-1', title: '从备份恢复的任务')],
    );

    // Outdated expectedRevision must be rejected without touching current state.
    expect(
      await controller.importWorkspaceBackup(imported, expectedRevision: 0),
      isFalse,
    );
    expect(controller.state.tasks.map((t) => t.id), ['old-1']);

    // Matching revision backs up old data to workspace.import-backup.json and replaces workspace.
    expect(
      await controller.importWorkspaceBackup(
        imported,
        expectedRevision: controller.state.revision,
      ),
      isTrue,
    );
    expect(controller.state.tasks.map((t) => t.id), ['new-1']);

    final backupFile = File(
      '${dir.path}${Platform.pathSeparator}workspace.import-backup.json',
    );
    expect(await backupFile.exists(), isTrue);
    final backedUp = parseBackupImportJson(await backupFile.readAsString());
    expect(backedUp.workspace.tasks.map((t) => t.id), ['old-1']);
  });

  test('云端模式导入前先本地备份云端旧快照并携带 expectedServerRevision 提交', () async {
    final dir = await Directory.systemTemp.createTemp('echotodo-backup-cloud-');
    addTearDown(() => dir.delete(recursive: true));

    final repo = WorkspaceRepository(dir);
    var remoteRev = 2;
    var remoteWs = Workspace(
      revision: 2,
      tasks: const [TodoTask(id: 'cloud-old', title: '云端原有任务')],
    );
    Map<String, dynamic>? sentChanges;

    final cloud = CloudClient(
      storage: FileCloudSessionStorage(dir),
      transport: ({
        required method,
        required uri,
        required headers,
        body,
        required timeout,
      }) async {
        if (uri.path.endsWith('/auth/login')) {
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope({
                'accessToken': 'tok',
                'refreshToken': 'ref',
                'tokenType': 'Bearer',
                'accessExpiresAt': DateTime.now()
                    .toUtc()
                    .add(const Duration(hours: 2))
                    .toIso8601String(),
                'refreshExpiresAt': DateTime.now()
                    .toUtc()
                    .add(const Duration(days: 30))
                    .toIso8601String(),
              }),
            ),
          );
        }
        if (uri.path.endsWith('/users/me')) {
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope({'id': '99', 'username': 'clouduser', 'nickname': '云'}),
            ),
          );
        }
        if (uri.path.endsWith('/workspace')) {
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope({
                'serverRevision': remoteRev,
                'workspace': toServerWorkspaceJson(remoteWs),
                'recordVersions': {
                  'projects': <String, int>{},
                  'tasks': {for (final t in remoteWs.tasks) t.id: remoteRev},
                  'settings': 1,
                },
              }),
            ),
          );
        }
        if (uri.path.endsWith('/workspace/changes')) {
          sentChanges = jsonDecode(body!) as Map<String, dynamic>;
          remoteRev = 3;
          remoteWs = Workspace(
            revision: 3,
            tasks: const [TodoTask(id: 'restored-1', title: '云端恢复任务')],
          );
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope({
                'serverRevision': remoteRev,
                'workspace': toServerWorkspaceJson(remoteWs),
                'recordVersions': {
                  'projects': <String, int>{},
                  'tasks': {'cloud-old': 3, 'restored-1': 3},
                  'settings': 1,
                },
              }),
            ),
          );
        }
        throw StateError('unexpected $method $uri');
      },
    );

    final controller = WorkspaceController(repo, cloudClient: cloud);
    addTearDown(() async {
      controller.dispose();
      await controller.close();
    });

    await controller.reload();
    expect(
      await controller.login(username: 'clouduser', password: 'password123'),
      isTrue,
    );
    expect(controller.isCloudMode, isTrue);

    final imported = Workspace(
      tasks: const [TodoTask(id: 'restored-1', title: '云端恢复任务')],
    );
    expect(
      await controller.importWorkspaceBackup(imported, expectedRevision: 2),
      isTrue,
    );
    expect(sentChanges!['expectedServerRevision'], 2);
    expect(controller.state.tasks.map((t) => t.id), ['restored-1']);

    final cloudBackup = File(
      '${dir.path}${Platform.pathSeparator}cloud-import-backup-99.json',
    );
    expect(await cloudBackup.exists(), isTrue);
    final parsedBackup = parseBackupImportJson(await cloudBackup.readAsString());
    expect(parsedBackup.sourceKind, BackupSourceKind.cloudSnapshot);
    expect(parsedBackup.workspace.tasks.map((t) => t.id), ['cloud-old']);
  });
}
