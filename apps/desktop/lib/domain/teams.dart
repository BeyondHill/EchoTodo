class TeamSummary {
  final String id;
  final String name;
  final String motto;
  final String inviteCode;
  final String myRole;
  final int memberCount;
  final int checkedInTodayCount;
  final int pendingTaskCount;
  final int unlockedRewardCount;

  const TeamSummary({
    required this.id,
    required this.name,
    required this.motto,
    required this.inviteCode,
    required this.myRole,
    required this.memberCount,
    required this.checkedInTodayCount,
    required this.pendingTaskCount,
    required this.unlockedRewardCount,
  });

  bool get isOwner => myRole == 'owner';

  factory TeamSummary.fromJson(Object? raw) {
    final map = _asMap(raw, 'team');
    return TeamSummary(
      id: _reqStr(map, 'id'),
      name: _reqStr(map, 'name'),
      motto: _optStr(map, 'motto'),
      inviteCode: _reqStr(map, 'inviteCode'),
      myRole: _reqStr(map, 'myRole'),
      memberCount: _optInt(map, 'memberCount'),
      checkedInTodayCount: _optInt(map, 'checkedInTodayCount'),
      pendingTaskCount: _optInt(map, 'pendingTaskCount'),
      unlockedRewardCount: _optInt(map, 'unlockedRewardCount'),
    );
  }
}

class TeamMember {
  final String userId;
  final String username;
  final String nickname;
  final String role;
  final String joinedAt;

  const TeamMember({
    required this.userId,
    required this.username,
    required this.nickname,
    required this.role,
    required this.joinedAt,
  });

  String get displayName => nickname.trim().isNotEmpty ? nickname.trim() : username;
  bool get isOwner => role == 'owner';

  factory TeamMember.fromJson(Object? raw) {
    final map = _asMap(raw, 'member');
    return TeamMember(
      userId: _reqStr(map, 'userId'),
      username: _reqStr(map, 'username'),
      nickname: _optStr(map, 'nickname'),
      role: _reqStr(map, 'role'),
      joinedAt: _optStr(map, 'joinedAt'),
    );
  }
}

class TeamHabitCheckin {
  final String userId;
  final String username;
  final String nickname;
  final String day;
  final int echoCount;
  final bool echoedByMe;

  const TeamHabitCheckin({
    required this.userId,
    required this.username,
    required this.nickname,
    required this.day,
    required this.echoCount,
    required this.echoedByMe,
  });

  String get displayName => nickname.trim().isNotEmpty ? nickname.trim() : username;

  factory TeamHabitCheckin.fromJson(Object? raw) {
    final map = _asMap(raw, 'checkin');
    return TeamHabitCheckin(
      userId: _reqStr(map, 'userId'),
      username: _reqStr(map, 'username'),
      nickname: _optStr(map, 'nickname'),
      day: _optStr(map, 'day'),
      echoCount: _optInt(map, 'echoCount'),
      echoedByMe: map['echoedByMe'] == true,
    );
  }
}

class TeamHabit {
  final String id;
  final String title;
  final String note;
  final String color;
  final String status;
  final String createdBy;
  final int totalCheckins;
  final bool myCheckedToday;
  final int myTotalDays;
  final List<TeamHabitCheckin> todayCheckins;

  const TeamHabit({
    required this.id,
    required this.title,
    required this.note,
    required this.color,
    required this.status,
    required this.createdBy,
    required this.totalCheckins,
    required this.myCheckedToday,
    required this.myTotalDays,
    required this.todayCheckins,
  });

  factory TeamHabit.fromJson(Object? raw) {
    final map = _asMap(raw, 'habit');
    final checkinsRaw = map['todayCheckins'];
    return TeamHabit(
      id: _reqStr(map, 'id'),
      title: _reqStr(map, 'title'),
      note: _optStr(map, 'note'),
      color: _optStr(map, 'color', fallback: 'ocean'),
      status: _optStr(map, 'status', fallback: 'active'),
      createdBy: _optStr(map, 'createdBy'),
      totalCheckins: _optInt(map, 'totalCheckins'),
      myCheckedToday: map['myCheckedToday'] == true,
      myTotalDays: _optInt(map, 'myTotalDays'),
      todayCheckins: checkinsRaw is List
          ? checkinsRaw.map(TeamHabitCheckin.fromJson).toList()
          : const [],
    );
  }
}

class TeamProject {
  final String id;
  final String title;
  final String description;
  final String color;
  final String status;
  final String? startOn;
  final String? dueOn;
  final String notes;
  final String createdBy;
  final int totalTasks;
  final int doingTasks;
  final int doneTasks;
  final int overdueTasks;

  const TeamProject({
    required this.id,
    required this.title,
    required this.description,
    required this.color,
    required this.status,
    this.startOn,
    this.dueOn,
    required this.notes,
    required this.createdBy,
    required this.totalTasks,
    required this.doingTasks,
    required this.doneTasks,
    required this.overdueTasks,
  });

  double get ratio =>
      totalTasks > 0 ? (doneTasks / totalTasks).clamp(0.0, 1.0) : (status == 'completed' ? 1.0 : 0.0);

  factory TeamProject.fromJson(Object? raw) {
    final map = _asMap(raw, 'teamProject');
    return TeamProject(
      id: _reqStr(map, 'id'),
      title: _reqStr(map, 'title'),
      description: _optStr(map, 'description'),
      color: _optStr(map, 'color', fallback: 'ocean'),
      status: _optStr(map, 'status', fallback: 'active'),
      startOn: _nullStr(map, 'startOn'),
      dueOn: _nullStr(map, 'dueOn'),
      notes: _optStr(map, 'notes'),
      createdBy: _optStr(map, 'createdBy'),
      totalTasks: _optInt(map, 'totalTasks'),
      doingTasks: _optInt(map, 'doingTasks'),
      doneTasks: _optInt(map, 'doneTasks'),
      overdueTasks: _optInt(map, 'overdueTasks'),
    );
  }
}

class MyTeamProjectItem {
  final String teamId;
  final String teamName;
  final TeamProject project;

  const MyTeamProjectItem({
    required this.teamId,
    required this.teamName,
    required this.project,
  });

  factory MyTeamProjectItem.fromJson(Object? raw) {
    final map = _asMap(raw, 'myTeamProject');
    return MyTeamProjectItem(
      teamId: _reqStr(map, 'teamId'),
      teamName: _reqStr(map, 'teamName'),
      project: TeamProject.fromJson(map['project']),
    );
  }
}

class TeamTask {
  final String id;
  final String? projectId;
  final String? projectTitle;
  final String title;
  final String note;
  final String stageTitle;
  final String status;
  final String? scheduledOn;
  final String? dueOn;
  final String? assigneeUserId;
  final String? assigneeName;
  final String? completedByUserId;
  final String? completedByName;
  final String? completedAt;
  final String createdBy;
  final int version;

  const TeamTask({
    required this.id,
    this.projectId,
    this.projectTitle,
    required this.title,
    required this.note,
    this.stageTitle = '',
    required this.status,
    this.scheduledOn,
    this.dueOn,
    this.assigneeUserId,
    this.assigneeName,
    this.completedByUserId,
    this.completedByName,
    this.completedAt,
    required this.createdBy,
    required this.version,
  });

  bool get isDone => status == 'done';
  bool get isDoing => status == 'doing';

  factory TeamTask.fromJson(Object? raw) {
    final map = _asMap(raw, 'task');
    return TeamTask(
      id: _reqStr(map, 'id'),
      projectId: _nullStr(map, 'projectId'),
      projectTitle: _nullStr(map, 'projectTitle'),
      title: _reqStr(map, 'title'),
      note: _optStr(map, 'note'),
      stageTitle: _optStr(map, 'stageTitle'),
      status: _optStr(map, 'status', fallback: 'todo'),
      scheduledOn: _nullStr(map, 'scheduledOn'),
      dueOn: _nullStr(map, 'dueOn'),
      assigneeUserId: _nullStr(map, 'assigneeUserId'),
      assigneeName: _nullStr(map, 'assigneeName'),
      completedByUserId: _nullStr(map, 'completedByUserId'),
      completedByName: _nullStr(map, 'completedByName'),
      completedAt: _nullStr(map, 'completedAt'),
      createdBy: _optStr(map, 'createdBy'),
      version: _optInt(map, 'version', fallback: 1),
    );
  }
}

class TeamReward {
  final String id;
  final String title;
  final String note;
  final String targetKind;
  final String? habitId;
  final int targetCount;
  final int currentCount;
  final bool unlocked;
  final String status;
  final String? redeemedOn;
  final String? redeemedByName;
  final String createdBy;

  const TeamReward({
    required this.id,
    required this.title,
    required this.note,
    required this.targetKind,
    this.habitId,
    required this.targetCount,
    required this.currentCount,
    required this.unlocked,
    required this.status,
    this.redeemedOn,
    this.redeemedByName,
    required this.createdBy,
  });

  bool get isRedeemed => status == 'redeemed';
  double get ratio => targetCount > 0 ? (currentCount / targetCount).clamp(0.0, 1.0) : 0.0;

  factory TeamReward.fromJson(Object? raw) {
    final map = _asMap(raw, 'reward');
    return TeamReward(
      id: _reqStr(map, 'id'),
      title: _reqStr(map, 'title'),
      note: _optStr(map, 'note'),
      targetKind: _optStr(map, 'targetKind', fallback: 'habit_checkins'),
      habitId: _nullStr(map, 'habitId'),
      targetCount: _optInt(map, 'targetCount', fallback: 1),
      currentCount: _optInt(map, 'currentCount'),
      unlocked: map['unlocked'] == true,
      status: _optStr(map, 'status', fallback: 'active'),
      redeemedOn: _nullStr(map, 'redeemedOn'),
      redeemedByName: _nullStr(map, 'redeemedByName'),
      createdBy: _optStr(map, 'createdBy'),
    );
  }
}

class TeamEchoEvent {
  final String id;
  final String kind;
  final String actorUserId;
  final String actorName;
  final String message;
  final String createdAt;

  const TeamEchoEvent({
    required this.id,
    required this.kind,
    required this.actorUserId,
    required this.actorName,
    required this.message,
    required this.createdAt,
  });

  factory TeamEchoEvent.fromJson(Object? raw) {
    final map = _asMap(raw, 'echo');
    return TeamEchoEvent(
      id: _reqStr(map, 'id'),
      kind: _optStr(map, 'kind'),
      actorUserId: _optStr(map, 'actorUserId'),
      actorName: _optStr(map, 'actorName'),
      message: _optStr(map, 'message'),
      createdAt: _optStr(map, 'createdAt'),
    );
  }
}

class TeamDetail {
  final TeamSummary team;
  final String day;
  final List<TeamMember> members;
  final List<TeamHabit> habits;
  final List<TeamProject> projects;
  final List<TeamTask> tasks;
  final List<TeamReward> rewards;
  final List<TeamEchoEvent> echoes;

  const TeamDetail({
    required this.team,
    required this.day,
    required this.members,
    required this.habits,
    this.projects = const [],
    required this.tasks,
    required this.rewards,
    required this.echoes,
  });

  factory TeamDetail.fromJson(Object? raw) {
    final map = _asMap(raw, 'teamDetail');
    return TeamDetail(
      team: TeamSummary.fromJson(map['team']),
      day: _optStr(map, 'day'),
      members: _asList(map['members'], TeamMember.fromJson),
      habits: _asList(map['habits'], TeamHabit.fromJson),
      projects: _asList(map['projects'], TeamProject.fromJson),
      tasks: _asList(map['tasks'], TeamTask.fromJson),
      rewards: _asList(map['rewards'], TeamReward.fromJson),
      echoes: _asList(map['echoes'], TeamEchoEvent.fromJson),
    );
  }
}

class MyTeamTaskItem {
  final String teamId;
  final String teamName;
  final TeamTask task;

  const MyTeamTaskItem({
    required this.teamId,
    required this.teamName,
    required this.task,
  });

  factory MyTeamTaskItem.fromJson(Object? raw) {
    final map = _asMap(raw, 'myTeamTask');
    return MyTeamTaskItem(
      teamId: _reqStr(map, 'teamId'),
      teamName: _reqStr(map, 'teamName'),
      task: TeamTask.fromJson(map['task']),
    );
  }
}

Map<String, dynamic> _asMap(Object? raw, String label) {
  if (raw is! Map<String, dynamic>) {
    throw FormatException('小队数据格式无效：$label');
  }
  return raw;
}

List<T> _asList<T>(Object? raw, T Function(Object?) parser) =>
    raw is List ? raw.map(parser).toList() : const [];

String _reqStr(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('小队数据缺少字段：$key');
  }
  return value;
}

String _optStr(Map<String, dynamic> map, String key, {String fallback = ''}) =>
    map[key] is String ? map[key] as String : fallback;

String? _nullStr(Map<String, dynamic> map, String key) =>
    map[key] is String && (map[key] as String).isNotEmpty ? map[key] as String : null;

int _optInt(Map<String, dynamic> map, String key, {int fallback = 0}) =>
    map[key] is num ? (map[key] as num).toInt() : fallback;
