import 'dart:convert';
import 'dart:io';
import 'package:echotodo_desktop/domain/cloud_sync.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';
import 'package:echotodo_desktop/storage/cloud_client.dart';
import 'package:echotodo_desktop/storage/session_storage.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/ui/journal_theme.dart';
import 'package:echotodo_desktop/ui/workspace_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemorySessionStorage implements CloudSessionStorage {
  @override
  String baseUrl = 'https://api.example.test/api/v1';
  CloudSession? _session;

  @override
  Future<void> load() async {}

  @override
  CloudSession? readSession() => _session;

  @override
  Future<void> writeBaseUrl(String next) async {
    baseUrl = normalizeApiBaseUrl(next);
    _session = null;
  }

  @override
  Future<void> writeSession(CloudSession? session) async {
    _session = session;
  }
}

Map<String, dynamic> _envelope(Object? data) => {
  'code': 0,
  'message': 'success',
  'data': data,
};

Map<String, dynamic> _tokensJson(
  String access,
  String refresh, {
  DateTime? accessExp,
  DateTime? refreshExp,
}) => {
  'accessToken': access,
  'refreshToken': refresh,
  'tokenType': 'Bearer',
  'accessExpiresAt':
      (accessExp ?? DateTime.now().toUtc().add(const Duration(hours: 2)))
          .toIso8601String(),
  'refreshExpiresAt':
      (refreshExp ?? DateTime.now().toUtc().add(const Duration(days: 30)))
          .toIso8601String(),
};

Map<String, dynamic> _snapshotJson(
  int rev,
  Workspace ws, {
  Map<String, int>? taskVersions,
  Map<String, int>? projectVersions,
  int settingsVersion = 1,
}) => {
  'serverRevision': rev,
  'workspace': toServerWorkspaceJson(ws),
  'recordVersions': {
    'projects':
        projectVersions ?? {for (final p in ws.projects) p.id: rev},
    'tasks': taskVersions ?? {for (final t in ws.tasks) t.id: rev},
    'settings': rev == 0 ? 0 : settingsVersion,
  },
};

void main() {
  test('buildWorkspaceChanges 仅提交变更记录，删除携带 null 且排除 reviewNotes', () {
    final t1 = const TodoTask(id: 't1', title: '保留不变');
    final t2 = const TodoTask(id: 't2', title: '将被修改');
    final t3 = const TodoTask(id: 't3', title: '将被删除');
    final t4 = const TodoTask(id: 't4', title: '新增任务');
    final current = Workspace(
      revision: 3,
      tasks: [t1, t2, t3],
      reviewNotes: const {'2026-12-17': '本地感想'},
    );
    final candidate = Workspace(
      revision: 3,
      tasks: [t1, t2.copyWith(title: '已修改'), t4],
      reviewNotes: const {'2026-12-17': '修改后的本地感想'},
    );
    final versions = const RecordVersions(
      projects: {},
      tasks: {'t1': 1, 't2': 2, 't3': 3},
      settings: 1,
    );
    final changes = buildWorkspaceChanges(current, candidate, versions);
    expect(changes.projects, isEmpty);
    expect(changes.settings, isNull);
    expect(changes.tasks.length, 3);
    final byId = {for (final c in changes.tasks) c.id: c};
    expect(byId['t2']!.expectedVersion, 2);
    expect(byId['t2']!.value!['title'], '已修改');
    expect(byId['t3']!.expectedVersion, 3);
    expect(byId['t3']!.value, isNull);
    expect(byId['t4']!.expectedVersion, 0);
    expect(byId['t4']!.value!['title'], '新增任务');
    expect(toServerWorkspaceJson(candidate).containsKey('reviewNotes'), isFalse);

    // Only reviewNotes changing must produce an empty server change set.
    final noteOnly = buildWorkspaceChanges(
      current,
      current.copyWith(reviewNotes: const {'2026-12-17': '只改一句'}),
      versions,
    );
    expect(noteOnly.isEmpty, isTrue);
  });

  test('CloudClient 并发请求串行刷新 token 且只发送一次 refresh', () async {
    final storage = _MemorySessionStorage();
    final now = DateTime.utc(2026, 12, 17, 10, 0);
    await storage.writeSession(
      CloudSession(
        id: 'sess-1',
        user: const CloudUser(id: '10', username: 'alice', nickname: 'Alice'),
        tokens: AuthTokens(
          accessToken: 'expired-access',
          refreshToken: 'refresh-v1',
          tokenType: 'Bearer',
          accessExpiresAt: now.add(const Duration(seconds: 10)).toIso8601String(),
          refreshExpiresAt: now.add(const Duration(days: 7)).toIso8601String(),
        ),
      ),
    );
    var refreshCalls = 0;
    final authHeaders = <String?>[];
    final client = CloudClient(
      storage: storage,
      clock: () => now,
      transport: ({
        required method,
        required uri,
        required headers,
        body,
        required timeout,
      }) async {
        if (uri.path.endsWith('/auth/refresh')) {
          refreshCalls++;
          final payload = jsonDecode(body!) as Map<String, dynamic>;
          expect(payload['refreshToken'], 'refresh-v1');
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope(
                _tokensJson(
                  'fresh-access',
                  'refresh-v2',
                  accessExp: now.add(const Duration(minutes: 15)),
                  refreshExp: now.add(const Duration(days: 30)),
                ),
              ),
            ),
          );
        }
        if (uri.path.endsWith('/workspace')) {
          authHeaders.add(headers['Authorization']);
          return CloudHttpResponse(
            200,
            jsonEncode(_envelope(_snapshotJson(1, Workspace.empty()))),
          );
        }
        throw StateError('unexpected $method $uri');
      },
    );

    final results = await Future.wait([
      client.getWorkspace(),
      client.getWorkspace(),
    ]);
    expect(results.length, 2);
    expect(refreshCalls, 1);
    expect(authHeaders, ['Bearer fresh-access', 'Bearer fresh-access']);
    expect(client.session!.tokens.refreshToken, 'refresh-v2');
  });

  test('双模式迁移、云端差异保存、409 冲突阻断与退出恢复游客数据', () async {
    final dir = await Directory.systemTemp.createTemp('echotodo-cloud-test-');
    addTearDown(() => dir.delete(recursive: true));

    final repo = WorkspaceRepository(dir);
    final guestTask = const TodoTask(id: 'guest-1', title: '本机游客任务');
    await repo.load();
    await repo.save(
      Workspace(
        revision: 0,
        tasks: [guestTask],
        reviewNotes: const {'2026-12-17': '游客感想'},
      ),
      0,
    );

    var remoteRev = 0;
    var remoteWs = Workspace.empty();
    var remoteTaskVersions = <String, int>{};
    var forceConflict = false;
    var changesRequestCount = 0;
    Map<String, dynamic>? lastImportBody;
    Map<String, dynamic>? lastChangesBody;

    final storage = FileCloudSessionStorage(dir);
    final cloud = CloudClient(
      storage: storage,
      transport: ({
        required method,
        required uri,
        required headers,
        body,
        required timeout,
      }) async {
        final path = uri.path;
        if (path.endsWith('/auth/login')) {
          return CloudHttpResponse(
            200,
            jsonEncode(_envelope(_tokensJson('tok-1', 'ref-1'))),
          );
        }
        if (path.endsWith('/users/me')) {
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope({'id': '42', 'username': 'hua', 'nickname': '小花'}),
            ),
          );
        }
        if (path.endsWith('/auth/logout')) {
          return const CloudHttpResponse(204, '');
        }
        if (path.endsWith('/workspace')) {
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope(
                _snapshotJson(
                  remoteRev,
                  remoteWs,
                  taskVersions: remoteTaskVersions,
                ),
              ),
            ),
          );
        }
        if (path.endsWith('/workspace/import')) {
          lastImportBody = jsonDecode(body!) as Map<String, dynamic>;
          final wsMap = lastImportBody!['workspace'] as Map<String, dynamic>;
          remoteRev = 1;
          remoteWs = Workspace(
            revision: 1,
            projects: (wsMap['projects'] as List)
                .map(TodoProject.fromJson)
                .toList(),
            tasks: (wsMap['tasks'] as List).map(TodoTask.fromJson).toList(),
            settings: WorkspaceSettings.fromJson(wsMap['settings']),
          );
          remoteTaskVersions = {for (final t in remoteWs.tasks) t.id: 1};
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope(
                _snapshotJson(
                  remoteRev,
                  remoteWs,
                  taskVersions: remoteTaskVersions,
                ),
              ),
            ),
          );
        }
        if (path.endsWith('/workspace/changes')) {
          changesRequestCount++;
          if (forceConflict) {
            return CloudHttpResponse(
              409,
              jsonEncode({'code': 409, 'message': 'conflict'}),
            );
          }
          lastChangesBody = jsonDecode(body!) as Map<String, dynamic>;
          final tasks = [...remoteWs.tasks];
          for (final raw in (lastChangesBody!['tasks'] as List)) {
            final change = raw as Map<String, dynamic>;
            final id = change['id'] as String;
            final val = change['value'];
            tasks.removeWhere((t) => t.id == id);
            if (val != null) tasks.add(TodoTask.fromJson(val));
            remoteTaskVersions[id] = (remoteTaskVersions[id] ?? 0) + 1;
          }
          remoteRev++;
          remoteWs = remoteWs.copyWith(revision: remoteRev, tasks: tasks);
          return CloudHttpResponse(
            200,
            jsonEncode(
              _envelope(
                _snapshotJson(
                  remoteRev,
                  remoteWs,
                  taskVersions: remoteTaskVersions,
                ),
              ),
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
    expect(controller.syncMode, WorkspaceSyncMode.local);
    expect(controller.state.tasks.map((t) => t.title), ['本机游客任务']);

    // 1. Login to empty cloud with local data -> enters migration mode.
    expect(await controller.login(username: 'hua', password: 'password123'), isTrue);
    expect(controller.syncMode, WorkspaceSyncMode.migration);
    expect(controller.pendingMigration, isNotNull);

    // Ordinary edits are blocked before migration completes.
    expect(
      await controller.mutate(
        (s) => s.copyWith(tasks: [...s.tasks, const TodoTask(id: 'x', title: '阻止写入')]),
      ),
      isFalse,
    );

    // 2. Confirm migration: creates backup file and imports without reviewNotes.
    expect(await controller.migrateLocalToCloud(), isTrue);
    expect(controller.syncMode, WorkspaceSyncMode.cloud);
    expect(
      await File('${dir.path}${Platform.pathSeparator}workspace.migration-backup.json').exists(),
      isTrue,
    );
    expect(
      (lastImportBody!['workspace'] as Map<String, dynamic>).containsKey('reviewNotes'),
      isFalse,
    );

    // 3. Cloud edit submits /workspace/changes and leaves guest workspace.json untouched.
    final cloudTask = const TodoTask(id: 'cloud-2', title: '云端新建任务');
    expect(
      await controller.mutate((s) => s.copyWith(tasks: [...s.tasks, cloudTask])),
      isTrue,
    );
    expect(changesRequestCount, 1);
    expect((lastChangesBody!['tasks'] as List).length, 1);
    expect(controller.state.tasks.length, 2);

    // Review note edit stays local and does not call /workspace/changes.
    expect(
      await controller.mutate(
        (s) => s.copyWith(reviewNotes: const {'2026-12-17': '仅存本机的云端账号感想'}),
      ),
      isTrue,
    );
    expect(changesRequestCount, 1);
    expect(controller.state.reviewNotes['2026-12-17'], '仅存本机的云端账号感想');

    // 4. 409 conflict blocks writes and pauses background sync until reload.
    forceConflict = true;
    expect(
      await controller.mutate(
        (s) => s.copyWith(
          tasks: s.tasks
              .map((t) => t.id == 'cloud-2' ? t.copyWith(title: '冲突修改') : t)
              .toList(),
        ),
      ),
      isFalse,
    );
    expect(controller.hasConflict, isTrue);
    expect(controller.state.task('cloud-2')!.title, '云端新建任务');

    forceConflict = false;
    await controller.reload();
    expect(controller.hasConflict, isFalse);

    // 5. Logout restores untouched guest workspace.
    await controller.logout();
    expect(controller.syncMode, WorkspaceSyncMode.local);
    expect(controller.isLoggedIn, isFalse);
    expect(controller.state.tasks.map((t) => t.id), ['guest-1']);
  });

  testWidgets('侧栏打开账号弹窗并完成登录与迁移交互', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    late Directory dir;
    late WorkspaceController controller;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('echotodo-cloud-ui-');
      final repo = WorkspaceRepository(dir);
      await repo.load();
      await repo.save(
        Workspace(tasks: const [TodoTask(id: 'local-1', title: '待迁移任务')]),
        0,
      );

      var remoteRev = 0;
      var remoteWs = Workspace.empty();
      final cloud = CloudClient(
        storage: _MemorySessionStorage(),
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
              jsonEncode(_envelope(_tokensJson('a1', 'r1'))),
            );
          }
          if (uri.path.endsWith('/users/me')) {
            return CloudHttpResponse(
              200,
              jsonEncode(
                _envelope({'id': '7', 'username': 'demo', 'nickname': '演示'}),
              ),
            );
          }
          if (uri.path.endsWith('/workspace')) {
            return CloudHttpResponse(
              200,
              jsonEncode(_envelope(_snapshotJson(remoteRev, remoteWs))),
            );
          }
          if (uri.path.endsWith('/workspace/import')) {
            final parsed = jsonDecode(body!) as Map<String, dynamic>;
            final wsMap = parsed['workspace'] as Map<String, dynamic>;
            remoteRev = 1;
            remoteWs = Workspace(
              revision: 1,
              projects: (wsMap['projects'] as List)
                  .map(TodoProject.fromJson)
                  .toList(),
              tasks: (wsMap['tasks'] as List).map(TodoTask.fromJson).toList(),
              settings: WorkspaceSettings.fromJson(wsMap['settings']),
            );
            return CloudHttpResponse(
              200,
              jsonEncode(_envelope(_snapshotJson(remoteRev, remoteWs))),
            );
          }
          throw StateError('unexpected $method $uri');
        },
      );

      controller = WorkspaceController(repo, cloudClient: cloud);
      await controller.reload();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: Journal.theme,
        home: WorkspacePage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('回响 · 本地版'), findsOneWidget);
    await tester.tap(find.byKey(const Key('account-entry')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('cloud-username')), 'demo');
    await tester.enterText(find.byKey(const Key('cloud-password')), '12345678');
    await tester.runAsync(() async {
      await controller.login(username: 'demo', password: '12345678');
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cloud-migration-card')), findsOneWidget);
    await tester.runAsync(() async {
      await controller.migrateLocalToCloud();
    });
    await tester.pumpAndSettle();

    expect(controller.isCloudMode, isTrue);
    expect(find.text('云端 · 演示'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      controller.dispose();
      await controller.close();
      await dir.delete(recursive: true);
    });
  });
}
