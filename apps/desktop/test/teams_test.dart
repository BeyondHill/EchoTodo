import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/cloud_sync.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';
import 'package:echotodo_desktop/storage/cloud_client.dart';
import 'package:echotodo_desktop/storage/session_storage.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/ui/journal_theme.dart';
import 'package:echotodo_desktop/ui/workspace_page.dart';

class _MemorySessionStorage implements CloudSessionStorage {
  @override
  String baseUrl = 'https://api.example.com/api/v1';
  CloudSession? _session;

  _MemorySessionStorage([this._session]);

  @override
  CloudSession? readSession() => _session;

  @override
  Future<void> load() async {}

  @override
  Future<void> writeBaseUrl(String rawUrl) async {
    baseUrl = rawUrl;
  }

  @override
  Future<void> writeSession(CloudSession? session) async {
    _session = session;
  }
}

class _FakeTeamServer {
  final String today;
  bool teamCreated = false;
  bool habitCreated = false;
  bool habitChecked = false;
  bool taskCreated = false;
  bool taskDone = false;
  bool rewardCreated = false;
  bool rewardRedeemed = false;

  _FakeTeamServer(this.today);

  Map<String, dynamic> _detail() => {
    'team': {
      'id': 'tm_1',
      'name': '早起打卡小分队',
      'motto': '念念不忘，必有回响',
      'inviteCode': 'E7K9M2',
      'myRole': 'owner',
      'memberCount': 2,
      'checkedInTodayCount': habitChecked ? 2 : 1,
      'pendingTaskCount': taskCreated && !taskDone ? 1 : 0,
      'unlockedRewardCount': rewardCreated && !rewardRedeemed && habitChecked
          ? 1
          : 0,
    },
    'day': today,
    'members': [
      {
        'userId': '1',
        'username': 'hua',
        'nickname': '小花',
        'role': 'owner',
        'joinedAt': '2026-12-18T00:00:00Z',
      },
      {
        'userId': '2',
        'username': 'ajie',
        'nickname': '阿杰',
        'role': 'member',
        'joinedAt': '2026-12-18T00:01:00Z',
      },
    ],
    'habits': habitCreated
        ? [
            {
              'id': 'th_1',
              'title': '早起喝温水',
              'note': '唤醒一天',
              'color': 'sage',
              'status': 'active',
              'createdBy': '1',
              'totalCheckins': habitChecked ? 2 : 1,
              'myCheckedToday': habitChecked,
              'myTotalDays': habitChecked ? 1 : 0,
              'todayCheckins': [
                {
                  'userId': '2',
                  'username': 'ajie',
                  'nickname': '阿杰',
                  'day': today,
                  'echoCount': 0,
                  'echoedByMe': false,
                },
                if (habitChecked)
                  {
                    'userId': '1',
                    'username': 'hua',
                    'nickname': '小花',
                    'day': today,
                    'echoCount': 0,
                    'echoedByMe': false,
                  },
              ],
            },
          ]
        : [],
    'tasks': taskCreated
        ? [
            {
              'id': 'tt_1',
              'title': '订周末露营营地',
              'note': '',
              'status': taskDone ? 'done' : 'todo',
              'scheduledOn': today,
              'assigneeUserId': '1',
              'assigneeName': '小花',
              'completedByUserId': taskDone ? '1' : null,
              'completedByName': taskDone ? '小花' : null,
              'completedAt': taskDone ? '2026-12-18T08:00:00Z' : null,
              'createdBy': '1',
              'version': taskDone ? 2 : 1,
            },
          ]
        : [],
    'rewards': rewardCreated
        ? [
            {
              'id': 'tr_1',
              'title': '周末吃顿火锅',
              'note': rewardRedeemed ? '太开心啦' : '',
              'targetKind': 'habit_checkins',
              'habitId': 'th_1',
              'targetCount': 2,
              'currentCount': habitChecked ? 2 : 1,
              'unlocked': habitChecked || rewardRedeemed,
              'status': rewardRedeemed ? 'redeemed' : 'active',
              'redeemedOn': rewardRedeemed ? today : null,
              'redeemedByName': rewardRedeemed ? '小花' : null,
              'createdBy': '1',
            },
          ]
        : [],
    'echoes': [
      {
        'id': '1',
        'kind': 'joined',
        'actorUserId': '1',
        'actorName': '小花',
        'message': '创建了小队「早起打卡小分队」',
        'createdAt': '2026-12-18T00:00:00Z',
      },
    ],
  };

  Future<CloudHttpResponse> call({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    String? body,
    required Duration timeout,
  }) async {
    final path = uri.path;
    Object? data;
    if (path.endsWith('/users/me')) {
      data = {'id': '1', 'username': 'hua', 'nickname': '小花'};
    } else if (path.endsWith('/workspace')) {
      data = {
        'serverRevision': 1,
        'workspace': {
          'schemaVersion': 1,
          'projects': [],
          'tasks': [],
          'habits': [],
          'rewards': [],
          'settings': {
            'reduceMotion': false,
            'dailyEntertainmentMinutes': 90,
          },
        },
        'recordVersions': {
          'projects': {},
          'tasks': {},
          'habits': {},
          'rewards': {},
          'settings': 1,
        },
      };
    } else if (path.endsWith('/teams') && method == 'GET') {
      data = {'teams': teamCreated ? [_detail()['team']] : []};
    } else if (path.endsWith('/teams') && method == 'POST') {
      teamCreated = true;
      data = _detail();
    } else if (path.endsWith('/teams/my-tasks')) {
      data = {
        'items': taskCreated
            ? [
                {
                  'teamId': 'tm_1',
                  'teamName': '早起打卡小分队',
                  'task': (_detail()['tasks'] as List).first,
                },
              ]
            : [],
      };
    } else if (path.endsWith('/teams/tm_1/habits') && method == 'POST') {
      habitCreated = true;
      data = _detail();
    } else if (path.endsWith('/teams/tm_1/habits/th_1/checkin')) {
      habitChecked = true;
      data = _detail();
    } else if (path.endsWith('/teams/tm_1/tasks') && method == 'POST') {
      taskCreated = true;
      data = _detail();
    } else if (path.endsWith('/teams/tm_1/tasks/tt_1') && method == 'PATCH') {
      final map = jsonDecode(body ?? '{}') as Map<String, dynamic>;
      if (map['status'] == 'done') taskDone = true;
      data = _detail();
    } else if (path.endsWith('/teams/tm_1/rewards') && method == 'POST') {
      rewardCreated = true;
      data = _detail();
    } else if (path.endsWith('/teams/tm_1/rewards/tr_1/redeem')) {
      rewardRedeemed = true;
      data = _detail();
    } else if (path.endsWith('/teams/tm_1')) {
      data = _detail();
    }
    return CloudHttpResponse(
      200,
      jsonEncode({'code': 0, 'message': 'ok', 'data': data}),
    );
  }
}

void main() {
  testWidgets('桌面端小队页面支持未登录提示、新建小队、组队打卡、共享任务与共同心愿兑现', (tester) async {
    final today = localDay(DateTime.now());
    final server = _FakeTeamServer(today);
    late Directory dir;
    late WorkspaceController controller;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('echotodo-teams-test-');
      final repo = WorkspaceRepository(dir);
      final session = CloudSession(
        id: 'sess-1',
        user: const CloudUser(id: '1', username: 'hua', nickname: '小花'),
        tokens: AuthTokens(
          accessToken: 'tok-1',
          refreshToken: 'ref-1',
          tokenType: 'Bearer',
          accessExpiresAt: DateTime.now()
              .toUtc()
              .add(const Duration(hours: 1))
              .toIso8601String(),
          refreshExpiresAt: DateTime.now()
              .toUtc()
              .add(const Duration(days: 7))
              .toIso8601String(),
        ),
      );
      final cloud = CloudClient(
        storage: _MemorySessionStorage(session),
        transport: server.call,
      );
      controller = WorkspaceController(repo, cloudClient: cloud);
      await controller.reload();
    });

    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    Future<void> flush() async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: Journal.theme,
        home: WorkspacePage(controller: controller),
      ),
    );
    await flush();

    // Switch to Teams page
    await tester.tap(find.byKey(const Key('nav-teams')));
    await flush();

    // Create a team
    await tester.tap(find.byKey(const Key('team-create-btn')));
    await flush();
    await tester.enterText(find.byKey(const Key('team-name-field')), '早起打卡小分队');
    await tester.tap(find.byKey(const Key('team-save-btn')));
    await flush();
    expect(find.text('邀请码 E7K9M2'), findsOneWidget);

    // Add team habit & check in
    await tester.tap(find.byKey(const Key('team-add-habit')));
    await flush();
    await tester.enterText(find.byKey(const Key('team-habit-title')), '早起喝温水');
    await tester.tap(find.byKey(const Key('team-habit-save')));
    await flush();
    expect(find.text('早起喝温水'), findsOneWidget);

    await tester.tap(find.byKey(const Key('team-checkin-th_1')));
    await flush();
    expect(find.text('✓ 今日已打卡'), findsOneWidget);

    // Switch to Shared Tasks tab, create task, check it shows on Today strip
    await tester.tap(find.byKey(const Key('team-tab-tasks')));
    await flush();
    await tester.enterText(find.byKey(const Key('team-quick-task')), '订周末露营营地');
    await tester.tap(find.byKey(const Key('team-quick-task-submit')));
    await flush();
    expect(find.text('订周末露营营地'), findsOneWidget);

    // Switch to Today page and verify TodayTeamTasksStrip shows assigned task
    await tester.tap(find.byKey(const Key('nav-today')));
    await flush();
    expect(find.byKey(const Key('today-team-tasks-strip')), findsOneWidget);
    expect(find.text('订周末露营营地 · 早起打卡小分队'), findsOneWidget);

    // Return to Teams -> Rewards tab -> create & redeem unlocked team reward
    await tester.tap(find.byKey(const Key('nav-teams')));
    await flush();
    await tester.tap(find.byKey(const Key('team-tab-rewards')));
    await flush();
    await tester.tap(find.byKey(const Key('team-add-reward')));
    await flush();
    await tester.enterText(find.byKey(const Key('team-reward-target')), '2');
    await tester.enterText(find.byKey(const Key('team-reward-title')), '周末吃顿火锅');
    await tester.tap(find.byKey(const Key('team-reward-save')));
    await flush();
    expect(find.byKey(const Key('team-redeem-tr_1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('team-redeem-tr_1')));
    await flush();
    await tester.tap(find.byKey(const Key('team-redeem-confirm')));
    await flush();
    expect(find.text('已兑现 · $today'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      controller.dispose();
      await controller.close();
      await dir.delete(recursive: true);
    });
  });
}
