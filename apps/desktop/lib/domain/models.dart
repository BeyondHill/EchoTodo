import 'dart:math';

const _unchanged = Object();

String localDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String newId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

Map<String, dynamic> _object(Object? value) {
  if (value is! Map<String, dynamic>) throw const FormatException('本地数据对象格式无效');
  return value;
}

String _text(Map<String, dynamic> json, String key) {
  if (json[key] is! String) throw FormatException('字段 $key 格式无效');
  return json[key] as String;
}

String? _nullableText(Map<String, dynamic> json, String key) =>
    json[key] == null ? null : _text(json, key);
bool _flag(Map<String, dynamic> json, String key, {bool? fallback}) {
  if (!json.containsKey(key) && fallback != null) return fallback;
  if (json[key] is! bool) throw FormatException('字段 $key 格式无效');
  return json[key] as bool;
}

class TodoTask {
  final String id, title, description, nextStep, kind, status, category;
  final bool important, urgent;
  final String? projectId,
      parentId,
      scheduledOn,
      startOn,
      dueOn,
      reminderAt,
      completedAt;

  const TodoTask({
    required this.id,
    required this.title,
    this.description = '',
    this.nextStep = '',
    this.kind = 'task',
    this.status = 'todo',
    this.category = 'work',
    this.important = false,
    this.urgent = false,
    this.projectId,
    this.parentId,
    this.scheduledOn,
    this.startOn,
    this.dueOn,
    this.reminderAt,
    this.completedAt,
  });

  factory TodoTask.fromJson(Object? value) {
    final j = _object(value);
    return TodoTask(
      id: _text(j, 'id'),
      title: _text(j, 'title'),
      description: _text(j, 'description'),
      nextStep: _text(j, 'nextStep'),
      kind: _text(j, 'kind'),
      status: _text(j, 'status'),
      category: j.containsKey('category') ? _text(j, 'category') : 'work',
      important: _flag(j, 'important'),
      urgent: _flag(j, 'urgent', fallback: false),
      projectId: _nullableText(j, 'projectId'),
      parentId: _nullableText(j, 'parentId'),
      scheduledOn: _nullableText(j, 'scheduledOn'),
      startOn: _nullableText(j, 'startOn'),
      dueOn: _nullableText(j, 'dueOn'),
      reminderAt: _nullableText(j, 'reminderAt'),
      completedAt: _nullableText(j, 'completedAt'),
    );
  }

  TodoTask copyWith({
    String? title,
    String? description,
    String? nextStep,
    String? kind,
    String? status,
    String? category,
    bool? important,
    bool? urgent,
    Object? projectId = _unchanged,
    Object? parentId = _unchanged,
    Object? scheduledOn = _unchanged,
    Object? startOn = _unchanged,
    Object? dueOn = _unchanged,
    Object? reminderAt = _unchanged,
    Object? completedAt = _unchanged,
  }) => TodoTask(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    nextStep: nextStep ?? this.nextStep,
    kind: kind ?? this.kind,
    status: status ?? this.status,
    category: category ?? this.category,
    important: important ?? this.important,
    urgent: urgent ?? this.urgent,
    projectId: identical(projectId, _unchanged)
        ? this.projectId
        : projectId as String?,
    parentId: identical(parentId, _unchanged)
        ? this.parentId
        : parentId as String?,
    scheduledOn: identical(scheduledOn, _unchanged)
        ? this.scheduledOn
        : scheduledOn as String?,
    startOn: identical(startOn, _unchanged) ? this.startOn : startOn as String?,
    dueOn: identical(dueOn, _unchanged) ? this.dueOn : dueOn as String?,
    reminderAt: identical(reminderAt, _unchanged)
        ? this.reminderAt
        : reminderAt as String?,
    completedAt: identical(completedAt, _unchanged)
        ? this.completedAt
        : completedAt as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'nextStep': nextStep,
    'kind': kind,
    'status': status,
    'category': category,
    'important': important,
    'urgent': urgent,
    'projectId': projectId,
    'parentId': parentId,
    'scheduledOn': scheduledOn,
    'startOn': startOn,
    'dueOn': dueOn,
    'reminderAt': reminderAt,
    'completedAt': completedAt,
  };
}

class TodoProject {
  final String id, title, description, status, building, color, notes;
  final String? startOn, dueOn;
  const TodoProject({
    required this.id,
    required this.title,
    this.description = '',
    this.status = 'active',
    this.building = 'house',
    this.color = 'ocean',
    this.startOn,
    this.dueOn,
    this.notes = '',
  });

  factory TodoProject.fromJson(Object? value) {
    final j = _object(value);
    final rawColor = j['color'];
    final color = (rawColor is String && rawColor.isNotEmpty)
        ? rawColor
        : 'ocean';
    final rawNotes = j['notes'];
    if (rawNotes != null && rawNotes is! String) {
      throw const FormatException('字段 notes 格式无效');
    }
    return TodoProject(
      id: _text(j, 'id'),
      title: _text(j, 'title'),
      description: _text(j, 'description'),
      status: _text(j, 'status'),
      building: _text(j, 'building'),
      color: color,
      startOn: _nullableText(j, 'startOn'),
      dueOn: _nullableText(j, 'dueOn'),
      notes: (rawNotes as String?) ?? '',
    );
  }
  TodoProject copyWith({
    String? title,
    String? description,
    String? status,
    String? building,
    String? color,
    Object? startOn = _unchanged,
    Object? dueOn = _unchanged,
    String? notes,
  }) => TodoProject(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    status: status ?? this.status,
    building: building ?? this.building,
    color: color ?? this.color,
    startOn: identical(startOn, _unchanged)
        ? this.startOn
        : startOn as String?,
    dueOn: identical(dueOn, _unchanged) ? this.dueOn : dueOn as String?,
    notes: notes ?? this.notes,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'status': status,
    'building': building,
    'color': color,
    'startOn': startOn,
    'dueOn': dueOn,
    'notes': notes,
  };
}

class TodoHabit {
  final String id, title, note, color, frequency, status;
  final int weeklyTarget;
  final List<String> checkins;

  TodoHabit({
    required this.id,
    required this.title,
    this.note = '',
    this.color = 'ocean',
    this.frequency = 'daily',
    this.weeklyTarget = 3,
    this.status = 'active',
    List<String> checkins = const [],
  }) : checkins = List.unmodifiable(checkins);

  factory TodoHabit.fromJson(Object? value) {
    final j = _object(value);
    final rawTarget = j.containsKey('weeklyTarget') ? j['weeklyTarget'] : 3;
    if (rawTarget is! int) throw const FormatException('习惯每周目标格式无效');
    final rawCheckins = j.containsKey('checkins') ? j['checkins'] : const [];
    if (rawCheckins is! List || rawCheckins.any((e) => e is! String)) {
      throw const FormatException('习惯打卡记录格式无效');
    }
    return TodoHabit(
      id: _text(j, 'id'),
      title: _text(j, 'title'),
      note: j.containsKey('note') ? _text(j, 'note') : '',
      color: j.containsKey('color') ? _text(j, 'color') : 'ocean',
      frequency: j.containsKey('frequency') ? _text(j, 'frequency') : 'daily',
      weeklyTarget: rawTarget,
      status: j.containsKey('status') ? _text(j, 'status') : 'active',
      checkins: rawCheckins.cast<String>(),
    );
  }

  TodoHabit copyWith({
    String? title,
    String? note,
    String? color,
    String? frequency,
    int? weeklyTarget,
    String? status,
    List<String>? checkins,
  }) => TodoHabit(
    id: id,
    title: title ?? this.title,
    note: note ?? this.note,
    color: color ?? this.color,
    frequency: frequency ?? this.frequency,
    weeklyTarget: weeklyTarget ?? this.weeklyTarget,
    status: status ?? this.status,
    checkins: checkins ?? this.checkins,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'note': note,
    'color': color,
    'frequency': frequency,
    'weeklyTarget': weeklyTarget,
    'status': status,
    'checkins': checkins,
  };
}

class TodoReward {
  final String id, title, note, targetKind, targetTitle, status;
  final String? targetId, redeemedOn;
  final int? targetDays;

  const TodoReward({
    required this.id,
    required this.title,
    this.note = '',
    required this.targetKind,
    this.targetId,
    this.targetTitle = '',
    this.targetDays,
    this.status = 'active',
    this.redeemedOn,
  });

  factory TodoReward.fromJson(Object? value) {
    final j = _object(value);
    final rawDays = j['targetDays'];
    if (rawDays != null && rawDays is! int) {
      throw const FormatException('奖励目标天数格式无效');
    }
    return TodoReward(
      id: _text(j, 'id'),
      title: _text(j, 'title'),
      note: j.containsKey('note') ? _text(j, 'note') : '',
      targetKind: _text(j, 'targetKind'),
      targetId: _nullableText(j, 'targetId'),
      targetTitle: j.containsKey('targetTitle') ? _text(j, 'targetTitle') : '',
      targetDays: rawDays as int?,
      status: j.containsKey('status') ? _text(j, 'status') : 'active',
      redeemedOn: _nullableText(j, 'redeemedOn'),
    );
  }

  TodoReward copyWith({
    String? title,
    String? note,
    String? targetKind,
    Object? targetId = _unchanged,
    String? targetTitle,
    Object? targetDays = _unchanged,
    String? status,
    Object? redeemedOn = _unchanged,
  }) => TodoReward(
    id: id,
    title: title ?? this.title,
    note: note ?? this.note,
    targetKind: targetKind ?? this.targetKind,
    targetId: identical(targetId, _unchanged)
        ? this.targetId
        : targetId as String?,
    targetTitle: targetTitle ?? this.targetTitle,
    targetDays: identical(targetDays, _unchanged)
        ? this.targetDays
        : targetDays as int?,
    status: status ?? this.status,
    redeemedOn: identical(redeemedOn, _unchanged)
        ? this.redeemedOn
        : redeemedOn as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'note': note,
    'targetKind': targetKind,
    'targetId': targetId,
    'targetTitle': targetTitle,
    'targetDays': targetDays,
    'status': status,
    'redeemedOn': redeemedOn,
  };
}

class WorkspaceSettings {
  final bool reduceMotion;
  final int dailyEntertainmentMinutes;
  const WorkspaceSettings({
    this.reduceMotion = false,
    this.dailyEntertainmentMinutes = 90,
  });
  factory WorkspaceSettings.fromJson(Object? value) {
    final j = _object(value);
    final budget = j.containsKey('dailyEntertainmentMinutes')
        ? j['dailyEntertainmentMinutes']
        : 90;
    if (budget is! int || budget < 0 || budget > 720)
      throw const FormatException('娱乐预算无效');
    return WorkspaceSettings(
      reduceMotion: _flag(j, 'reduceMotion'),
      dailyEntertainmentMinutes: budget,
    );
  }
  Map<String, dynamic> toJson() => {
    'reduceMotion': reduceMotion,
    'dailyEntertainmentMinutes': dailyEntertainmentMinutes,
  };
}

class Workspace {
  final int revision;
  final List<TodoTask> tasks;
  final List<TodoProject> projects;
  final List<TodoHabit> habits;
  final List<TodoReward> rewards;
  final WorkspaceSettings settings;
  final Map<String, String> reviewNotes;
  Workspace({
    this.revision = 0,
    List<TodoTask> tasks = const [],
    List<TodoProject> projects = const [],
    List<TodoHabit> habits = const [],
    List<TodoReward> rewards = const [],
    this.settings = const WorkspaceSettings(),
    Map<String, String> reviewNotes = const {},
  }) : tasks = List.unmodifiable(tasks),
       projects = List.unmodifiable(projects),
       habits = List.unmodifiable(habits),
       rewards = List.unmodifiable(rewards),
       reviewNotes = Map.unmodifiable(reviewNotes);
  factory Workspace.empty() => Workspace();
  factory Workspace.fromJson(Object? value) {
    final j = _object(value);
    if (j['schemaVersion'] != 1 ||
        j['revision'] is! int ||
        (j['revision'] as int) < 0 ||
        j['tasks'] is! List ||
        j['projects'] is! List) {
      throw const FormatException('本地工作区版本或格式无法读取，未覆盖原数据');
    }
    final rawHabits = j['habits'];
    if (rawHabits != null && rawHabits is! List) {
      throw const FormatException('本地习惯数据格式无效，未覆盖原数据');
    }
    final rawRewards = j['rewards'];
    if (rawRewards != null && rawRewards is! List) {
      throw const FormatException('本地奖励数据格式无效，未覆盖原数据');
    }
    final notes = _object(j['reviewNotes'] ?? <String, dynamic>{});
    if (notes.entries.any((e) => !validDay(e.key) || e.value is! String)) {
      throw const FormatException('每日回顾格式无效');
    }
    final workspace = Workspace(
      reviewNotes: notes.cast<String, String>(),
      revision: j['revision'] as int,
      tasks: (j['tasks'] as List).map(TodoTask.fromJson).toList(),
      projects: (j['projects'] as List).map(TodoProject.fromJson).toList(),
      habits: rawHabits == null
          ? const []
          : (rawHabits as List).map(TodoHabit.fromJson).toList(),
      rewards: rawRewards == null
          ? const []
          : (rawRewards as List).map(TodoReward.fromJson).toList(),
      settings: WorkspaceSettings.fromJson(j['settings']),
    );
    validateWorkspace(workspace);
    return workspace;
  }
  TodoTask? task(String id) => tasks.where((t) => t.id == id).firstOrNull;
  TodoProject? project(String? id) =>
      projects.where((p) => p.id == id).firstOrNull;
  TodoHabit? habit(String? id) => habits.where((h) => h.id == id).firstOrNull;
  TodoReward? reward(String? id) =>
      rewards.where((r) => r.id == id).firstOrNull;
  Workspace copyWith({
    int? revision,
    List<TodoTask>? tasks,
    List<TodoProject>? projects,
    List<TodoHabit>? habits,
    List<TodoReward>? rewards,
    WorkspaceSettings? settings,
    Map<String, String>? reviewNotes,
  }) => Workspace(
    revision: revision ?? this.revision,
    tasks: tasks ?? this.tasks,
    projects: projects ?? this.projects,
    habits: habits ?? this.habits,
    rewards: rewards ?? this.rewards,
    reviewNotes: reviewNotes ?? this.reviewNotes,
    settings: settings ?? this.settings,
  );
  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'revision': revision,
    'projects': projects.map((p) => p.toJson()).toList(),
    'tasks': tasks.map((t) => t.toJson()).toList(),
    if (habits.isNotEmpty) 'habits': habits.map((h) => h.toJson()).toList(),
    if (rewards.isNotEmpty) 'rewards': rewards.map((r) => r.toJson()).toList(),
    'settings': settings.toJson(),
    if (reviewNotes.isNotEmpty) 'reviewNotes': reviewNotes,
  };
}

bool validDay(String day) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) return false;
  final date = DateTime.tryParse(day);
  return date != null && localDay(date) == day;
}

bool _validInstant(String value) =>
    RegExp(r'^\d{4}-\d{2}-\d{2}T.+(?:Z|[+-]\d{2}:\d{2})$').hasMatch(value) &&
    DateTime.tryParse(value) != null;

String derivedStageStatus(List<TodoTask> children) =>
    children.every((t) => t.status == 'done')
    ? 'done'
    : children.any((t) => t.status != 'todo')
    ? 'doing'
    : 'todo';

void validateTask(TodoTask task) {
  if (task.id.isEmpty || task.title.trim().isEmpty)
    throw const FormatException('请填写任务标题');
  if (!['task', 'stage'].contains(task.kind) ||
      !['todo', 'doing', 'done'].contains(task.status) ||
      !['work', 'study', 'life', 'entertainment'].contains(task.category))
    throw const FormatException('任务类型或状态无效');
  for (final day in [task.scheduledOn, task.startOn, task.dueOn]) {
    if (day != null && !validDay(day)) throw const FormatException('日期无效');
  }
  if (task.startOn != null &&
      task.dueOn != null &&
      task.startOn!.compareTo(task.dueOn!) > 0) {
    throw const FormatException('截止日期不能早于开始日期');
  }
  if (task.reminderAt != null && !_validInstant(task.reminderAt!))
    throw const FormatException('提醒时间无效');
  if (task.status == 'done'
      ? task.completedAt == null || !_validInstant(task.completedAt!)
      : task.completedAt != null) {
    throw const FormatException('完成状态与完成时间不一致');
  }
}

void validateHabit(TodoHabit habit) {
  if (habit.id.isEmpty || habit.title.trim().isEmpty) {
    throw const FormatException('请填写习惯标题');
  }
  if (habit.title.trim().length > 100) {
    throw const FormatException('习惯标题过长');
  }
  if (habit.note.length > 500) {
    throw const FormatException('习惯备注过长');
  }
  if (!['ocean', 'amber', 'terracotta', 'sage', 'lavender'].contains(habit.color) ||
      !['daily', 'weekdays', 'weekly'].contains(habit.frequency) ||
      !['active', 'paused', 'archived'].contains(habit.status)) {
    throw const FormatException('习惯配置无效');
  }
  if (habit.weeklyTarget < 1 || habit.weeklyTarget > 7) {
    throw const FormatException('每周目标天数须在 1 到 7 之间');
  }
  if (habit.checkins.length > 4000) {
    throw const FormatException('习惯打卡记录数量超出限制');
  }
  final seen = <String>{};
  for (final day in habit.checkins) {
    if (!validDay(day) || !seen.add(day)) {
      throw const FormatException('习惯打卡日期无效或重复');
    }
  }
}

void validateReward(TodoReward reward, Workspace state) {
  if (reward.id.isEmpty || reward.title.trim().isEmpty) {
    throw const FormatException('请填写心愿奖励内容');
  }
  if (reward.title.trim().length > 100) {
    throw const FormatException('奖励内容过长');
  }
  if (reward.note.length > 500) {
    throw const FormatException('奖励备注过长');
  }
  if (reward.targetTitle.length > 200) {
    throw const FormatException('绑定目标名称过长');
  }
  if (!['habit', 'project'].contains(reward.targetKind) ||
      !['active', 'redeemed'].contains(reward.status)) {
    throw const FormatException('心愿奖励配置无效');
  }
  if (reward.targetKind == 'habit') {
    if (reward.targetDays == null ||
        reward.targetDays! < 1 ||
        reward.targetDays! > 3650) {
      throw const FormatException('目标打卡天数须在 1 到 3650 之间');
    }
  } else if (reward.targetDays != null) {
    throw const FormatException('项目奖励不应设置目标天数');
  }
  if (reward.status == 'active') {
    if (reward.targetId == null || reward.targetId!.isEmpty) {
      throw const FormatException('请选择心愿奖励绑定的目标');
    }
    if (reward.targetKind == 'habit' && state.habit(reward.targetId) == null) {
      throw const FormatException('奖励关联的习惯不存在');
    }
    if (reward.targetKind == 'project' &&
        state.project(reward.targetId) == null) {
      throw const FormatException('奖励关联的项目不存在');
    }
    if (reward.redeemedOn != null) {
      throw const FormatException('未兑现的奖励不能包含兑现日期');
    }
  } else {
    if (reward.redeemedOn == null || !validDay(reward.redeemedOn!)) {
      throw const FormatException('已兑现的奖励缺少有效兑现日期');
    }
  }
}

void validateWorkspace(Workspace state) {
  if (state.revision < 0 ||
      state.tasks.map((t) => t.id).toSet().length != state.tasks.length ||
      state.projects.map((p) => p.id).toSet().length != state.projects.length ||
      state.habits.map((h) => h.id).toSet().length != state.habits.length ||
      state.rewards.map((r) => r.id).toSet().length != state.rewards.length)
    throw const FormatException('本地数据存在重复ID或无效版本');
  for (final habit in state.habits) {
    validateHabit(habit);
  }
  for (final reward in state.rewards) {
    validateReward(reward, state);
  }
  for (final project in state.projects) {
    if (project.id.isEmpty ||
        project.title.trim().isEmpty ||
        ![
          'active',
          'paused',
          'completed',
          'archived',
        ].contains(project.status) ||
        !['house', 'lighthouse', 'garden'].contains(project.building) ||
        !['ocean', 'amber', 'terracotta', 'sage', 'lavender']
            .contains(project.color) ||
        project.notes.length > 10000)
      throw const FormatException('项目数据无效');
    if (project.startOn != null && !validDay(project.startOn!)) {
      throw const FormatException('项目开始日期无效');
    }
    if (project.dueOn != null && !validDay(project.dueOn!)) {
      throw const FormatException('项目截止日期无效');
    }
    if (project.startOn != null &&
        project.dueOn != null &&
        project.startOn!.compareTo(project.dueOn!) > 0) {
      throw const FormatException('项目截止日期不能早于开始日期');
    }
    if (project.status == 'completed' &&
        state.tasks.any(
          (t) => t.projectId == project.id && t.status != 'done',
        )) {
      throw const FormatException('已完成项目包含未完成任务');
    }
  }
  for (final task in state.tasks) {
    validateTask(task);
    if (task.projectId != null && state.project(task.projectId) == null)
      throw const FormatException('关联项目不存在');
    if (task.parentId != null) {
      final parent = state.task(task.parentId!);
      if (parent == null ||
          parent.kind != 'stage' ||
          parent.parentId != null ||
          task.kind != 'task' ||
          task.id == parent.id)
        throw const FormatException('只支持总任务下的一级子任务');
      if (parent.projectId != task.projectId)
        throw const FormatException('子任务必须与总任务属于同一项目');
    }
    final children = state.tasks.where((t) => t.parentId == task.id).toList();
    if (children.isNotEmpty &&
        (task.kind != 'stage' || task.status != derivedStageStatus(children))) {
      throw const FormatException('总任务状态与子任务不一致');
    }
  }
}
