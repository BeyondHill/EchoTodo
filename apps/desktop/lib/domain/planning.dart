import 'dart:math';
import 'models.dart';

String shiftMonth(String day, int offset) {
  final date = DateTime.parse(day);
  final month = DateTime(date.year, date.month + offset);
  return localDay(
    DateTime(
      month.year,
      month.month,
      min(date.day, DateTime(month.year, month.month + 1, 0).day),
    ),
  );
}

List<DateTime> monthDays(String day) {
  final date = DateTime.parse(day);
  final first = DateTime(date.year, date.month);
  final last = DateTime(date.year, date.month + 1, 0);
  final count = ((first.weekday - 1 + last.day) / 7).ceil() * 7;
  return List.generate(
    count,
    (i) => DateTime(date.year, date.month, i + 2 - first.weekday),
  );
}

const quadrantTitles = {
  'do': '重要且紧急',
  'plan': '重要不紧急',
  'handle': '紧急不重要',
  'defer': '不重要不紧急',
};
String quadrantOf(TodoTask task) => task.important
    ? (task.urgent ? 'do' : 'plan')
    : (task.urgent ? 'handle' : 'defer');
TodoTask moveToQuadrant(TodoTask task, String quadrant) {
  if (!quadrantTitles.containsKey(quadrant)) throw ArgumentError('未知象限');
  return task.copyWith(
    important: quadrant == 'do' || quadrant == 'plan',
    urgent: quadrant == 'do' || quadrant == 'handle',
  );
}
