import 'models.dart';

const repeats = {
  'none': '不重复',
  'daily': '每天',
  'weekday': '工作日（周一至周五）',
  'weekly': '每周',
  'custom': '每隔几天',
};

DateTime _calendarDay(String day) => DateTime.parse('${day}T00:00:00Z');

String shiftDay(String day, int offset) {
  final date = _calendarDay(day).add(Duration(days: offset));
  if (date.year < 1 || date.year > 9999) throw const FormatException('日期超出范围');
  return localDay(date);
}

List<String> repeatDates(
  String day,
  String frequency,
  int count, [
  int interval = 2,
]) {
  if (!validDay(day)) throw const FormatException('请先选择安排日期');
  if (frequency == 'none') return [day];
  if (count < 2 || count > 52) throw const FormatException('总次数应为 2 到 52 次');
  final step = frequency == 'weekly'
      ? 7
      : frequency == 'custom'
      ? interval
      : 1;
  if (step < 1 || step > 365) throw const FormatException('间隔应为 1 到 365 天');
  final dates = <String>[];
  var date = day;
  while (dates.length < count) {
    if (frequency == 'weekday' && _calendarDay(date).weekday > 5) {
      if (date == day) throw const FormatException('首次安排请选择周一至周五');
    } else {
      dates.add(date);
    }
    if (dates.length < count) date = shiftDay(date, step);
  }
  return dates;
}

Workspace addSeries(
  Workspace state,
  TodoTask first,
  String frequency,
  int count, [
  int interval = 2,
]) {
  if (first.kind != 'task' ||
      first.parentId != null ||
      first.status == 'done' ||
      first.scheduledOn == null) {
    throw const FormatException('请为新建的普通任务选择安排日期');
  }
  if (state.task(first.id) != null) throw StateError('这组任务已经保存');
  final dates = repeatDates(first.scheduledOn!, frequency, count, interval);
  if (state.tasks.length + dates.length > 5000)
    throw const FormatException('超出 5000 件任务上限，请减少次数');
  final start = _calendarDay(dates.first);
  final time = first.reminderAt == null
      ? null
      : DateTime.parse(first.reminderAt!).toLocal();
  final original = first.copyWith(title: first.title.trim());
  final tasks = [...state.tasks, original];
  for (final day in dates.skip(1)) {
    final delta = _calendarDay(day).difference(start).inDays;
    // Reconstruct local time across daylight saving changes.
    final reminder = time == null
        ? null
        : DateTime(
            time.year,
            time.month,
            time.day + delta,
            time.hour,
            time.minute,
            time.second,
            time.millisecond,
            time.microsecond,
          );
    tasks.add(
      TodoTask.fromJson({
        ...original.toJson(),
        'id': newId(),
        'status': 'todo',
        'completedAt': null,
        'scheduledOn': day,
        'startOn': first.startOn == null
            ? null
            : shiftDay(first.startOn!, delta),
        'dueOn': first.dueOn == null ? null : shiftDay(first.dueOn!, delta),
        'reminderAt': reminder?.toUtc().toIso8601String(),
      }),
    );
  }
  final result = state.copyWith(tasks: tasks);
  validateWorkspace(result);
  return result;
}

String reminderLabel(String instant) {
  final date = DateTime.parse(instant).toLocal();
  return "${localDay(date)} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";
}

List<TodoTask> dueReminders(List<TodoTask> tasks, DateTime now) {
  final due = tasks
      .where(
        (t) =>
            t.status != 'done' &&
            t.reminderAt != null &&
            !DateTime.parse(t.reminderAt!).isAfter(now),
      )
      .toList();
  due.sort(
    (a, b) =>
        DateTime.parse(a.reminderAt!).compareTo(DateTime.parse(b.reminderAt!)),
  );
  return due;
}

Workspace respondToReminder(Workspace state, TodoTask shown, DateTime? next) {
  final current = state.task(shown.id);
  if (current == null ||
      current.reminderAt == null ||
      current.reminderAt != shown.reminderAt ||
      current.status == 'done')
    throw StateError('提醒已更新，请核对后重试');
  return state.copyWith(
    tasks: state.tasks
        .map(
          (t) => t == current
              ? t.copyWith(reminderAt: next?.toUtc().toIso8601String())
              : t,
        )
        .toList(),
  );
}

({List<TodoProject> projects, List<TodoTask> tasks}) searchWorkspace(
  Workspace state,
  String query,
) {
  final term = query.trim().toLowerCase();
  if (term.isEmpty) return (projects: <TodoProject>[], tasks: <TodoTask>[]);
  bool matches(String text) => text.toLowerCase().contains(term);
  final projects = state.projects
      .where((p) => matches(p.title) || matches(p.description))
      .toList();
  final ids = projects.map((p) => p.id).toSet();
  final tasks = state.tasks
      .where(
        (t) =>
            matches(t.title) ||
            matches(t.nextStep) ||
            matches(t.description) ||
            ids.contains(t.projectId),
      )
      .toList();
  return (projects: projects, tasks: tasks);
}

({List<TodoTask> completed, List<TodoTask> pending, List<TodoTask> tomorrow})
dailyReview(List<TodoTask> tasks, String day) {
  final parents = tasks.map((t) => t.parentId).toSet();
  final next = shiftDay(day, 1);
  final completed = <TodoTask>[],
      pending = <TodoTask>[],
      tomorrow = <TodoTask>[];
  for (final task in tasks) {
    if (parents.contains(task.id)) continue;
    if (task.status == 'done') {
      if (task.completedAt != null &&
          localDay(DateTime.parse(task.completedAt!).toLocal()) == day)
        completed.add(task);
      continue;
    }
    final from = task.scheduledOn ?? task.startOn;
    final through = task.scheduledOn ?? task.dueOn;
    if (from == null || through == null) continue;
    if (from.compareTo(day) <= 0 && day.compareTo(through) <= 0)
      pending.add(task);
    if (from.compareTo(next) <= 0 && next.compareTo(through) <= 0)
      tomorrow.add(task);
  }
  return (completed: completed, pending: pending, tomorrow: tomorrow);
}
