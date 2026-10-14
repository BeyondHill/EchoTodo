import 'dart:math';
import 'models.dart';

class FocusSession {
  final String id, mode, status, title, category;
  final String? taskId;
  final int durationMs, elapsedMs;
  final DateTime? segmentStartedAt;
  const FocusSession({
    required this.id,
    required this.mode,
    required this.status,
    required this.title,
    required this.category,
    this.taskId,
    required this.durationMs,
    required this.elapsedMs,
    this.segmentStartedAt,
  });
  bool get active => status != 'completed';
  int elapsed(DateTime now) {
    final value =
        elapsedMs +
        (status == 'running'
            ? max<int>(0, now.difference(segmentStartedAt!).inMilliseconds)
            : 0);
    return mode == 'countup' ? value : min(durationMs, value);
  }

  int remaining(DateTime now) => max(0, durationMs - elapsed(now));
  FocusSession at(String status, DateTime now) => FocusSession(
    id: id,
    mode: mode,
    status: status,
    title: title,
    category: category,
    taskId: taskId,
    durationMs: durationMs,
    elapsedMs: elapsed(now),
    segmentStartedAt: status == 'running' ? now : null,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'mode': mode,
    'status': status,
    'title': title,
    'category': category,
    'taskId': taskId,
    'durationMs': durationMs,
    'elapsedMs': elapsedMs,
    'segmentStartedAt': segmentStartedAt?.toUtc().toIso8601String(),
  };
  factory FocusSession.fromJson(Object? value) {
    final j = _map(value);
    final mode = _enum(j, 'mode', ['focus', 'break', 'countup']);
    final status = _enum(j, 'status', ['running', 'paused', 'completed']);
    final duration = _int(j, 'durationMs');
    final elapsed = _int(j, 'elapsedMs');
    final segment = j['segmentStartedAt'] == null
        ? null
        : _date(j, 'segmentStartedAt');
    if ((status == 'running') != (segment != null) ||
        (mode != 'countup' &&
            (duration < 60000 || duration > 10800000 || elapsed > duration)) ||
        (mode == 'countup' && duration != 0))
      throw const FormatException('计时状态无效');
    return FocusSession(
      id: _text(j, 'id'),
      mode: mode,
      status: status,
      title: _text(j, 'title'),
      category: _enum(j, 'category', [
        'work',
        'study',
        'life',
        'entertainment',
        'rest',
      ]),
      taskId: j['taskId'] == null ? null : _text(j, 'taskId'),
      durationMs: duration,
      elapsedMs: elapsed,
      segmentStartedAt: segment,
    );
  }
}

class FocusRecord {
  final String id, mode, title, category;
  final String? taskId;
  final int durationMs;
  final DateTime completedAt;
  const FocusRecord({
    required this.id,
    required this.mode,
    required this.title,
    required this.category,
    this.taskId,
    required this.durationMs,
    required this.completedAt,
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'mode': mode,
    'title': title,
    'category': category,
    'taskId': taskId,
    'durationMs': durationMs,
    'completedAt': completedAt.toUtc().toIso8601String(),
  };
  factory FocusRecord.fromJson(Object? value) {
    final j = _map(value);
    final duration = _int(j, 'durationMs');
    if (duration == 0) throw const FormatException('计时记录时长无效');
    return FocusRecord(
      id: _text(j, 'id'),
      mode: _enum(j, 'mode', ['focus', 'countup']),
      title: _text(j, 'title'),
      category: _enum(j, 'category', [
        'work',
        'study',
        'life',
        'entertainment',
        'rest',
      ]),
      taskId: j['taskId'] == null ? null : _text(j, 'taskId'),
      durationMs: duration,
      completedAt: _date(j, 'completedAt'),
    );
  }
}

class FocusState {
  final int revision, focusMinutes, breakMinutes;
  final FocusSession? session;
  final List<FocusRecord> records;
  FocusState({
    this.revision = 0,
    this.focusMinutes = 25,
    this.breakMinutes = 5,
    this.session,
    List<FocusRecord> records = const [],
  }) : records = List.unmodifiable(records);
  factory FocusState.empty() => FocusState();
  bool get active => session?.active ?? false;
  FocusState copy({
    int? revision,
    int? focusMinutes,
    int? breakMinutes,
    FocusSession? session,
    bool clearSession = false,
    List<FocusRecord>? records,
  }) => FocusState(
    revision: revision ?? this.revision,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    breakMinutes: breakMinutes ?? this.breakMinutes,
    session: clearSession ? null : session ?? this.session,
    records: records ?? this.records,
  );
  FocusState settings(int focus, int rest) {
    if (active) throw StateError('请先结束当前计时');
    if (focus < 1 || focus > 180 || rest < 1 || rest > 60)
      throw StateError('专注 1–180 分钟，休息 1–60 分钟');
    return copy(focusMinutes: focus, breakMinutes: rest);
  }

  FocusState start(String mode, DateTime now, {TodoTask? task}) {
    if (active) throw StateError('请先结束当前计时');
    if (!['focus', 'break', 'countup'].contains(mode))
      throw ArgumentError('未知计时模式');
    if (task?.status == 'done') throw StateError('请选择未完成的任务');
    return copy(
      session: FocusSession(
        id: newId(),
        mode: mode,
        status: 'running',
        title: mode == 'break' ? '短休息' : task?.title ?? '自由专注',
        category: mode == 'break' ? 'rest' : task?.category ?? 'work',
        taskId: mode == 'break' ? null : task?.id,
        durationMs: mode == 'countup'
            ? 0
            : (mode == 'break' ? breakMinutes : focusMinutes) * 60000,
        elapsedMs: 0,
        segmentStartedAt: now,
      ),
    );
  }

  FocusState pause(DateTime now) {
    final settled = settle(now);
    if (settled.session?.status != 'running') return settled;
    return settled.copy(session: settled.session!.at('paused', now));
  }

  FocusState resume(DateTime now) => session?.status == 'paused'
      ? copy(session: session!.at('running', now))
      : this;
  FocusState settle(DateTime now) {
    final s = session;
    if (s == null ||
        s.status != 'running' ||
        s.mode == 'countup' ||
        s.remaining(now) > 0)
      return this;
    final ended = s.segmentStartedAt!.add(
      Duration(milliseconds: s.durationMs - s.elapsedMs),
    );
    return _finish(ended, record: s.mode == 'focus');
  }

  FocusState stop(DateTime now) {
    final settled = settle(now);
    final s = settled.session;
    if (s == null || !s.active) return settled;
    if (s.mode == 'countup' ||
        (s.mode == 'focus' && s.category == 'entertainment'))
      return settled._finish(now, record: true);
    return settled.copy(clearSession: true);
  }

  FocusState _finish(DateTime now, {required bool record}) {
    final s = session!;
    final elapsed = s.elapsed(now);
    return copy(
      session: s.at('completed', now),
      records: [
        ...records,
        if (record && elapsed > 0 && !records.any((r) => r.id == s.id))
          FocusRecord(
            id: s.id,
            mode: s.mode,
            title: s.title,
            category: s.category,
            taskId: s.taskId,
            durationMs: elapsed,
            completedAt: now,
          ),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'revision': revision,
    'focusMinutes': focusMinutes,
    'breakMinutes': breakMinutes,
    'session': session?.toJson(),
    'records': records.map((r) => r.toJson()).toList(),
  };
  factory FocusState.fromJson(Object? value) {
    final j = _map(value);
    if (j['schemaVersion'] != 1 || j['records'] is! List)
      throw const FormatException('专注数据格式无效');
    final focus = _int(j, 'focusMinutes'), rest = _int(j, 'breakMinutes');
    if (focus < 1 || focus > 180 || rest < 1 || rest > 60)
      throw const FormatException('专注设置无效');
    final records = (j['records'] as List).map(FocusRecord.fromJson).toList();
    if (records.map((r) => r.id).toSet().length != records.length)
      throw const FormatException('专注记录重复');
    return FocusState(
      revision: _int(j, 'revision'),
      focusMinutes: focus,
      breakMinutes: rest,
      session: j['session'] == null
          ? null
          : FocusSession.fromJson(j['session']),
      records: records,
    );
  }
}

Map<String, dynamic> _map(Object? value) {
  if (value is! Map<String, dynamic>) throw const FormatException('专注数据格式无效');
  return value;
}

String _text(Map<String, dynamic> j, String key) {
  if (j[key] is! String) throw FormatException('专注字段 $key 无效');
  return j[key] as String;
}

int _int(Map<String, dynamic> j, String key) {
  if (j[key] is! int || (j[key] as int) < 0)
    throw FormatException('专注字段 $key 无效');
  return j[key] as int;
}

String _enum(Map<String, dynamic> j, String key, List<String> values) {
  final value = _text(j, key);
  if (!values.contains(value)) throw FormatException('专注字段 $key 无效');
  return value;
}

DateTime _date(Map<String, dynamic> j, String key) {
  final value = DateTime.tryParse(_text(j, key));
  if (value == null) throw FormatException('专注字段 $key 无效');
  return value;
}
