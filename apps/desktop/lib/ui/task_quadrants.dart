import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planning.dart';
import '../i18n/app_locale.dart';
import 'journal_theme.dart';

String _quadrantTitle(String key, String fallback) => switch (key) {
  'do' => dtr('重要且紧急', 'Important & Urgent', '重要かつ緊急', '중요하고 긴급함'),
  'plan' => dtr('重要不紧急', 'Important, Not Urgent', '重要だが緊急でない', '중요하지만 급하지 않음'),
  'handle' => dtr('紧急不重要', 'Urgent, Not Important', '緊急だが重要でない', '긴급하지만 덜 중요함'),
  'defer' => dtr('不重要不紧急', 'Neither Urgent nor Important', '重要でも緊急でもない', '덜 중요하고 급하지 않음'),
  _ => fallback,
};

String _quadrantHint(String key) => switch (key) {
  'do' => dtr('优先处理', 'Tackle first', '最優先で取り組む', '우선 처리'),
  'plan' => dtr('留时间，持续推进', 'Set aside time and make steady progress', '時間を確保して着実に進める', '시간을 두고 꾸준히 추진'),
  'handle' => dtr('集中处理，减少打断', 'Batch together to reduce interruptions', 'まとめて片付け、中断を減らす', '모아서 처리해 흐름 끊김 줄이기'),
  'defer' => dtr('默认归类，可稍后判断', 'Default bucket — decide later', '既定の分類・あとで判断', '기본 분류 · 나중에 판단'),
  _ => '',
};

class TaskQuadrants extends StatelessWidget {
  final List<TodoTask> tasks;
  final bool busy;
  final Widget Function(TodoTask) taskBuilder;
  final void Function(TodoTask, String) onMove;
  const TaskQuadrants({
    super.key,
    required this.tasks,
    required this.busy,
    required this.taskBuilder,
    required this.onMove,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth < 650 ? box.maxWidth : (box.maxWidth - 16) / 2;
      return SingleChildScrollView(
        child: Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final entry in quadrantTitles.entries)
              SizedBox(
                width: width,
                child: DragTarget<String>(
                  key: Key('quadrant-${entry.key}'),
                  onWillAcceptWithDetails: (details) =>
                      !busy &&
                      tasks.any(
                        (t) =>
                            t.id == details.data && quadrantOf(t) != entry.key,
                      ),
                  onAcceptWithDetails: (details) {
                    if (busy) return;
                    final task = tasks
                        .where((t) => t.id == details.data)
                        .firstOrNull;
                    if (task != null) onMove(task, entry.key);
                  },
                  builder: (context, candidates, rejected) {
                    final group = tasks
                        .where((t) => quadrantOf(t) == entry.key)
                        .toList();
                    final accent = const {
                      'do': Color(0xffc96556),
                      'plan': Color(0xff627dc3),
                      'handle': Color(0xffcca045),
                      'defer': Color(0xff9484ba),
                    }[entry.key]!;
                    return Paper(
                      color: candidates.isNotEmpty
                          ? Theme.of(context).colorScheme.primaryContainer
                          : context.palette.surface,
                      shadow: false,
                      padding: EdgeInsets.zero,
                      border: candidates.isNotEmpty
                          ? context.palette.primary
                          : context.palette.outlineVariant,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.circle, size: 10, color: accent),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _quadrantTitle(entry.key, entry.value),
                                    style: Journal.heading(17),
                                  ),
                                ),
                                Text(
                                  dtr(
                                    '${group.length} 件',
                                    '${group.length} items',
                                    '${group.length} 件',
                                    '${group.length}개',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.muted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _quadrantHint(entry.key),
                              style: TextStyle(
                                fontSize: 12,
                                color: context.muted,
                              ),
                            ),
                            if (group.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  dtr('拖动任务到这里', 'Drag tasks here', 'ここにタスクをドラッグ', '여기로 할 일을 끌어오세요'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            for (final task in group)
                              Column(
                                children: [
                                  Row(
                                    children: [
                                      Draggable<String>(
                                        key: Key('drag-${task.id}'),
                                        data: task.id,
                                        maxSimultaneousDrags: busy ? 0 : 1,
                                        feedback: Material(
                                          elevation: 4,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Text(task.title),
                                          ),
                                        ),
                                        child: Tooltip(
                                          message: dtr(
                                            '拖到其他象限',
                                            'Drag to another quadrant',
                                            '他の象限へドラッグ',
                                            '다른 사분면으로 이동',
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.all(8),
                                            child: Icon(
                                              Icons.drag_indicator,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      PopupMenuButton<String>(
                                        key: Key('move-${task.id}'),
                                        tooltip: dtr(
                                          '移到象限',
                                          'Move to quadrant',
                                          '象限を移動',
                                          '사분면 이동',
                                        ),
                                        enabled: !busy,
                                        onSelected: (value) =>
                                            onMove(task, value),
                                        itemBuilder: (_) => [
                                          for (final e
                                              in quadrantTitles.entries)
                                            PopupMenuItem(
                                              value: e.key,
                                              child: Text(
                                                _quadrantTitle(e.key, e.value),
                                              ),
                                            ),
                                        ],
                                        icon: const Icon(
                                          Icons.open_with,
                                          size: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                  taskBuilder(task),
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      );
    },
  );
}
