import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/workspace_rules.dart';
import '../domain/planning.dart';
import '../state/workspace_controller.dart';
import 'task_editor.dart';
import 'project_editor.dart';
import 'month_calendar.dart';
import 'task_quadrants.dart';
import 'focus_page.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'sketch_art.dart';

class WorkspacePage extends StatefulWidget {
  final WorkspaceController controller;
  const WorkspacePage({super.key, required this.controller});
  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<WorkspacePage>
    with WidgetsBindingObserver {
  final _quickTitle = TextEditingController();
  String _view = 'today';
  String _layout = 'list';
  late String _selectedOn;
  late String _dayOn;
  String? _projectId;
  late String _today;
  late final Timer _clock;
  bool _dialogOpen = false;
  WorkspaceController get _controller => widget.controller;
  TodoProject? get _project => _controller.state.project(_projectId);
  bool get _busy =>
      _controller.saving ||
      _controller.loading ||
      _controller.closing ||
      !_controller.ready;
  static const _titles = {
    'today': '今天',
    'all': '全部任务',
    'future': '未来安排',
    'inbox': '待安排',
    'done': '已完成',
    'projects': '项目管理',
    'focus': '番茄钟',
  };

  @override
  void initState() {
    super.initState();
    _today = localDay(DateTime.now());
    _selectedOn = _today;
    _dayOn = _today;
    _clock = Timer.periodic(const Duration(seconds: 30), (_) => _refreshDay());
    WidgetsBinding.instance.addObserver(this);
  }

  void _refreshDay() {
    final day = localDay(DateTime.now());
    if (mounted && day != _today)
      setState(() {
        if (_dayOn == _today) _dayOn = day;
        _today = day;
      });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshDay();
  }

  @override
  void dispose() {
    _clock.cancel();
    _quickTitle.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _openTask({TodoTask? task, TodoTask? parent}) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TaskEditor(
          controller: _controller,
          task: task,
          parent: parent,
          projectId: _view == 'project' ? _projectId : null,
          scheduledOn: _newTaskDay,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openProject([TodoProject? project]) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      final id = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            ProjectEditor(controller: _controller, project: project),
      );
      if (id != null && mounted)
        setState(() {
          _view = 'project';
          _projectId = id;
        });
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _quickAdd() async {
    if (_busy || _quickTitle.text.trim().isEmpty) return;
    final task = TodoTask(
      id: newId(),
      title: _quickTitle.text,
      projectId: _view == 'project' ? _projectId : null,
      scheduledOn: _newTaskDay,
    );
    final saved = await _controller.mutate(
      (state) => WorkspaceRules.upsertTask(state, task, DateTime.now()),
    );
    if (saved && mounted) _quickTitle.clear();
  }

  Future<void> _toggle(TodoTask task) => _controller
      .mutate(
        (state) => WorkspaceRules.complete(
          state,
          task.id,
          task.status != 'done',
          DateTime.now(),
        ),
      )
      .then((_) {});

  String? get _newTaskDay => _view == 'today'
      ? _dayOn
      : _view == 'future' && _layout == 'calendar'
      ? _selectedOn
      : null;

  Future<void> _moveTask(TodoTask task, String quadrant) async {
    if (_busy) return;
    await _controller.mutate((state) {
      final current = state.task(task.id);
      if (current == null || quadrantOf(current) == quadrant) return state;
      return WorkspaceRules.upsertTask(
        state,
        moveToQuadrant(current, quadrant),
        DateTime.now(),
      );
    });
  }

  Widget _layouts() => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Wrap(
      spacing: 18,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ViewSwitch(
          options: {
            'list': '清单',
            'quadrants': '四象限',
            if (_view == 'future') 'calendar': '月历',
          },
          value: _layout == 'calendar' && _view != 'future' ? 'list' : _layout,
          enabled: !_busy,
          onChanged: (value) => setState(() => _layout = value),
        ),
        Text(
          _layout == 'quadrants'
              ? '按当前清单范围自动归类。'
              : _layout == 'calendar' && _view == 'future'
              ? '查看整月安排，包含完成记录。'
              : '同一批任务，可按清单或四象限查看。',
          style: const TextStyle(fontSize: 12, color: Journal.muted),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Shortcuts(
    shortcuts: const {
      SingleActivator(LogicalKeyboardKey.keyN, control: true): _NewTaskIntent(),
      SingleActivator(LogicalKeyboardKey.keyN, meta: true): _NewTaskIntent(),
    },
    child: Actions(
      actions: {
        _NewTaskIntent: CallbackAction<_NewTaskIntent>(
          onInvoke: (_) {
            unawaited(_openTask());
            return null;
          },
        ),
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: Listenable.merge([_controller, _controller.focus]),
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 700;
              return Scaffold(
                body: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: compact ? 64 : 210,
                      child: _sidebar(compact),
                    ),
                    const DashedRule(vertical: true, color: Color(0xffd9d9d0)),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          compact
                              ? 18
                              : (constraints.maxWidth * .036).clamp(22, 68),
                          28,
                          compact
                              ? 18
                              : (constraints.maxWidth * .036).clamp(22, 68),
                          22,
                        ),
                        child: _ScrollableSheet(
                          key: ValueKey(_view),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '个人工作区',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Journal.muted,
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: Color(0xff8e9d5d),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    _controller.saving ||
                                            _controller.focus.saving
                                        ? '正在保存…'
                                        : '数据保存在本机',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 17),
                              const DashedRule(),
                              const SizedBox(height: 28),
                              if (_controller.error != null) _errorBanner(),
                              if (_controller.focus.error != null &&
                                  _view != 'focus')
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: Card(
                                    key: const Key('focus-storage-error'),
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.errorContainer,
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Wrap(
                                        spacing: 12,
                                        runSpacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(_controller.focus.error!),
                                          TextButton(
                                            onPressed:
                                                _controller.focus.saving ||
                                                    _controller.focus.loading
                                                ? null
                                                : _controller.focus.retry,
                                            child: Text(
                                              _controller.focus.ready
                                                  ? '重试专注保存'
                                                  : '重试专注读取',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              if (!_controller.ready)
                                Expanded(
                                  child: Center(
                                    child: _controller.loading
                                        ? const CircularProgressIndicator()
                                        : const Text(
                                            '暂时无法读取本地数据。\n原有记录未被覆盖。',
                                            textAlign: TextAlign.center,
                                          ),
                                  ),
                                )
                              else ...[
                                _heading(),
                                const SizedBox(height: 25),
                                if (_view == 'today') ...[
                                  WeekStrip(
                                    day: _dayOn,
                                    today: _today,
                                    enabled: !_busy,
                                    onSelect: (day) =>
                                        setState(() => _dayOn = day),
                                    onCalendar: () => setState(() {
                                      _view = 'future';
                                      _layout = 'calendar';
                                      _selectedOn = _dayOn;
                                    }),
                                  ),
                                  const SizedBox(height: 26),
                                ],
                                if (_view != 'projects' &&
                                    _view != 'focus') ...[
                                  _layouts(),
                                ],
                                Expanded(
                                  child: _view == 'projects'
                                      ? _projectList()
                                      : _view == 'focus'
                                      ? FocusPage(controller: _controller)
                                      : Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  _capture(),
                                                  const SizedBox(height: 7),
                                                  Expanded(
                                                    child: _taskContent(),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (_view == 'today' &&
                                                _layout != 'quadrants' &&
                                                constraints.maxWidth >
                                                    1100) ...[
                                              const SizedBox(width: 44),
                                              SizedBox(
                                                width: 266,
                                                child: TodayRail(
                                                  tasks: WorkspaceRules.select(
                                                    _controller.state,
                                                    'today',
                                                    _dayOn,
                                                  ),
                                                  state: _controller.state,
                                                  isToday: _dayOn == _today,
                                                  busy: _busy,
                                                  onInbox: () => setState(
                                                    () => _view = 'inbox',
                                                  ),
                                                  onNewProject: () =>
                                                      _openProject(),
                                                  onProject: (p) =>
                                                      setState(() {
                                                        _view = 'project';
                                                        _projectId = p.id;
                                                      }),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                ),
                              ],
                              const SizedBox(height: 22),
                              const DashedRule(),
                              const SizedBox(height: 14),
                              const Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 16,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    '无需账号 · 不上传任务数据',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Journal.muted,
                                    ),
                                  ),
                                  Text(
                                    '试用阶段，重要事项请另留副本',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Journal.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _sidebar(bool compact) => Material(
    color: Journal.sidebar,
    child: Padding(
      padding: EdgeInsets.fromLTRB(compact ? 8 : 20, 28, compact ? 8 : 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact)
            const Center(child: SketchArt(kind: 'sprout', width: 48))
          else
            Row(
              children: [
                const SketchArt(kind: 'sprout', width: 48),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Taskloom', style: Journal.heading(25)),
                      const Text(
                        '记下事情，逐件完成',
                        style: TextStyle(fontSize: 10, color: Journal.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 34),
          if (!compact)
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 10),
              child: Text(
                '清单',
                style: TextStyle(fontSize: 11, color: Journal.muted),
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _nav('today', Icons.access_time, compact),
                _nav('all', Icons.format_list_bulleted, compact),
                _nav('future', Icons.calendar_today_outlined, compact),
                _nav('inbox', Icons.inbox_outlined, compact),
                _nav('done', Icons.check, compact),
                const SizedBox(height: 12),
                _nav('focus', Icons.timer_outlined, compact),
                const SizedBox(height: 28),
                if (!compact)
                  const Padding(
                    padding: EdgeInsets.only(left: 12, bottom: 10),
                    child: Text(
                      '项目',
                      style: TextStyle(fontSize: 11, color: Journal.muted),
                    ),
                  ),
                _nav('projects', Icons.folder_outlined, compact),
                if (!compact) ...[
                  for (final project in _controller.state.projects.where(
                    (p) => p.status != 'archived',
                  ))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(7),
                        onTap: () => setState(() {
                          _view = 'project';
                          _projectId = project.id;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color:
                                _view == 'project' && _projectId == project.id
                                ? const Color(0xffedf1dc)
                                : null,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Row(
                            children: [
                              Transform.rotate(
                                angle: -.15,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: project.building == 'garden'
                                        ? const Color(0xffbfce8a)
                                        : project.building == 'lighthouse'
                                        ? const Color(0xffbacbd0)
                                        : const Color(0xffdfc68a),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  project.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xff64655e),
                                  ),
                                ),
                              ),
                              if (project.status == 'paused')
                                const Text(
                                  '暂歇',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Journal.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_controller.state.projects.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        '暂无项目',
                        style: TextStyle(fontSize: 12, color: Journal.muted),
                      ),
                    ),
                ],
              ],
            ),
          ),
          if (!compact)
            const Padding(
              padding: EdgeInsets.only(top: 28),
              child: Text(
                'Taskloom · 本地版',
                style: TextStyle(fontSize: 10, color: Journal.muted),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _nav(String view, IconData icon, bool compact) {
    final selected = _view == view;
    final inbox = view == 'inbox'
        ? WorkspaceRules.select(_controller.state, 'inbox', _today).length
        : 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Tooltip(
        message: compact ? _titles[view]! : '',
        child: InkWell(
          key: Key('nav-$view'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() {
            _view = view;
            _projectId = null;
          }),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 8 : 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: selected ? const Color(0xfffff7db) : null,
              border: Border.all(
                color: selected ? Journal.pencil : Colors.transparent,
                width: 1.4,
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(8),
                topRight: Radius.circular(12),
                bottomLeft: Radius.circular(7),
                bottomRight: Radius.circular(9),
              ),
              boxShadow: selected
                  ? const [
                      BoxShadow(color: Color(0xffeee7ce), offset: Offset(2, 2)),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: compact
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: selected ? Journal.ink : const Color(0xff60615a),
                ),
                if (!compact) ...[
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      _titles[view]!,
                      style: TextStyle(
                        fontSize: 14,
                        color: selected ? Journal.ink : const Color(0xff60615a),
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  if (inbox > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xfff1e0a1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        '$inbox',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorBanner() => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Material(
      key: const Key('storage-error'),
      color: Theme.of(context).colorScheme.errorContainer,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(child: Text(_controller.error!)),
            TextButton(
              onPressed: _controller.saving || _controller.loading
                  ? null
                  : _controller.reload,
              child: const Text('重试读取'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _heading() {
    final date = DateTime.parse(_view == 'today' ? _dayOn : _today);
    final tasks = WorkspaceRules.select(_controller.state, 'today', _dayOn);
    final pending = tasks.where((t) => t.status != 'done').length;
    final title = _view == 'project'
        ? _project?.title ?? '项目不存在'
        : _view == 'today' && _dayOn != _today
        ? '${date.month}月${date.day}日'
        : _titles[_view]!;
    const captions = {
      'all': '跨日期、跨项目查看任务。',
      'future': '查看之后安排的任务。',
      'inbox': '尚未设置安排日期的任务。',
      'done': '查看完成记录，也可以撤回完成。',
      'focus': '计时帮你开始，任务是否完成仍由你决定。',
      'projects': '管理项目与阶段，逐件推进。',
    };
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 20,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _view == 'focus'
                  ? '给事情留一段专心的时间'
                  : '${date.month}月${date.day}日 星期${['一', '二', '三', '四', '五', '六', '日'][date.weekday - 1]}',
              style: const TextStyle(fontSize: 12, color: Journal.muted),
            ),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 18,
              runSpacing: 8,
              children: [
                JournalTitle(title),
                if (_view == 'today')
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xfff4f5ef),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      pending > 0
                          ? '$pending 件待完成'
                          : tasks.isEmpty
                          ? '尚未安排任务'
                          : '已全部完成',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
            if (_view != 'today')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _view == 'project'
                      ? _project?.description ?? '管理任务、阶段与下一步。'
                      : captions[_view] ?? '',
                  style: const TextStyle(fontSize: 13, color: Journal.muted),
                ),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_view == 'today' && _dayOn != _today)
              OutlinedButton(
                onPressed: () => setState(() => _dayOn = _today),
                child: const Text('回到今天'),
              ),
            if (_view == 'project' && _project != null)
              OutlinedButton(
                onPressed: _busy ? null : () => _openProject(_project),
                child: const Text('项目设置'),
              ),
            if (_view != 'focus')
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _view == 'projects' ? _openProject() : _openTask(),
                icon: const Icon(Icons.add, size: 16),
                label: Text(_view == 'projects' ? '新建项目' : '添加任务'),
              ),
            if (_view == 'focus')
              TextButton(
                onPressed: () => setState(() => _view = 'today'),
                child: const Text('回到清单 →'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _capture() {
    final completedProject =
        _view == 'project' && _project?.status == 'completed';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (completedProject)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('这个项目已完成。继续添加任务前，请在项目设置中恢复为“进行中”。'),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const Key('quick-title'),
                controller: _quickTitle,
                enabled: !_busy && !completedProject,
                maxLength: 200,
                style: const TextStyle(fontSize: 12),
                decoration: InputDecoration(
                  counterText: '',
                  prefixIcon: const Icon(
                    Icons.add,
                    size: 20,
                    color: Journal.muted,
                  ),
                  hintText: _newTaskDay != null
                      ? '记下一件要做的事，按 Enter 加入'
                      : '记一件事，稍后安排',
                ),
                onSubmitted: (_) => _quickAdd(),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 42,
              child: FilledButton(
                key: const Key('quick-add'),
                onPressed: _busy || completedProject ? null : _quickAdd,
                child: Text(
                  _view == 'today' && _dayOn == _today
                      ? '加入今天'
                      : _newTaskDay != null
                      ? '加入所选日期'
                      : '收进待安排',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _taskContent() {
    if (_view == 'future' && _layout == 'calendar') {
      final tasks = WorkspaceRules.select(
        _controller.state,
        'today',
        _selectedOn,
      );
      return ListView(
        key: const Key('calendar-content'),
        children: [
          MonthCalendar(
            selectedOn: _selectedOn,
            today: _today,
            tasks: _controller.state.tasks,
            busy: _busy,
            onSelect: (day) => setState(() => _selectedOn = day),
          ),
          const SizedBox(height: 24),
          Text(
            '$_selectedOn · ${tasks.length} 件任务',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('当天暂无任务，可在上方添加。'),
            ),
          ..._taskRows(tasks),
        ],
      );
    }
    final tasks = _view == 'project'
        ? _controller.state.tasks
              .where((t) => t.projectId == _projectId)
              .toList()
        : WorkspaceRules.select(
            _controller.state,
            _view,
            _view == 'today' ? _dayOn : _today,
          );
    final overdue = _view == 'today' && _dayOn == _today
        ? WorkspaceRules.select(_controller.state, 'overdue', _today)
        : <TodoTask>[];
    if (_layout == 'quadrants')
      return TaskQuadrants(
        tasks: [...tasks, ...overdue],
        busy: _busy,
        taskBuilder: _taskRow,
        onMove: (task, quadrant) => unawaited(_moveTask(task, quadrant)),
      );
    return ListView(
      children: [
        SectionHeading(
          _view == 'today'
              ? (_dayOn == _today ? '今日待办' : '当天待办')
              : _view == 'all'
              ? '全部任务'
              : _view == 'project'
              ? '项目任务'
              : _view == 'inbox'
              ? '待安排的事'
              : _view == 'done'
              ? '完成记录'
              : '未来安排',
          note: _view == 'today'
              ? '已完成 ${tasks.where((t) => t.status == 'done').length} / ${tasks.length}'
              : '${tasks.length} 件事',
        ),
        if (tasks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Text(
                  '这里还没有任务',
                  style: TextStyle(fontSize: 18, color: Journal.ink),
                ),
                SizedBox(height: 8),
                Text('一件一件记下，逐件完成。'),
              ],
            ),
          ),
        _ruledTasks(tasks),
        if (overdue.isNotEmpty) ...[
          const SizedBox(height: 28),
          SectionHeading('此前未完成', note: '${overdue.length} 件'),
          _ruledTasks(overdue),
        ],
      ],
    );
  }

  List<Widget> _taskRows(List<TodoTask> tasks) {
    final ids = tasks.map((t) => t.id).toSet();
    final ordered = <TodoTask>[];
    for (final task in tasks.where(
      (t) => t.parentId == null || !ids.contains(t.parentId),
    )) {
      ordered.add(task);
      ordered.addAll(tasks.where((t) => t.parentId == task.id));
    }
    return ordered.map(_taskRow).toList();
  }

  Widget _ruledTasks(List<TodoTask> tasks) => Container(
    margin: const EdgeInsets.only(left: 10),
    padding: const EdgeInsets.only(left: 14),
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: Color(0xffead6c9))),
    ),
    child: Column(children: _taskRows(tasks)),
  );

  Widget _taskRow(TodoTask task) {
    final state = _controller.state;
    final progress = WorkspaceRules.progress(state, task.id);
    final project = state.project(task.projectId);
    final badges = <String>[
      if (task.kind == 'stage')
        progress.total == 0
            ? '总任务'
            : '总任务 · ${progress.completed}/${progress.total} 子任务',
      if (task.parentId != null)
        '↳ ${state.task(task.parentId!)?.title ?? '总任务'}',
      const {
            'work': '工作',
            'study': '学习',
            'life': '生活',
            'entertainment': '娱乐',
          }[task.category] ??
          task.category,
      if (task.scheduledOn != null) '安排 ${task.scheduledOn}',
      if (task.dueOn != null) '截止 ${task.dueOn}',
      if (project != null && _view != 'project') project.title,
    ];
    return Padding(
      padding: EdgeInsets.only(left: task.parentId != null ? 20 : 0),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  key: Key('complete-${task.id}'),
                  value: task.status == 'done',
                  onChanged: _busy || progress.total > 0
                      ? null
                      : (_) => _toggle(task),
                ),
                Expanded(
                  child: InkWell(
                    onTap: _busy ? null : () => _openTask(task: task),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.7,
                              fontWeight: task.status == 'done'
                                  ? FontWeight.normal
                                  : FontWeight.w500,
                              color: task.status == 'done'
                                  ? const Color(0xff77786f)
                                  : Journal.ink,
                              decoration: task.status == 'done'
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          if (task.nextStep.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '↳ ${task.nextStep}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xff78654b),
                                ),
                              ),
                            ),
                          if (badges.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Wrap(
                                spacing: 10,
                                runSpacing: 5,
                                children: [
                                  if (task.important)
                                    _badge(
                                      '重要',
                                      const Color(0xfffff1bc),
                                      const Color(0xff75632e),
                                    ),
                                  if (task.urgent)
                                    _badge(
                                      '紧急',
                                      const Color(0xfffcece6),
                                      const Color(0xff925348),
                                    ),
                                  if (task.status == 'doing')
                                    _badge(
                                      '进行中',
                                      const Color(0xffeff3df),
                                      const Color(0xff52613d),
                                    ),
                                  for (final badge in badges)
                                    Text(
                                      badge,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Journal.muted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          if (progress.total > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: JournalProgress(
                                value: progress.completed / progress.total,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (task.kind == 'stage' && task.parentId == null)
                  IconButton(
                    key: Key('add-child-${task.id}'),
                    tooltip: '添加子任务',
                    onPressed: _busy ? null : () => _openTask(parent: task),
                    icon: const Icon(Icons.add, size: 20),
                  ),
                IconButton(
                  tooltip: '编辑任务',
                  onPressed: _busy ? null : () => _openTask(task: task),
                  icon: const Icon(Icons.more_horiz, size: 22),
                ),
              ],
            ),
          ),
          const DashedRule(color: Color(0xffdeded5)),
        ],
      ),
    );
  }

  Widget _badge(String label, Color background, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(3),
    ),
    child: Text(label, style: TextStyle(fontSize: 11, color: color)),
  );

  Widget _projectList() => ListView(
    children: [
      if (_controller.state.projects.isEmpty)
        const Padding(
          padding: EdgeInsets.all(40),
          child: Text('暂无项目。你也可以先记录独立待办。', textAlign: TextAlign.center),
        ),
      for (final project in _controller.state.projects)
        Card(
          child: ListTile(
            title: Text(project.title),
            subtitle: Text(
              '${const {'active': '进行中', 'paused': '暂歇', 'completed': '已完成', 'archived': '已归档'}[project.status]} · ${project.description}',
            ),
            onTap: () => setState(() {
              _view = 'project';
              _projectId = project.id;
            }),
            trailing: IconButton(
              tooltip: '项目设置',
              onPressed: _busy ? null : () => _openProject(project),
              icon: const Icon(Icons.tune),
            ),
          ),
        ),
    ],
  );
}

class _ScrollableSheet extends StatelessWidget {
  final Widget child;
  const _ScrollableSheet({super.key, required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxHeight < 740
        ? SingleChildScrollView(child: SizedBox(height: 740, child: child))
        : child,
  );
}

class _NewTaskIntent extends Intent {
  const _NewTaskIntent();
}
