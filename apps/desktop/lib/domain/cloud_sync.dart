import 'dart:convert';
import 'models.dart';

const defaultApiBaseUrl = 'https://api-echotodo.pdurl.cn/api/v1';

enum WorkspaceSyncMode { local, cloud, migration }

class ApiException implements Exception {
  final int status;
  final String message;
  const ApiException(this.status, this.message);
  @override
  String toString() => message;
}

class CloudUser {
  final String id;
  final String username;
  final String nickname;
  const CloudUser({
    required this.id,
    required this.username,
    required this.nickname,
  });

  factory CloudUser.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('账号资料格式无效，请重新登录');
    }
    final id = value['id'];
    final username = value['username'];
    final nickname = value['nickname'];
    if (id is! String ||
        !RegExp(r'^[1-9]\d*$').hasMatch(id) ||
        username is! String ||
        nickname is! String) {
      throw const FormatException('账号资料格式无效，请重新登录');
    }
    return CloudUser(id: id, username: username, nickname: nickname);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'nickname': nickname,
  };
}

class AuthTokens {
  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final String accessExpiresAt;
  final String refreshExpiresAt;
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.accessExpiresAt,
    required this.refreshExpiresAt,
  });

  factory AuthTokens.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('登录响应格式无效，请重新登录');
    }
    final accessToken = value['accessToken'];
    final refreshToken = value['refreshToken'];
    final tokenType = value['tokenType'];
    final accessExpiresAt = value['accessExpiresAt'];
    final refreshExpiresAt = value['refreshExpiresAt'];
    if (accessToken is! String ||
        accessToken.isEmpty ||
        refreshToken is! String ||
        refreshToken.isEmpty ||
        tokenType != 'Bearer' ||
        accessExpiresAt is! String ||
        DateTime.tryParse(accessExpiresAt) == null ||
        refreshExpiresAt is! String ||
        DateTime.tryParse(refreshExpiresAt) == null) {
      throw const FormatException('登录响应格式无效，请重新登录');
    }
    return AuthTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      tokenType: tokenType,
      accessExpiresAt: accessExpiresAt,
      refreshExpiresAt: refreshExpiresAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'tokenType': tokenType,
    'accessExpiresAt': accessExpiresAt,
    'refreshExpiresAt': refreshExpiresAt,
  };
}

class CloudSession {
  final String id;
  final CloudUser user;
  final AuthTokens tokens;
  const CloudSession({
    required this.id,
    required this.user,
    required this.tokens,
  });

  factory CloudSession.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('登录缓存无法读取；本地任务未受影响');
    }
    final id = value['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('登录缓存无法读取；本地任务未受影响');
    }
    return CloudSession(
      id: id,
      user: CloudUser.fromJson(value['user']),
      tokens: AuthTokens.fromJson(value['tokens']),
    );
  }

  CloudSession copyWith({CloudUser? user, AuthTokens? tokens}) => CloudSession(
    id: id,
    user: user ?? this.user,
    tokens: tokens ?? this.tokens,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'user': user.toJson(),
    'tokens': tokens.toJson(),
  };
}

class RecordVersions {
  final Map<String, int> projects;
  final Map<String, int> tasks;
  final Map<String, int> habits;
  final Map<String, int> rewards;
  final int settings;
  const RecordVersions({
    required this.projects,
    required this.tasks,
    this.habits = const {},
    this.rewards = const {},
    required this.settings,
  });

  static Map<String, int> _versionMap(Object? value, String label) {
    if (value is! Map<String, dynamic>) {
      throw FormatException('云端 $label 记录版本格式无效');
    }
    final out = <String, int>{};
    for (final entry in value.entries) {
      final v = entry.value;
      if (v is! int || v < 0) {
        throw FormatException('云端 $label 记录版本无效');
      }
      out[entry.key] = v;
    }
    return Map.unmodifiable(out);
  }

  factory RecordVersions.fromJson(Object? value, Workspace workspace) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('云端缺少记录版本，请重新读取工作区');
    }
    final projects = _versionMap(value['projects'], 'projects');
    final tasks = _versionMap(value['tasks'], 'tasks');
    final habits = value.containsKey('habits')
        ? _versionMap(value['habits'], 'habits')
        : const <String, int>{};
    final rewards = value.containsKey('rewards')
        ? _versionMap(value['rewards'], 'rewards')
        : const <String, int>{};
    final settings = value['settings'];
    if (settings is! int || settings < 0) {
      throw const FormatException('云端设置版本无效');
    }
    for (final p in workspace.projects) {
      if (!projects.containsKey(p.id)) {
        throw const FormatException('云端缺少项目记录版本，请重新读取工作区');
      }
    }
    for (final t in workspace.tasks) {
      if (!tasks.containsKey(t.id)) {
        throw const FormatException('云端缺少任务记录版本，请重新读取工作区');
      }
    }
    for (final h in workspace.habits) {
      if (!habits.containsKey(h.id)) {
        throw const FormatException('云端缺少习惯记录版本，请重新读取工作区');
      }
    }
    for (final r in workspace.rewards) {
      if (!rewards.containsKey(r.id)) {
        throw const FormatException('云端缺少奖励记录版本，请重新读取工作区');
      }
    }
    return RecordVersions(
      projects: projects,
      tasks: tasks,
      habits: habits,
      rewards: rewards,
      settings: settings,
    );
  }

  Map<String, dynamic> toJson() => {
    'projects': projects,
    'tasks': tasks,
    if (habits.isNotEmpty) 'habits': habits,
    if (rewards.isNotEmpty) 'rewards': rewards,
    'settings': settings,
  };
}

class ServerSnapshot {
  final int serverRevision;
  final Workspace workspace;
  final RecordVersions recordVersions;
  const ServerSnapshot({
    required this.serverRevision,
    required this.workspace,
    required this.recordVersions,
  });

  factory ServerSnapshot.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('服务端工作区响应无效');
    }
    final rev = value['serverRevision'];
    if (rev is! int || rev < 0) {
      throw const FormatException('服务端工作区版本无效');
    }
    final wsJson = value['workspace'];
    if (wsJson is! Map<String, dynamic> ||
        wsJson['schemaVersion'] != 1 ||
        wsJson['projects'] is! List ||
        wsJson['tasks'] is! List) {
      throw const FormatException('服务端工作区格式无效');
    }
    final rawHabits = wsJson['habits'];
    if (rawHabits != null && rawHabits is! List) {
      throw const FormatException('服务端习惯格式无效');
    }
    final rawRewards = wsJson['rewards'];
    if (rawRewards != null && rawRewards is! List) {
      throw const FormatException('服务端奖励格式无效');
    }
    final workspace = Workspace(
      revision: rev,
      projects: (wsJson['projects'] as List).map(TodoProject.fromJson).toList(),
      tasks: (wsJson['tasks'] as List).map(TodoTask.fromJson).toList(),
      habits: rawHabits == null
          ? const []
          : (rawHabits as List).map(TodoHabit.fromJson).toList(),
      rewards: rawRewards == null
          ? const []
          : (rawRewards as List).map(TodoReward.fromJson).toList(),
      settings: WorkspaceSettings.fromJson(wsJson['settings']),
    );
    validateWorkspace(workspace);
    final versions = RecordVersions.fromJson(
      value['recordVersions'],
      workspace,
    );
    return ServerSnapshot(
      serverRevision: rev,
      workspace: workspace,
      recordVersions: versions,
    );
  }
}

Map<String, dynamic> toServerWorkspaceJson(Workspace workspace) {
  validateWorkspace(workspace);
  return {
    'schemaVersion': 1,
    'projects': workspace.projects.map((p) => p.toJson()).toList(),
    'tasks': workspace.tasks.map((t) => t.toJson()).toList(),
    if (workspace.habits.isNotEmpty)
      'habits': workspace.habits.map((h) => h.toJson()).toList(),
    if (workspace.rewards.isNotEmpty)
      'rewards': workspace.rewards.map((r) => r.toJson()).toList(),
    'settings': workspace.settings.toJson(),
  };
}

class RecordChange {
  final String id;
  final int expectedVersion;
  final Map<String, dynamic>? value;
  const RecordChange({
    required this.id,
    required this.expectedVersion,
    required this.value,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'expectedVersion': expectedVersion,
    'value': value,
  };
}

class SettingsChange {
  final int expectedVersion;
  final WorkspaceSettings value;
  const SettingsChange({required this.expectedVersion, required this.value});

  Map<String, dynamic> toJson() => {
    'expectedVersion': expectedVersion,
    'value': value.toJson(),
  };
}

class WorkspaceChanges {
  final List<RecordChange> projects;
  final List<RecordChange> tasks;
  final List<RecordChange> habits;
  final List<RecordChange> rewards;
  final SettingsChange? settings;
  final int? expectedServerRevision;
  const WorkspaceChanges({
    required this.projects,
    required this.tasks,
    this.habits = const [],
    this.rewards = const [],
    this.settings,
    this.expectedServerRevision,
  });

  bool get isEmpty =>
      projects.isEmpty &&
      tasks.isEmpty &&
      habits.isEmpty &&
      rewards.isEmpty &&
      settings == null &&
      expectedServerRevision == null;

  Map<String, dynamic> toJson() => {
    'projects': projects.map((c) => c.toJson()).toList(),
    'tasks': tasks.map((c) => c.toJson()).toList(),
    if (habits.isNotEmpty) 'habits': habits.map((c) => c.toJson()).toList(),
    if (rewards.isNotEmpty) 'rewards': rewards.map((c) => c.toJson()).toList(),
    if (settings != null) 'settings': settings!.toJson(),
    if (expectedServerRevision != null)
      'expectedServerRevision': expectedServerRevision,
  };
}

const _maxSafeVersion = 9007199254740991;

int _writableVersion(int? version) {
  if (version == null || version < 0 || version >= _maxSafeVersion) {
    throw const FormatException('云端记录版本无法保存，请重新读取工作区');
  }
  return version;
}

List<RecordChange> _diffEntities<T>({
  required List<T> current,
  required List<T> candidate,
  required String Function(T) idOf,
  required Map<String, dynamic> Function(T) jsonOf,
  required Map<String, int> versions,
}) {
  final before = {for (final item in current) idOf(item): jsonOf(item)};
  final after = {for (final item in candidate) idOf(item): jsonOf(item)};
  final changes = <RecordChange>[];
  for (final entry in before.entries) {
    final next = after[entry.key];
    if (next == null || jsonEncode(entry.value) != jsonEncode(next)) {
      changes.add(
        RecordChange(
          id: entry.key,
          expectedVersion: _writableVersion(versions[entry.key]),
          value: next,
        ),
      );
    }
  }
  for (final entry in after.entries) {
    if (!before.containsKey(entry.key)) {
      changes.add(
        RecordChange(
          id: entry.key,
          expectedVersion: _writableVersion(
            versions.containsKey(entry.key) ? versions[entry.key] : 0,
          ),
          value: entry.value,
        ),
      );
    }
  }
  return changes;
}

WorkspaceChanges buildWorkspaceChanges(
  Workspace current,
  Workspace candidate,
  RecordVersions recordVersions, {
  int? expectedServerRevision,
}) {
  validateWorkspace(current);
  validateWorkspace(candidate);
  final projects = _diffEntities<TodoProject>(
    current: current.projects,
    candidate: candidate.projects,
    idOf: (p) => p.id,
    jsonOf: (p) => p.toJson(),
    versions: recordVersions.projects,
  );
  final tasks = _diffEntities<TodoTask>(
    current: current.tasks,
    candidate: candidate.tasks,
    idOf: (t) => t.id,
    jsonOf: (t) => t.toJson(),
    versions: recordVersions.tasks,
  );
  final habits = _diffEntities<TodoHabit>(
    current: current.habits,
    candidate: candidate.habits,
    idOf: (h) => h.id,
    jsonOf: (h) => h.toJson(),
    versions: recordVersions.habits,
  );
  final rewards = _diffEntities<TodoReward>(
    current: current.rewards,
    candidate: candidate.rewards,
    idOf: (r) => r.id,
    jsonOf: (r) => r.toJson(),
    versions: recordVersions.rewards,
  );
  SettingsChange? settings;
  if (jsonEncode(current.settings.toJson()) !=
      jsonEncode(candidate.settings.toJson())) {
    settings = SettingsChange(
      expectedVersion: _writableVersion(recordVersions.settings),
      value: candidate.settings,
    );
  }
  return WorkspaceChanges(
    projects: projects,
    tasks: tasks,
    habits: habits,
    rewards: rewards,
    settings: settings,
    expectedServerRevision: expectedServerRevision == null
        ? null
        : _writableVersion(expectedServerRevision),
  );
}

WorkspaceSyncMode resolveWorkspaceSyncMode(
  Workspace local,
  ServerSnapshot? remote,
  bool loggedIn,
) {
  if (!loggedIn || remote == null) return WorkspaceSyncMode.local;
  final hasLocalData =
      local.projects.isNotEmpty ||
      local.tasks.isNotEmpty ||
      local.habits.isNotEmpty ||
      local.rewards.isNotEmpty ||
      local.settings.reduceMotion ||
      local.settings.dailyEntertainmentMinutes != 90;
  if (remote.serverRevision == 0 && hasLocalData) {
    return WorkspaceSyncMode.migration;
  }
  return WorkspaceSyncMode.cloud;
}

String normalizeApiBaseUrl(String raw) {
  final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
  final uri = Uri.tryParse(trimmed);
  if (trimmed.isEmpty ||
      uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty) {
    throw const FormatException('服务器地址格式无效，请以 http:// 或 https:// 开头');
  }
  return trimmed;
}
