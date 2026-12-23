import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../domain/cloud_sync.dart';
import '../domain/focus.dart';
import '../domain/hall.dart';
import '../domain/journal.dart';
import '../domain/models.dart';
import '../domain/teams.dart';
import 'session_storage.dart';

class CloudHttpResponse {
  final int statusCode;
  final String body;
  const CloudHttpResponse(this.statusCode, this.body);
}

typedef CloudTransport = Future<CloudHttpResponse> Function({
  required String method,
  required Uri uri,
  required Map<String, String> headers,
  String? body,
  required Duration timeout,
});

Future<CloudHttpResponse> dartIoTransport({
  required String method,
  required Uri uri,
  required Map<String, String> headers,
  String? body,
  required Duration timeout,
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.openUrl(method, uri).timeout(timeout);
    headers.forEach(request.headers.set);
    if (body != null) {
      final bytes = utf8.encode(body);
      request.headers.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close().timeout(timeout);
    final text = await utf8.decoder.bind(response).join().timeout(timeout);
    return CloudHttpResponse(response.statusCode, text);
  } finally {
    client.close(force: true);
  }
}

class CloudClient {
  final CloudSessionStorage storage;
  final CloudTransport transport;
  final DateTime Function() clock;
  final void Function(CloudSession?)? onSession;
  final Duration timeout;
  Future<void> _chain = Future.value();
  final Set<String> _invalidSessions = {};

  CloudClient({
    required this.storage,
    this.transport = dartIoTransport,
    DateTime Function()? clock,
    this.onSession,
    this.timeout = const Duration(seconds: 12),
  }) : clock = clock ?? DateTime.now;

  String get baseUrl => storage.baseUrl;

  CloudSession? get session {
    final current = storage.readSession();
    return current != null && !_invalidSessions.contains(current.id)
        ? current
        : null;
  }

  Future<T> _serial<T>(Future<T> Function() work) {
    final operation = _chain.then((_) => work());
    _chain = operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }

  bool _currentIs(CloudSession expected) =>
      storage.readSession()?.id == expected.id;

  ApiException _accountChanged() =>
      const ApiException(401, '登录账号已发生变化，请重新操作；没有覆盖新会话');

  Future<void> _persist(CloudSession? next) async {
    await storage.writeSession(next);
    onSession?.call(next);
  }

  Future<bool> _invalidate(CloudSession current) async {
    if (!_currentIs(current)) return false;
    _invalidSessions.add(current.id);
    await _persist(null);
    return true;
  }

  Future<Object?> _raw(
    String path, {
    String method = 'GET',
    Object? body,
    String? accessToken,
  }) async {
    final uri = Uri.parse('${storage.baseUrl}$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json; charset=utf-8',
      if (accessToken != null) 'Authorization': 'Bearer $accessToken',
    };
    CloudHttpResponse response;
    try {
      response = await transport(
        method: method,
        uri: uri,
        headers: headers,
        body: body == null ? null : jsonEncode(body),
        timeout: timeout,
      );
    } catch (_) {
      throw const ApiException(0, '无法连接服务端或请求超时，请检查网络后重试；本地数据未改变');
    }
    if (response.statusCode == 204) return null;
    Map<String, dynamic> envelope;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('not an object');
      }
      envelope = decoded;
    } catch (_) {
      throw ApiException(response.statusCode, '服务端响应无法读取，请稍后重试');
    }
    final ok = response.statusCode >= 200 && response.statusCode < 300;
    if (!ok || envelope['code'] != 0) {
      final serverMessage =
          envelope['message'] is String && (envelope['message'] as String).isNotEmpty
          ? envelope['message'] as String
          : null;
      final conflictMessage = path == '/auth/register'
          ? '用户名已被使用，请换一个用户名，或切换到登录'
          : (path.startsWith('/teams') || path.startsWith('/habit-hall')) &&
                serverMessage != null
          ? serverMessage
          : '云端已有更新，请重新查看云端版本并核对后操作；没有自动覆盖';
      final message = response.statusCode == 409
          ? conflictMessage
          : response.statusCode == 401
          ? '登录已失效，请重新登录'
          : response.statusCode == 429
          ? '操作过于频繁，请稍后再试'
          : (serverMessage ?? '服务端操作失败');
      final details = envelope['details'];
      final fields = details is List
          ? details
                .whereType<Map<String, dynamic>>()
                .map((d) => d['field'])
                .whereType<String>()
                .join('、')
          : '';
      throw ApiException(
        response.statusCode,
        fields.isEmpty ? message : '$message（$fields）',
      );
    }
    return envelope['data'];
  }

  Future<CloudSession> _renew(CloudSession current) async {
    if (!_currentIs(current)) throw _accountChanged();
    try {
      final refreshExpires = DateTime.parse(current.tokens.refreshExpiresAt);
      if (!refreshExpires.isAfter(clock().toUtc())) {
        throw const FormatException('会话已过期');
      }
      final tokens = AuthTokens.fromJson(
        await _raw(
          '/auth/refresh',
          method: 'POST',
          body: {'refreshToken': current.tokens.refreshToken},
        ),
      );
      if (!_currentIs(current)) throw _accountChanged();
      final updated = current.copyWith(tokens: tokens);
      await _persist(updated);
      return updated;
    } catch (error) {
      if (error is ApiException &&
          error.status == 401 &&
          !_currentIs(current)) {
        rethrow;
      }
      // A lost refresh response may have already rotated the server family; never replay it.
      await _invalidate(current);
      throw const ApiException(401, '会话续期未完成，请重新登录；本地数据未改变');
    }
  }

  Future<T> _authenticated<T>(
    Future<T> Function(CloudSession) work, {
    String? expectedSessionId,
  }) {
    final expected = expectedSessionId ?? session?.id;
    return _serial(() async {
      final current = session;
      if (current == null) throw const ApiException(401, '请先登录账号');
      if (current.id != expected) {
        onSession?.call(current);
        throw const ApiException(401, '登录账号已发生变化，请重新操作');
      }
      onSession?.call(current);
      return work(current);
    });
  }

  Future<Object?> _send(
    CloudSession current,
    String path, {
    String method = 'GET',
    Object? body,
  }) async {
    var active = current;
    var refreshed = false;
    final expires = DateTime.parse(active.tokens.accessExpiresAt);
    if (!expires.isAfter(clock().toUtc().add(const Duration(seconds: 30)))) {
      active = await _renew(active);
      refreshed = true;
    }
    try {
      final result = await _raw(
        path,
        method: method,
        body: body,
        accessToken: active.tokens.accessToken,
      );
      if (!_currentIs(active)) throw _accountChanged();
      return result;
    } on ApiException catch (error) {
      if (error.status != 401) rethrow;
      if (!refreshed) {
        active = await _renew(active);
        try {
          final result = await _raw(
            path,
            method: method,
            body: body,
            accessToken: active.tokens.accessToken,
          );
          if (!_currentIs(active)) throw _accountChanged();
          return result;
        } on ApiException catch (retryError) {
          if (retryError.status == 401) await _invalidate(active);
          rethrow;
        }
      }
      await _invalidate(active);
      rethrow;
    }
  }

  Future<void> setBaseUrl(String rawUrl) => _serial(() async {
    final previous = session;
    if (previous != null) _invalidSessions.add(previous.id);
    await storage.writeBaseUrl(rawUrl);
    onSession?.call(null);
  });

  Future<void> register({
    required String username,
    required String password,
    required String nickname,
  }) async {
    await _raw(
      '/auth/register',
      method: 'POST',
      body: {
        'username': username,
        'password': password,
        'nickname': nickname,
      },
    );
  }

  Future<CloudSession> login({
    required String username,
    required String password,
  }) => _serial(() async {
    final tokens = AuthTokens.fromJson(
      await _raw(
        '/auth/login',
        method: 'POST',
        body: {'username': username, 'password': password},
      ),
    );
    final user = CloudUser.fromJson(
      await _raw('/users/me', method: 'GET', accessToken: tokens.accessToken),
    );
    final next = CloudSession(id: newId(), user: user, tokens: tokens);
    await _persist(next);
    return next;
  });

  Future<CloudSession?> restore() async {
    final current = session;
    onSession?.call(current);
    if (current == null) return null;
    return _authenticated((s) async {
      final user = CloudUser.fromJson(await _send(s, '/users/me'));
      final latest = session;
      if (latest == null || latest.id != s.id) throw _accountChanged();
      final updated = latest.copyWith(user: user);
      await _persist(updated);
      return updated;
    }, expectedSessionId: current.id);
  }

  Future<void> logout({String? expectedSessionId}) => _authenticated((s) async {
    try {
      await _send(s, '/auth/logout', method: 'POST');
    } finally {
      await _invalidate(s);
    }
  }, expectedSessionId: expectedSessionId);

  Future<ServerSnapshot> getWorkspace({String? expectedSessionId}) =>
      _authenticated(
        (s) async => ServerSnapshot.fromJson(await _send(s, '/workspace')),
        expectedSessionId: expectedSessionId,
      );

  Future<ServerSnapshot> importWorkspace(
    Workspace workspace, {
    int expectedServerRevision = 0,
    String? expectedSessionId,
  }) => _authenticated((s) async {
    if (expectedServerRevision != 0) {
      throw const FormatException('整体导入仅用于首次初始化，云端版本必须为 0');
    }
    return ServerSnapshot.fromJson(
      await _send(
        s,
        '/workspace/import',
        method: 'POST',
        body: {
          'expectedServerRevision': 0,
          'workspace': toServerWorkspaceJson(workspace),
        },
      ),
    );
  }, expectedSessionId: expectedSessionId);

  Future<ServerSnapshot> applyWorkspaceChanges(
    WorkspaceChanges changes, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => ServerSnapshot.fromJson(
      await _send(
        s,
        '/workspace/changes',
        method: 'POST',
        body: changes.toJson(),
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  // ---- Teams API ----

  Future<List<TeamSummary>> listTeams(
    String day, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    final data = await _send(s, '/teams?day=${Uri.encodeQueryComponent(day)}');
    if (data is! Map<String, dynamic> || data['teams'] is! List) {
      return const [];
    }
    return (data['teams'] as List).map(TeamSummary.fromJson).toList();
  }, expectedSessionId: expectedSessionId);

  Future<List<MyTeamTaskItem>> listMyTeamTasks(
    String day, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    final data = await _send(
      s,
      '/teams/my-tasks?day=${Uri.encodeQueryComponent(day)}',
    );
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      return const [];
    }
    return (data['items'] as List).map(MyTeamTaskItem.fromJson).toList();
  }, expectedSessionId: expectedSessionId);

  Future<List<MyTeamProjectItem>> listMyTeamProjects(
    String day, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    final data = await _send(
      s,
      '/teams/my-projects?day=${Uri.encodeQueryComponent(day)}',
    );
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      return const [];
    }
    return (data['items'] as List).map(MyTeamProjectItem.fromJson).toList();
  }, expectedSessionId: expectedSessionId);

  Future<TeamDetail> getTeamDetail(
    String teamId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}?day=${Uri.encodeQueryComponent(day)}',
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> createTeam({
    required String name,
    String motto = '',
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams',
        method: 'POST',
        body: {'name': name, 'motto': motto, 'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> joinTeam({
    required String inviteCode,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/join',
        method: 'POST',
        body: {'inviteCode': inviteCode, 'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> updateTeam(
    String teamId, {
    required String name,
    required String motto,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}',
        method: 'PATCH',
        body: {'name': name, 'motto': motto, 'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> rotateTeamInviteCode(
    String teamId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/invite-code',
        method: 'POST',
        body: {'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<void> leaveTeam(String teamId, {String? expectedSessionId}) =>
      _authenticated((s) async {
        await _send(
          s,
          '/teams/${Uri.encodeComponent(teamId)}/leave',
          method: 'POST',
        );
      }, expectedSessionId: expectedSessionId);

  Future<void> deleteTeam(String teamId, {String? expectedSessionId}) =>
      _authenticated((s) async {
        await _send(
          s,
          '/teams/${Uri.encodeComponent(teamId)}',
          method: 'DELETE',
        );
      }, expectedSessionId: expectedSessionId);

  Future<TeamDetail> removeTeamMember(
    String teamId,
    String userId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/members/${Uri.encodeComponent(userId)}?day=${Uri.encodeQueryComponent(day)}',
        method: 'DELETE',
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> createTeamHabit(
    String teamId, {
    required String title,
    String note = '',
    String color = 'ocean',
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/habits',
        method: 'POST',
        body: {'title': title, 'note': note, 'color': color, 'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> deleteTeamHabit(
    String teamId,
    String habitId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/habits/${Uri.encodeComponent(habitId)}?day=${Uri.encodeQueryComponent(day)}',
        method: 'DELETE',
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> checkInTeamHabit(
    String teamId,
    String habitId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/habits/${Uri.encodeComponent(habitId)}/checkin',
        method: 'POST',
        body: {'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> echoTeamHabitCheckin(
    String teamId,
    String habitId, {
    required String targetUserId,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/habits/${Uri.encodeComponent(habitId)}/echo',
        method: 'POST',
        body: {'targetUserId': targetUserId, 'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> createTeamProject(
    String teamId, {
    required String title,
    String description = '',
    String color = 'ocean',
    String? startOn,
    String? dueOn,
    String notes = '',
    List<Map<String, dynamic>> initialTasks = const [],
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/projects',
        method: 'POST',
        body: {
          'title': title,
          'description': description,
          'color': color,
          if (startOn != null && startOn.isNotEmpty) 'startOn': startOn,
          if (dueOn != null && dueOn.isNotEmpty) 'dueOn': dueOn,
          'notes': notes,
          if (initialTasks.isNotEmpty) 'initialTasks': initialTasks,
          'day': day,
        },
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> updateTeamProject(
    String teamId,
    String projectId, {
    String? title,
    String? description,
    String? color,
    String? status,
    String? startOn,
    bool clearStartOn = false,
    String? dueOn,
    bool clearDueOn = false,
    String? notes,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/projects/${Uri.encodeComponent(projectId)}',
        method: 'PATCH',
        body: {
          if (title != null) 'title': title,
          if (description != null) 'description': description,
          if (color != null) 'color': color,
          if (status != null) 'status': status,
          if (startOn != null) 'startOn': startOn,
          if (clearStartOn) 'clearStartOn': true,
          if (dueOn != null) 'dueOn': dueOn,
          if (clearDueOn) 'clearDueOn': true,
          if (notes != null) 'notes': notes,
          'day': day,
        },
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> deleteTeamProject(
    String teamId,
    String projectId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/projects/${Uri.encodeComponent(projectId)}?day=${Uri.encodeQueryComponent(day)}',
        method: 'DELETE',
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> createTeamTask(
    String teamId, {
    String? projectId,
    required String title,
    String note = '',
    String stageTitle = '',
    String? scheduledOn,
    String? dueOn,
    bool assignToMe = false,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/tasks',
        method: 'POST',
        body: {
          if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
          'title': title,
          'note': note,
          if (stageTitle.isNotEmpty) 'stageTitle': stageTitle,
          if (scheduledOn != null && scheduledOn.isNotEmpty)
            'scheduledOn': scheduledOn,
          if (dueOn != null && dueOn.isNotEmpty) 'dueOn': dueOn,
          'assignToMe': assignToMe,
          'day': day,
        },
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> updateTeamTask(
    String teamId,
    String taskId, {
    String? projectId,
    bool clearProjectId = false,
    String? title,
    String? note,
    String? stageTitle,
    String? scheduledOn,
    bool clearScheduledOn = false,
    String? dueOn,
    bool clearDueOn = false,
    bool claim = false,
    bool unclaim = false,
    String? status,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/tasks/${Uri.encodeComponent(taskId)}',
        method: 'PATCH',
        body: {
          if (projectId != null) 'projectId': projectId,
          if (clearProjectId) 'clearProjectId': true,
          if (title != null) 'title': title,
          if (note != null) 'note': note,
          if (stageTitle != null) 'stageTitle': stageTitle,
          if (scheduledOn != null) 'scheduledOn': scheduledOn,
          if (clearScheduledOn) 'clearScheduledOn': true,
          if (dueOn != null) 'dueOn': dueOn,
          if (clearDueOn) 'clearDueOn': true,
          if (claim) 'claim': true,
          if (unclaim) 'unclaim': true,
          if (status != null) 'status': status,
          'day': day,
        },
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> deleteTeamTask(
    String teamId,
    String taskId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/tasks/${Uri.encodeComponent(taskId)}?day=${Uri.encodeQueryComponent(day)}',
        method: 'DELETE',
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> createTeamReward(
    String teamId, {
    required String title,
    String note = '',
    required String targetKind,
    String? habitId,
    required int targetCount,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/rewards',
        method: 'POST',
        body: {
          'title': title,
          'note': note,
          'targetKind': targetKind,
          if (habitId != null && habitId.isNotEmpty) 'habitId': habitId,
          'targetCount': targetCount,
          'day': day,
        },
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> redeemTeamReward(
    String teamId,
    String rewardId, {
    required String day,
    String? note,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/rewards/${Uri.encodeComponent(rewardId)}/redeem',
        method: 'POST',
        body: {'day': day, if (note != null) 'note': note},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<TeamDetail> deleteTeamReward(
    String teamId,
    String rewardId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => TeamDetail.fromJson(
      await _send(
        s,
        '/teams/${Uri.encodeComponent(teamId)}/rewards/${Uri.encodeComponent(rewardId)}?day=${Uri.encodeQueryComponent(day)}',
        method: 'DELETE',
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<List<PublicHabitSummary>> listHabitHall({
    required String day,
    String category = '',
    String query = '',
    String sort = 'active',
    bool joinedOnly = false,
  }) async {
    final params = <String, String>{
      'day': day,
      if (category.isNotEmpty) 'category': category,
      if (query.trim().isNotEmpty) 'q': query.trim(),
      if (sort.isNotEmpty) 'sort': sort,
      if (joinedOnly) 'joined': 'true',
    };
    final qs = Uri(queryParameters: params).query;
    final path = '/habit-hall?$qs';
    final current = session;
    Object? data;
    if (current != null) {
      try {
        data = await _authenticated(
          (s) => _send(s, path),
          expectedSessionId: current.id,
        );
      } on ApiException catch (e) {
        if (e.status != 401) rethrow;
        data = await _raw(path);
      }
    } else {
      data = await _raw(path);
    }
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      return const [];
    }
    return (data['items'] as List).map(PublicHabitSummary.fromJson).toList();
  }

  Future<PublicHabitDetail> getHabitHallDetail(
    String habitId,
    String day,
  ) async {
    final path =
        '/habit-hall/${Uri.encodeComponent(habitId)}?day=${Uri.encodeQueryComponent(day)}';
    final current = session;
    Object? data;
    if (current != null) {
      try {
        data = await _authenticated(
          (s) => _send(s, path),
          expectedSessionId: current.id,
        );
      } on ApiException catch (e) {
        if (e.status != 401) rethrow;
        data = await _raw(path);
      }
    } else {
      data = await _raw(path);
    }
    return PublicHabitDetail.fromJson(data);
  }

  Future<List<PublicHabitSummary>> listMyHallHabits(
    String day, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    final data = await _send(
      s,
      '/habit-hall/mine?day=${Uri.encodeQueryComponent(day)}',
    );
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      return const [];
    }
    return (data['items'] as List).map(PublicHabitSummary.fromJson).toList();
  }, expectedSessionId: expectedSessionId);

  Future<PublicHabitDetail> createHallHabit({
    required String title,
    String note = '',
    String category = 'other',
    String color = 'ocean',
    String visibility = 'public',
    int maxMembers = 50,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => PublicHabitDetail.fromJson(
      await _send(
        s,
        '/habit-hall',
        method: 'POST',
        body: {
          'title': title,
          'note': note,
          'category': category,
          'color': color,
          'visibility': visibility,
          'maxMembers': maxMembers,
          'day': day,
        },
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<PublicHabitDetail> updateHallHabit(
    String habitId, {
    String? title,
    String? note,
    String? category,
    String? color,
    String? visibility,
    int? maxMembers,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => PublicHabitDetail.fromJson(
      await _send(
        s,
        '/habit-hall/${Uri.encodeComponent(habitId)}',
        method: 'PATCH',
        body: {
          if (title != null) 'title': title,
          if (note != null) 'note': note,
          if (category != null) 'category': category,
          if (color != null) 'color': color,
          if (visibility != null) 'visibility': visibility,
          if (maxMembers != null) 'maxMembers': maxMembers,
          'day': day,
        },
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<void> deleteHallHabit(
    String habitId, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    await _send(
      s,
      '/habit-hall/${Uri.encodeComponent(habitId)}',
      method: 'DELETE',
    );
  }, expectedSessionId: expectedSessionId);

  Future<PublicHabitDetail> joinHallHabit(
    String habitId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => PublicHabitDetail.fromJson(
      await _send(
        s,
        '/habit-hall/${Uri.encodeComponent(habitId)}/join',
        method: 'POST',
        body: {'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<void> leaveHallHabit(
    String habitId, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    await _send(
      s,
      '/habit-hall/${Uri.encodeComponent(habitId)}/leave',
      method: 'POST',
    );
  }, expectedSessionId: expectedSessionId);

  Future<PublicHabitDetail> checkInHallHabit(
    String habitId,
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => PublicHabitDetail.fromJson(
      await _send(
        s,
        '/habit-hall/${Uri.encodeComponent(habitId)}/checkin',
        method: 'POST',
        body: {'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<PublicHabitDetail> echoHallHabitCheckin(
    String habitId, {
    required int targetUserId,
    required String day,
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => PublicHabitDetail.fromJson(
      await _send(
        s,
        '/habit-hall/${Uri.encodeComponent(habitId)}/echo',
        method: 'POST',
        body: {'targetUserId': targetUserId, 'day': day},
      ),
    ),
    expectedSessionId: expectedSessionId,
  );

  Future<CloudUser> updateProfile(
    String nickname, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    final user = CloudUser.fromJson(
      await _send(s, '/users/me', method: 'PATCH', body: {'nickname': nickname}),
    );
    final latest = session;
    if (latest == null || latest.id != s.id) {
      throw _accountChanged();
    }
    await _persist(
      CloudSession(id: latest.id, user: user, tokens: latest.tokens),
    );
    return user;
  }, expectedSessionId: expectedSessionId);

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? expectedSessionId,
  }) => _authenticated((s) async {
    await _send(
      s,
      '/users/me/password',
      method: 'POST',
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
  }, expectedSessionId: expectedSessionId);

  Future<List<FocusRecord>> listFocusSessions({String? expectedSessionId}) =>
      _authenticated((s) async {
        final data = await _send(s, '/focus-sessions');
        if (data is! Map<String, dynamic> || data['records'] is! List) {
          return const [];
        }
        return (data['records'] as List).map(FocusRecord.fromJson).toList();
      }, expectedSessionId: expectedSessionId);

  Future<List<FocusRecord>> mergeFocusSessions(
    List<FocusRecord> records, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    final data = await _send(
      s,
      '/focus-sessions',
      method: 'PUT',
      body: {'records': records.map((r) => r.toJson()).toList()},
    );
    if (data is! Map<String, dynamic> || data['records'] is! List) {
      return const [];
    }
    return (data['records'] as List).map(FocusRecord.fromJson).toList();
  }, expectedSessionId: expectedSessionId);

  Future<Map<String, String>> listReviewNotes({String? expectedSessionId}) =>
      _authenticated((s) async {
        final data = await _send(s, '/review-notes');
        if (data is! Map<String, dynamic> || data['notes'] is! Map) {
          return const {};
        }
        return {
          for (final e in (data['notes'] as Map).entries)
            e.key.toString(): e.value.toString(),
        };
      }, expectedSessionId: expectedSessionId);

  Future<void> saveReviewNote(
    String day,
    String note, {
    String? expectedSessionId,
  }) => _authenticated((s) async {
    await _send(
      s,
      '/review-notes/${Uri.encodeComponent(day)}',
      method: 'PUT',
      body: {'note': note},
    );
  }, expectedSessionId: expectedSessionId);

  Future<EchoInbox> getEchoInbox(
    String day, {
    String? expectedSessionId,
  }) => _authenticated(
    (s) async => EchoInbox.fromJson(
      await _send(s, '/echo-inbox?day=${Uri.encodeQueryComponent(day)}'),
    ),
    expectedSessionId: expectedSessionId,
  );
}
