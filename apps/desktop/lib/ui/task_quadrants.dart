import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planning.dart';
import 'journal_theme.dart';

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
                    return Paper(
                      color: candidates.isNotEmpty
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Journal.paper,
                      shadow: false,
                      padding: EdgeInsets.zero,
                      border: const Color(0xffb5b6a9),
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
                                Expanded(
                                  child: Text(
                                    entry.value,
                                    style: Journal.heading(21),
                                  ),
                                ),
                                Text(
                                  '${group.length} 件',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Journal.muted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Container(
                              height: 3,
                              color: const {
                                'do': Color(0xffe1a39b),
                                'plan': Color(0xffb4c696),
                                'handle': Color(0xffe8d391),
                                'defer': Color(0xffc6bfdc),
                              }[entry.key],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              const {
                                'do': '优先处理',
                                'plan': '留时间，持续推进',
                                'handle': '集中处理，减少打断',
                                'defer': '默认归类，可稍后判断',
                              }[entry.key]!,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Journal.muted,
                              ),
                            ),
                            if (group.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text('暂无任务 · 可拖入任务'),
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
                                        child: const Tooltip(
                                          message: '拖到其他象限',
                                          child: Padding(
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
                                        tooltip: '移到象限',
                                        enabled: !busy,
                                        onSelected: (value) =>
                                            onMove(task, value),
                                        itemBuilder: (_) => [
                                          for (final e
                                              in quadrantTitles.entries)
                                            PopupMenuItem(
                                              value: e.key,
                                              child: Text(e.value),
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
