import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/cloud_sync.dart';
import 'package:echotodo_desktop/domain/hall.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';
import 'package:echotodo_desktop/storage/cloud_client.dart';
import 'package:echotodo_desktop/storage/session_storage.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/ui/journal_theme.dart';
import 'package:echotodo_desktop/ui/workspace_page.dart';

class _MemSessionStorage implements CloudSessionStorage {
  CloudSession? _session;
  @override
  String get baseUrl => 'https://example.test/api/v1';
  @override
  Future<void> load() async {}
  @override
  CloudSession? readSession() => _session;
  @override
  Future<void> writeSession(CloudSession? session) async {
    _session = session;
  }

  @override
  Future<void> writeBaseUrl(String nextBaseUrl) async {}
}

void main() {
  test('打卡大厅领域辅助函数正确解析分类与容量', () {
    expect(hallCategories.length, 6);
    expect(hallCategoryLabels['morning'], '早起');
    expect(hallDisplayName('小回响', 'echo'), '小回响');
    expect(hallDisplayName('', 'echo'), '@echo');
    expect(hallCapacityText(3, 50), '3 / 50 人');
    expect(hallCapacityText(3, 0), '3 人参与');
    final full = PublicHabitSummary.fromJson({
      'id': 'h1',
      'title': '早起',
      'memberCount': 50,
      'maxMembers': 50,
      'joined': false,
    });
    expect(full.isFull, isTrue);
  });

  testWidgets('桌面端打卡大厅支持浏览、一键加入并联动今天页快捷打卡', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;

    final today = localDay(DateTime.now());
    var joined = false;
    var checked = false;

    Map<String, dynamic> summaryJson() => {
      'id': 'hall-1',
      'title': '每日早起喝温水',
      'note': '温和唤醒新一天',
      'category': 'morning',
      'color': 'amber',
      'visibility': 'public',
      'maxMembers': 50,
      'ownerUserId': 1,
      'ownerUsername': 'alice',
      'ownerNickname': '小早',
      'memberCount': joined ? 2 : 1,
      'checkedInTodayCount': checked ? 1 : 0,
      'totalCheckins': checked ? 1 : 0,
      'joined': joined,
      'myRole': joined ? 'member' : '',
      'checkedInToday': checked,
      'myTotalDays': checked ? 1 : 0,
    };

    Future<CloudHttpResponse> transport({
      required String method,
      required Uri uri,
      required Map<String, String> headers,
      String? body,
      required Duration timeout,
    }) async {
      final path = uri.path;
      if (path.endsWith('/users/me')) {
        return CloudHttpResponse(
          200,
          jsonEncode({
            'code': 0,
            'message': 'ok',
            'data': {'id': '2', 'username': 'bob', 'nickname': '阿博'},
          }),
        );
      }
      if (path.endsWith('/workspace')) {
        return CloudHttpResponse(
          200,
          jsonEncode({
            'code': 0,
            'message': 'ok',
            'data': {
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
            },
          }),
        );
      }
      if (path.endsWith('/teams/my-tasks')) {
        return CloudHttpResponse(
          200,
          jsonEncode({'code': 0, 'message': 'ok', 'data': {'items': []}}),
        );
      }
      if (path.endsWith('/habit-hall/mine')) {
        return CloudHttpResponse(
          200,
          jsonEncode({
            'code': 0,
            'message': 'ok',
            'data': {'items': joined ? [summaryJson()] : []},
          }),
        );
      }
      if (path.endsWith('/habit-hall/hall-1/join') && method == 'POST') {
        joined = true;
        return CloudHttpResponse(
          200,
          jsonEncode({
            'code': 0,
            'message': 'ok',
            'data': {
              'habit': summaryJson(),
              'day': today,
              'todayParticipants': [],
              'myRecentCheckins': [],
            },
          }),
        );
      }
      if (path.endsWith('/habit-hall/hall-1/checkin') && method == 'POST') {
        checked = true;
        return CloudHttpResponse(
          200,
          jsonEncode({
            'code': 0,
            'message': 'ok',
            'data': {
              'habit': summaryJson(),
              'day': today,
              'todayParticipants': [],
              'myRecentCheckins': [today],
            },
          }),
        );
      }
      if (path.endsWith('/habit-hall')) {
        return CloudHttpResponse(
          200,
          jsonEncode({
            'code': 0,
            'message': 'ok',
            'data': {'items': [summaryJson()]},
          }),
        );
      }
      return CloudHttpResponse(
        404,
        jsonEncode({'code': 404, 'message': 'not found'}),
      );
    }

    late Directory dir;
    late WorkspaceController controller;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('hall_desktop_test_');
      final sessionStorage = _MemSessionStorage();
      await sessionStorage.writeSession(
        CloudSession(
          id: 'sess-1',
          user: const CloudUser(id: '2', username: 'bob', nickname: '阿博'),
          tokens: AuthTokens(
            accessToken: 'tok-access',
            tokenType: 'Bearer',
            accessExpiresAt: DateTime.now()
                .toUtc()
                .add(const Duration(hours: 1))
                .toIso8601String(),
            refreshToken: 'tok-refresh',
            refreshExpiresAt: DateTime.now()
                .toUtc()
                .add(const Duration(days: 7))
                .toIso8601String(),
          ),
        ),
      );
      final cloud = CloudClient(storage: sessionStorage, transport: transport);
      controller = WorkspaceController(
        WorkspaceRepository(dir),
        cloudClient: cloud,
      );
      await controller.reload();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: Journal.theme,
        home: WorkspacePage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> flush() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
    }

    // Navigate to Habits page and switch to 打卡大厅
    await tester.tap(find.byKey(const Key('nav-habits')));
    await flush();
    await tester.tap(find.text('打卡大厅'));
    await flush();

    expect(find.text('每日早起喝温水'), findsOneWidget);
    await tester.tap(find.byKey(const Key('hall-join-hall-1')));
    await flush();
    expect(joined, isTrue);

    await tester.tap(find.byKey(const Key('hall-checkin-hall-1')));
    await flush();
    expect(checked, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.runAsync(() async {
      controller.dispose();
      await controller.close();
      await dir.delete(recursive: true);
    });
  });
}
