import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/cloud_sync.dart';
import '../domain/focus.dart';
import '../domain/habits.dart';
import '../domain/lunar.dart';
import '../domain/projects.dart';
import '../domain/rewards.dart';
import '../domain/workspace_rules.dart';
import '../domain/planning.dart';
import '../domain/planner.dart';
import '../i18n/app_locale.dart';
import 'account_dialog.dart';
import 'echo_inbox_dialog.dart';
import 'floating_mini_view.dart';
import 'habits_page.dart';
import 'note_dialog.dart';
import 'project_views.dart';
import 'rewards_widgets.dart';
import 'teams_page.dart';
import 'window_chrome.dart';
import 'workspace_tools.dart';
import 'review_page.dart';
import '../state/app_updater.dart';
import '../state/workspace_controller.dart';
import 'task_editor.dart';
import 'project_editor.dart';
import 'month_calendar.dart';
import 'task_quadrants.dart';
import 'focus_page.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'coast_day.dart';
import 'journal_ink.dart';
import 'sketch_art.dart';

class WorkspacePage extends StatefulWidget {
  final WorkspaceController controller;
  final AppUpdateController? updater;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;
  final ValueChanged<AppLang?>? onLanguageChanged;
  const WorkspacePage({
    super.key,
    required this.controller,
    this.updater,
    this.themeMode = ThemeMode.system,
    this.onThemeChanged,
    this.onLanguageChanged,
  });
  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<WorkspacePage>
    with WidgetsBindingObserver {
  final _quickTitle = TextEditingController();
  final _quickFocus = FocusNode();
  String? _quickDayOverride;
  bool _quickImportant = false;
  String? _quickProjectOverride;
  bool _quickIgnoreDateShorthand = false;
  bool _quickIgnoreImportantShorthand = false;
  String _view = 'today';
  String _layout = 'list';
  String _projectStatusFilter = 'active';
  String? _pendingTeamId;
  String? _pendingTeamProjectId;
  late String _selectedOn;
  late String _dayOn;
  String? _projectId;
  String? _focusTaskId;
  String _allStatus = 'pending';
  String _allRange = 'all';
  String? _allProjectFilter;
  bool _allDoneExpanded = false;
  bool _projectDoneExpanded = false;
  final _collapsedGroups = <String>{'completed'};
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
  Map<String, String> get _titles => {
    'today': dtr('今天', 'Today', '今日', '오늘'),
    'all': dtr('全部任务', 'All Tasks', 'すべてのタスク', '전체 할 일'),
    'future': dtr('未来安排', 'Upcoming', '今後の予定', '다가오는 일정'),
    'inbox': dtr('待安排', 'Inbox', '未定ボックス', '대기함'),
    'done': dtr('已完成', 'Completed', '完了済み', '완료됨'),
    'projects': dtr('项目管理', 'Projects', 'プロジェクト', '프로젝트'),
    'habits': dtr('打卡', 'Habits', '習慣チェック', '습관 인증'),
    'teams': dtr('小队', 'Squads', '小隊チーム', '소대(팀)'),
    'focus': dtr('番茄钟', 'Pomodoro', 'ポモドーロ', '뽀모도로'),
    'review': dtr('每日回顾', 'Daily Review', '毎日の振り返り', '일일 회고'),
  };

  @override
  void initState() {
    super.initState();
    _today = localDay(DateTime.now());
    _selectedOn = _today;
    _dayOn = _today;
    _quickTitle.addListener(_onQuickInputChanged);
    _quickFocus.addListener(_onQuickFocusChanged);
    if (_controller.isLoggedIn) {
      unawaited(_controller.teams.refreshMyTasks(_today));
      unawaited(_controller.teams.refreshMyProjects(_today));
      unawaited(_controller.hall.refreshMine(_today));
      unawaited(_controller.refreshEchoInbox(day: _today));
    }
    NativeWindowBridge.onQuickCapture = () {
      if (mounted) unawaited(_openQuickCapture());
    };
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      _refreshDay();
      unawaited(_controller.syncFromCloud());
      if (_controller.isLoggedIn) {
        unawaited(_controller.teams.refreshMyTasks(_today));
        unawaited(_controller.hall.refreshMine(_today));
        unawaited(_controller.refreshEchoInbox(day: _today));
      }
    });
    WidgetsBinding.instance.addObserver(this);
  }

  void _selectDay(String day) {
    if (_dayOn == day) return;
    _dayOn = day;
    _collapsedGroups
      ..clear()
      ..add('completed');
  }

  void _refreshDay() {
    final day = localDay(DateTime.now());
    if (mounted && day != _today)
      setState(() {
        if (_dayOn == _today) _selectDay(day);
        _today = day;
      });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDay();
      unawaited(_controller.syncFromCloud());
    }
  }

  @override
  void dispose() {
    NativeWindowBridge.onQuickCapture = null;
    _clock.cancel();
    _quickTitle.removeListener(_onQuickInputChanged);
    _quickFocus.removeListener(_onQuickFocusChanged);
    _quickTitle.dispose();
    _quickFocus.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onQuickInputChanged() {
    if (_quickTitle.text.isEmpty) {
      _quickIgnoreDateShorthand = false;
      _quickIgnoreImportantShorthand = false;
    }
    if (mounted) setState(() {});
  }

  void _onQuickFocusChanged() {
    if (mounted) setState(() {});
  }

  ({
    String cleanTitle,
    String? detectedDay,
    String? detectedDayToken,
    bool detectedImportant,
  })
  _parseQuickShorthand(String raw) => parseDesktopMultilingualShorthand(
    raw,
    _today,
    shiftDay,
    ignoreImportant: _quickIgnoreImportantShorthand || _quickImportant,
    ignoreDate: _quickIgnoreDateShorthand || _quickDayOverride != null,
  );

  Future<void> _openEchoInbox() async {
    if (_dialogOpen || !_controller.isLoggedIn) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => EchoInboxDialog(
          controller: _controller,
          onOpenHall: () {
            if (mounted) setState(() => _view = 'habits');
          },
          onOpenTeams: () {
            if (mounted) setState(() => _view = 'teams');
          },
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openQuickCapture() async {
    if (_dialogOpen || !_controller.ready) return;
    _dialogOpen = true;
    final textCtrl = TextEditingController();
    try {
      var scheduleToday = true;
      await showJournalDialog<void>(
        context: context,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setModalState) => NoteDialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            dtr('快速记一件事', 'Quick Capture', 'クイックメモ', '빠른 메모'),
                            style: Journal.heading(19),
                          ),
                        ),
                        Text(
                          'Alt+Shift+E',
                          style: TextStyle(fontSize: 11, color: context.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: textCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: dtr(
                          '记下此刻想做的事，回车即可保存…',
                          'Jot down what’s on your mind, press Enter to save…',
                          '今思いついたことを入力してEnterで保存…',
                          '지금 떠오른 일을 적고 Enter를 눌러 저장…',
                        ),
                      ),
                      onSubmitted: (_) async {
                        final t = textCtrl.text.trim();
                        if (t.isEmpty) return;
                        final ok = await _controller.mutate(
                          (s) => WorkspaceRules.upsertTask(
                            s,
                            TodoTask(
                              id: newId(),
                              title: t,
                              scheduledOn: scheduleToday ? _today : null,
                            ),
                            DateTime.now(),
                          ),
                        );
                        if (ok && dialogCtx.mounted) {
                          Navigator.of(dialogCtx).pop();
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        ChoiceChip(
                          label: Text(
                            dtr('安排到今天', 'Schedule Today', '今日に予定', '오늘에 배정'),
                          ),
                          selected: scheduleToday,
                          onSelected: (_) =>
                              setModalState(() => scheduleToday = true),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            dtr(
                              '放入待安排',
                              'Save to Inbox',
                              '未定ボックスへ',
                              '대기함에 넣기',
                            ),
                          ),
                          selected: !scheduleToday,
                          onSelected: (_) =>
                              setModalState(() => scheduleToday = false),
                        ),
                        const Spacer(),
                        FilledButton(
                          onPressed: () async {
                            final t = textCtrl.text.trim();
                            if (t.isEmpty) return;
                            final ok = await _controller.mutate(
                              (s) => WorkspaceRules.upsertTask(
                                s,
                                TodoTask(
                                  id: newId(),
                                  title: t,
                                  scheduledOn: scheduleToday ? _today : null,
                                ),
                                DateTime.now(),
                              ),
                            );
                            if (ok && dialogCtx.mounted) {
                              Navigator.of(dialogCtx).pop();
                            }
                          },
                          child: Text(dtr('记下', 'Save', '記録', '저장')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      _dialogOpen = false;
      unawaited(
        Future<void>.delayed(
          const Duration(milliseconds: 250),
          textCtrl.dispose,
        ),
      );
    }
  }

  Future<void> _openAccount() async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => AccountDialog(
          controller: _controller,
          updater: widget.updater,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _triggerSidebarUpdate(AppUpdateController updater) async {
    if (updater.status == UpdateStatus.downloading) return;
    if (updater.status != UpdateStatus.readyToInstall) {
      final saved = await updater.downloadUpdate();
      if (saved == null || !mounted) return;
    }
    final canExit = await _controller.requestClose();
    if (!canExit) return;
    final launched = await updater.launchDownloadedUpdate();
    if (launched) {
      await NativeWindowBridge.exitApp();
    }
  }

  Future<void> _search() async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    Object? result;
    try {
      result = await showJournalDialog<Object>(
        context: context,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => WorkspaceSearch(_controller.state),
      );
    } finally {
      _dialogOpen = false;
    }
    if (!mounted) return;
    if (result is TodoTask) await _openTask(task: result);
    if (result is TodoProject) {
      final id = result.id;
      setState(() {
        _view = 'project';
        _projectId = id;
      });
    }
  }

  Future<void> _openTask({
    TodoTask? task,
    TodoTask? parent,
    String? scheduledOn,
  }) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      final editor = TaskEditor(
        controller: _controller,
        task: task,
        parent: parent,
        projectId: _view == 'project' ? _projectId : null,
        scheduledOn: scheduledOn ?? _newTaskDay,
      );
      if (task != null && MediaQuery.sizeOf(context).width >= 900) {
        final instant =
            _controller.state.settings.reduceMotion ||
            MediaQuery.disableAnimationsOf(context);
        await showGeneralDialog<void>(
          context: context,
          barrierDismissible: true,
          barrierLabel: MaterialLocalizations.of(
            context,
          ).modalBarrierDismissLabel,
          barrierColor: const Color(0x36142030),
          transitionDuration: instant
              ? Duration.zero
              : const Duration(milliseconds: 220),
          pageBuilder: (_, _, _) => editor,
          transitionBuilder: (_, animation, _, child) {
            if (instant) return child;
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(.22, 0),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
      } else {
        await showJournalDialog<void>(
          context: context,
          barrierDismissible: true,
          reduceMotion: _controller.state.settings.reduceMotion,
          builder: (_) => editor,
        );
      }
    } finally {
      _dialogOpen = false;
    }
  }

  void _openTeamProject(String teamId, String projectId) {
    setState(() {
      _pendingTeamId = teamId;
      _pendingTeamProjectId = projectId;
      _view = 'teams';
    });
  }

  Future<void> _openProject([TodoProject? project]) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      final id = await showJournalDialog<String>(
        context: context,
        barrierDismissible: true,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => ProjectEditor(
          controller: _controller,
          project: project,
          onOpenTeamProject: _openTeamProject,
        ),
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

  Future<void> _openInviteCollaborate(TodoProject project) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        barrierDismissible: true,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => InviteCollaborateDialog(
          controller: _controller,
          project: project,
          today: _today,
          onOpenAccount: _openAccount,
          onOpenTeamProject: _openTeamProject,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openHabit([
    TodoHabit? habit,
    bool initialPublic = false,
  ]) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<String>(
        context: context,
        barrierDismissible: true,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => HabitEditorDialog(
          controller: _controller,
          habit: habit,
          initialPublic: initialPublic,
          today: _today,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openReward({
    TodoReward? reward,
    String? targetKind,
    String? targetId,
  }) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<String>(
        context: context,
        barrierDismissible: true,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => RewardEditorDialog(
          controller: _controller,
          reward: reward,
          initialTargetKind: targetKind,
          initialTargetId: targetId,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _redeemReward(TodoReward reward) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<bool>(
        context: context,
        barrierDismissible: true,
        reduceMotion: _controller.state.settings.reduceMotion,
        builder: (_) => RedeemRewardDialog(
          controller: _controller,
          reward: reward,
          today: _today,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _checkInHabitToday(TodoHabit habit) => _controller
      .mutate(
        (state) => HabitRules.checkIn(
          state,
          habit.id,
          _today,
          today: _today,
        ),
      )
      .then((_) {});

  Future<void> _quickAdd() async {
    if (_busy || _quickTitle.text.trim().isEmpty) return;
    final parsed = _parseQuickShorthand(_quickTitle.text);
    final effectiveDay = _quickDayOverride == '__inbox__'
        ? null
        : (_quickDayOverride ?? parsed.detectedDay ?? _newTaskDay);
    final effectiveProjectId = _view == 'project'
        ? _projectId
        : (_quickProjectOverride == '__none__'
              ? null
              : (_quickProjectOverride != null &&
                        _controller.state.project(_quickProjectOverride) != null
                    ? _quickProjectOverride
                    : null));
    final task = TodoTask(
      id: newId(),
      title: parsed.cleanTitle.isEmpty ? _quickTitle.text.trim() : parsed.cleanTitle,
      projectId: effectiveProjectId,
      scheduledOn: effectiveDay,
      important: _quickImportant || parsed.detectedImportant,
    );
    final saved = await _controller.mutate(
      (state) => WorkspaceRules.upsertTask(state, task, DateTime.now()),
    );
    if (saved && mounted) {
      setState(() {
        _quickTitle.clear();
        _quickDayOverride = null;
        _quickImportant = false;
        _quickProjectOverride = null;
        _quickIgnoreDateShorthand = false;
        _quickIgnoreImportantShorthand = false;
      });
    }
  }

  Future<bool> _quickAddForToday(String title) async {
    final trimmed = title.trim();
    if (_busy || trimmed.isEmpty) return false;
    return _controller.mutate(
      (state) => WorkspaceRules.upsertTask(
        state,
        TodoTask(id: newId(), title: trimmed, scheduledOn: _today),
        DateTime.now(),
      ),
    );
  }

  void _openTaskFromMini(TodoTask task) {
    unawaited(
      NativeWindowBridge.setMiniMode(false).then((_) {
        if (!mounted) return;
        setState(() {
          _view = 'today';
          _dayOn = _today;
        });
        unawaited(_openTask(task: task));
      }),
    );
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

  Future<void> _changeDailyTask(TodoTask task, {bool priority = false}) async {
    if (_busy) return;
    await _controller.mutate((state) {
      final current = state.task(task.id);
      if (current == null || current.status == 'done') return state;
      final updated = priority
          ? current.copyWith(important: !current.important)
          : current.copyWith(
              status: current.status == 'doing' ? 'todo' : 'doing',
            );
      return WorkspaceRules.upsertTask(state, updated, DateTime.now());
    });
  }

  void _openFocus([TodoTask? task]) => setState(() {
    _focusTaskId = _controller.focus.state.active ? null : task?.id;
    _view = 'focus';
  });

  Widget _layouts() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      alignment: _view == 'today'
          ? WrapAlignment.spaceBetween
          : WrapAlignment.start,
      spacing: 18,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ViewSwitch(
          options: _view == 'project'
              ? {
                  'list': dtr('清单', 'List', 'リスト', '리스트'),
                  'kanban': dtr('看板', 'Kanban', 'カンバン', '칸반'),
                  'roadmap': dtr('路线图', 'Roadmap', 'ロードマップ', '로드맵'),
                  'quadrants': dtr('四象限', 'Matrix', '4象限', '4사분면'),
                }
              : {
                  'list': dtr('清单', 'List', 'リスト', '리스트'),
                  'quadrants': dtr('四象限', 'Matrix', '4象限', '4사분면'),
                  if (_view == 'future')
                    'calendar': dtr('月历', 'Month', 'カレンダー', '달력'),
                },
          value: _view == 'project'
              ? ({'list', 'kanban', 'roadmap', 'quadrants'}.contains(_layout)
                    ? _layout
                    : 'list')
              : ({'list', 'quadrants', if (_view == 'future') 'calendar'}
                        .contains(_layout)
                    ? _layout
                    : 'list'),
          enabled: !_busy,
          onChanged: (value) => setState(() => _layout = value),
        ),
        if (_view == 'today')
          TextButton.icon(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _view = 'future';
                    _layout = 'calendar';
                    _selectedOn = _dayOn;
                  }),
            icon: const Icon(Icons.calendar_month_outlined, size: 17),
            label: Text(dtr('查看月历', 'Monthly Calendar', '月間カレンダー', '월간 달력')),
          )
        else
          Text(
            _layout == 'quadrants'
                ? dtr(
                    '按当前清单范围自动归类。',
                    'Automatically grouped within the current list scope.',
                    '現在のリスト範囲で自動分類されます。',
                    '현재 목록 범위 안에서 자동으로 분류됩니다.',
                  )
                : _layout == 'calendar' && _view == 'future'
                ? dtr(
                    '查看整月安排，包含完成记录。',
                    'View the full month’s schedule, including completed tasks.',
                    '完了記録を含む月全体の予定を確認できます。',
                    '완료 기록을 포함한 한 달 전체 일정을 확인합니다.',
                  )
                : _view == 'project'
                ? dtr(
                    '同一批任务，可按清单、看板、路线图或四象限查看。',
                    'View the same tasks as a list, kanban board, roadmap, or matrix.',
                    '同じタスクをリスト・カンバン・ロードマップ・4象限で切り替えられます。',
                    '같은 할 일을 리스트, 칸반, 로드맵 또는 4사분면으로 볼 수 있습니다.',
                  )
                : dtr(
                    '同一批任务，可按清单或四象限查看。',
                    'View the same tasks as a list or priority matrix.',
                    '同じタスクをリストまたは4象限で表示できます。',
                    '같은 할 일을 리스트 또는 4사분면으로 볼 수 있습니다.',
                  ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Shortcuts(
    shortcuts: const {
      SingleActivator(LogicalKeyboardKey.keyK, control: true): _SearchIntent(),
      SingleActivator(LogicalKeyboardKey.keyK, meta: true): _SearchIntent(),
      SingleActivator(LogicalKeyboardKey.keyN, control: true): _NewTaskIntent(),
      SingleActivator(LogicalKeyboardKey.keyN, meta: true): _NewTaskIntent(),
    },
    child: Actions(
      actions: {
        _SearchIntent: CallbackAction<_SearchIntent>(
          onInvoke: (_) {
            unawaited(_search());
            return null;
          },
        ),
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
          listenable: Listenable.merge([
            _controller,
            _controller.focus,
            _controller.hall,
            appLangNotifier,
          ]),
          builder: (context, _) => ValueListenableBuilder<bool>(
            valueListenable: NativeWindowBridge.miniMode,
            builder: (context, miniMode, _) {
              if (miniMode) {
                return Scaffold(
                  key: const ValueKey('mini-shell'),
                  body: WindowChromeOverlay(
                    child: FloatingMiniView(
                      controller: _controller,
                      today: _today,
                      busy: _busy,
                      onCheckInHabit: _checkInHabitToday,
                      onToggleTask: _toggle,
                      onQuickAddToday: _quickAddForToday,
                      onOpenTaskInFull: _openTaskFromMini,
                    ),
                  ),
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
              final compact = constraints.maxWidth < 760;
              final coast = _controller.ready && _view == 'today';
              final sideInset = compact
                  ? 18.0
                  : (constraints.maxWidth * .029).clamp(20.0, 54.0);
              final alertInset = EdgeInsets.symmetric(
                horizontal: coast
                    ? CoastDay.gutter(constraints.maxWidth)
                    : sideInset,
              );
              final hasTopBanner =
                  _controller.error != null ||
                  (_controller.ready &&
                      dueReminders(
                        _controller.state.tasks,
                        DateTime.now(),
                      ).isNotEmpty) ||
                  _controller.syncMode == WorkspaceSyncMode.migration ||
                  _controller.hasConflict ||
                  (_view != 'focus' &&
                      entertainmentNeedsConfirmation(
                        _controller.focus.state,
                        _controller.state.settings.dailyEntertainmentMinutes,
                        _controller.focus.now(),
                      )) ||
                  (_controller.focus.error != null && _view != 'focus');
              return Scaffold(
                body: WindowChromeOverlay(
                  overHero: coast && !hasTopBanner,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: compact ? 64 : 210,
                        child: _sidebar(compact),
                      ),
                      const JournalRule(vertical: true),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (!coast && _controller.ready)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: BottomHorizonScene(
                                  scene: _viewScene(),
                                  height: 205,
                                  alignment: _viewSceneAlignment(),
                                ),
                              ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            if (NativeWindowBridge.isWindows &&
                                (!coast || hasTopBanner))
                              const WindowDragArea(
                                child: SizedBox(height: 44),
                              ),
                            Expanded(
                              child: _ScrollableSheet(
                                key: ValueKey(_view),
                                enabled:
                                    _view != 'review' &&
                                    _view != 'habits' &&
                                    _view != 'focus',
                                padding: EdgeInsets.zero,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                              if (_controller.error != null)
                                Padding(
                                  padding: alertInset,
                                  child: _errorBanner(),
                                ),
                              if (_controller.ready)
                                Padding(
                                  padding: alertInset,
                                  child: TaskReminders(
                                    controller: _controller,
                                    onEdit: (t) => _openTask(task: t),
                                  ),
                                ),
                              if (_controller.syncMode ==
                                      WorkspaceSyncMode.migration ||
                                  _controller.hasConflict)
                                Padding(
                                  padding: alertInset.copyWith(bottom: 14),
                                  child: Card(
                                    key: const Key('cloud-sync-banner'),
                                    color: _controller.hasConflict
                                        ? Theme.of(
                                            context,
                                          ).colorScheme.errorContainer
                                        : Theme.of(
                                            context,
                                          ).colorScheme.primaryContainer,
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Wrap(
                                        spacing: 12,
                                        runSpacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            _controller.hasConflict
                                                ? dtr(
                                                    '云端已有更新，已暂停自动同步；请刷新核对后再保存。',
                                                    'Cloud data has newer updates; auto-sync is paused. Please refresh and review before saving.',
                                                    'クラウド側に新しい更新があるため自動同期を一時停止しました。更新して内容を確認してから保存してください。',
                                                    '클라우드에 최신 변경 사항이 있어 자동 동기화가 일시 중지되었습니다. 새로고침하여 확인한 뒤 저장해 주세요.',
                                                  )
                                                : dtr(
                                                    '已登录云端账号，检测到本机原有记录，请先确认迁移方式。',
                                                    'Signed in to cloud — existing local records detected. Please confirm how to migrate them.',
                                                    'クラウドにログインしました。ローカルの既存データが見つかったため、移行方法を確認してください。',
                                                    '클라우드 계정에 로그인되었습니다. 기존 로컬 기록이 감지되었으니 먼저 이전 방식을 확인해 주세요.',
                                                  ),
                                          ),
                                          TextButton(
                                            onPressed: _controller.loading
                                                ? null
                                                : _controller.hasConflict
                                                ? _controller.reload
                                                : _openAccount,
                                            child: Text(
                                              _controller.hasConflict
                                                  ? dtr(
                                                      '刷新云端数据',
                                                      'Refresh Cloud Data',
                                                      'クラウドを再読み込み',
                                                      '클라우드 새로고침',
                                                    )
                                                  : dtr(
                                                      '去确认迁移',
                                                      'Review Migration',
                                                      '移行を確認する',
                                                      '이전 방식 확인',
                                                    ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              if (_view != 'focus' &&
                                  entertainmentNeedsConfirmation(
                                    _controller.focus.state,
                                    _controller
                                        .state
                                        .settings
                                        .dailyEntertainmentMinutes,
                                    _controller.focus.now(),
                                  ))
                                Padding(
                                  padding: alertInset.copyWith(bottom: 14),
                                  child: Card(
                                    key: const Key(
                                      'entertainment-global-banner',
                                    ),
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primaryContainer,
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Wrap(
                                        spacing: 12,
                                        runSpacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            dtr(
                                              '今日娱乐时长预算已达到，是否继续本轮计时？',
                                              'Daily leisure budget reached. Continue this session?',
                                              '今日の娯楽予算に達しました。このセッションを続けますか？',
                                              '오늘 여가 예산에 도달했습니다. 이번 타이머를 계속할까요?',
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: _controller.focus.saving
                                                ? null
                                                : _controller
                                                      .focus
                                                      .acknowledgeEntertainment,
                                            child: Text(
                                              dtr(
                                                '确认继续',
                                                'Continue',
                                                '続ける',
                                                '계속하기',
                                              ),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: _controller.focus.saving
                                                ? null
                                                : _controller.focus.pause,
                                            child: Text(
                                              dtr(
                                                '暂停休息',
                                                'Pause for Now',
                                                'いったん休憩',
                                                '잠시 멈추기',
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              if (_controller.focus.error != null &&
                                  _view != 'focus')
                                Padding(
                                  padding: alertInset.copyWith(bottom: 16),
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
                                                  ? dtr(
                                                      '重试专注保存',
                                                      'Retry Focus Save',
                                                      '集中の保存を再試行',
                                                      '집중 저장 재시도',
                                                    )
                                                  : dtr(
                                                      '重试专注读取',
                                                      'Retry Focus Load',
                                                      '集中の読み込みを再試行',
                                                      '집중 불러오기 재시도',
                                                    ),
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
                                          ? const ExcludeSemantics(
                                              child:
                                                  CircularProgressIndicator(),
                                            )
                                          : Text(
                                              dtr(
                                                '暂时无法读取本地数据。\n原有记录未被覆盖。',
                                                'Unable to read local data right now.\nExisting records were not overwritten.',
                                                'ローカルデータを読み込めません。\n既存の記録は保護されています。',
                                                '로컬 데이터를 일시적으로 읽을 수 없습니다.\n기존 기록은 덮어쓰이지 않았습니다.',
                                              ),
                                              textAlign: TextAlign.center,
                                            ),
                                    ),
                                  )
                              else if (coast)
                                Expanded(child: _todayPage(constraints.biggest))
                              else if (_view == 'review')
                                Expanded(
                                  child: ReviewPage(
                                    controller: _controller,
                                    today: _today,
                                    sideInset: sideInset,
                                    compact: compact,
                                    onEdit: (t) => _openTask(task: t),
                                    onAdd: (day) => _openTask(scheduledOn: day),
                                    onOpenProject: (p) => setState(() {
                                      _view = 'project';
                                      _projectId = p.id;
                                    }),
                                    onOpenHabits: () => setState(() {
                                      _view = 'habits';
                                      _projectId = null;
                                    }),
                                  ),
                                )
                              else if (_view == 'focus')
                                Expanded(
                                  child: FocusPage(
                                    controller: _controller,
                                    initialTaskId: _focusTaskId,
                                    sideInset: sideInset,
                                    topInset: NativeWindowBridge.isWindows
                                        ? 10
                                        : 24,
                                    onBack: () =>
                                        setState(() => _view = 'today'),
                                  ),
                                )
                              else ...[
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    sideInset,
                                    NativeWindowBridge.isWindows ? 10 : 24,
                                    sideInset,
                                    0,
                                  ),
                                  child: _heading(),
                                ),
                                const SizedBox(height: 20),
                                Expanded(
                                  child: _view == 'projects'
                                      ? _projectList(sideInset)
                                      : _view == 'habits'
                                      ? HabitsPage(
                                          controller: _controller,
                                          today: _today,
                                          sideInset: sideInset,
                                          onOpenEditor: ([h, pub = false]) =>
                                              _openHabit(h, pub),
                                          onOpenReward: _openReward,
                                          onRedeemReward: _redeemReward,
                                          onOpenAccount: _openAccount,
                                        )
                                      : _view == 'teams'
                                      ? TeamsPage(
                                          controller: _controller,
                                          today: _today,
                                          sideInset: sideInset,
                                          initialTeamId: _pendingTeamId,
                                          initialProjectId:
                                              _pendingTeamProjectId,
                                          onOpenAccount: _openAccount,
                                        )
                                      : _planningArea(sideInset: sideInset),
                                ),
                              ],
                                  ],
                                ),
                              ),
                            ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
            },
          ),
        ),
      ),
    ),
  );

  Widget _todayPage(Size window) {
    final rail = window.width >= 1060 && _layout != 'quadrants';
    final tasks = WorkspaceRules.select(_controller.state, 'today', _dayOn);
    final showLunar = appLangNotifier.value.showChineseLunar;
    final lunar = showLunar ? lunarDateLabel(_dayOn) : null;
    final festival = showLunar ? calendarFestival(_dayOn) : null;
    final lunarText = [
      if (lunar != null) '农历${lunar.full}',
      if (festival != null) festival,
    ].join(' · ');
    final prevDay = shiftDay(_dayOn, -1);
    final yesterdayEcho = _controller.state.reviewNotes[prevDay]?.trim();
    return CoastDay(
      window: window,
      date: DateTime.parse(_dayOn),
      lunarLabel: lunarText.isEmpty ? null : lunarText,
      echoQuote: (yesterdayEcho != null && yesterdayEcho.isNotEmpty)
          ? yesterdayEcho
          : null,
      onOpenReview: () => setState(() {
        _view = 'review';
        _projectId = null;
      }),
      onToday: _dayOn == _today
          ? null
          : () => setState(() => _selectDay(_today)),
      onAdd: _busy ? null : () => _openTask(),
      pending: rail || tasks.isEmpty
          ? null
          : tasks.where((task) => task.status != 'done').length,
      child: _planningArea(
        railTasks: rail ? tasks : null,
        gap: (window.width * .0245).clamp(22, 42),
      ),
    );
  }

  Widget _planningArea({
    List<TodoTask>? railTasks,
    double gap = 0,
    double sideInset = 0,
  }) {
    final daily = _view == 'today';
    final topPadding = sideInset > 0
        ? EdgeInsets.symmetric(horizontal: sideInset)
        : EdgeInsets.zero;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (daily) ...[
                WeekStrip(
                  key: const Key('coast-week'),
                  day: _dayOn,
                  today: _today,
                  enabled: !_busy,
                  onSelect: (day) => setState(() => _selectDay(day)),
                  tasks: _controller.state.tasks,
                ),
                const SizedBox(height: 14),
                if (_dayOn == _today)
                  TodayHabitsStrip(
                    habits: _controller.state.habits,
                    hall: _controller.hall,
                    day: _today,
                    enabled: !_busy,
                    onCheckIn: _checkInHabitToday,
                    onManage: () => setState(() => _view = 'habits'),
                  ),
                if (_dayOn == _today)
                  TodayTeamTasksStrip(
                    teams: _controller.teams,
                    day: _today,
                    onOpenTeams: () => setState(() => _view = 'teams'),
                  ),
              ],
              Padding(
                padding: topPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_view == 'project' && _project != null)
                      ProjectOverviewStrip(
                        controller: _controller,
                        project: _project!,
                        today: _today,
                      ),
                    _layouts(),
                    if (_view == 'all') _allFilterBar(),
                    if (!(_view == 'project' &&
                        (_layout == 'kanban' || _layout == 'roadmap')))
                      _capture(),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(child: _taskContent(sideInset: sideInset)),
            ],
          ),
        ),
        if (railTasks != null) ...[
          SizedBox(width: gap),
          SizedBox(
            width: 308,
            child: TodayRail(
              day: _dayOn,
              focus: _controller.focus,
              onFocus: () => _openFocus(),
              tasks: railTasks,
              state: _controller.state,
              isToday: _dayOn == _today,
              busy: _busy,
              onInbox: () => setState(() => _view = 'inbox'),
              onNewProject: () => _openProject(),
              onSelect: (day) => setState(() => _selectDay(day)),
              onProject: (p) => setState(() {
                _view = 'project';
                _projectId = p.id;
              }),
            ),
          ),
        ],
      ],
    );
  }

  Widget _sidebar(bool compact) {
    final colors = context.palette;
    final saving = _controller.saving || _controller.focus.saving;
    final failed = _controller.error != null || _controller.focus.error != null;
    final shortcut = Theme.of(context).platform == TargetPlatform.macOS
        ? '⌘ K'
        : 'Ctrl K';
    final languageButton = Builder(
      builder: (buttonContext) => IconButton(
        key: const Key('language-menu'),
        tooltip: dtr('界面语言', 'Language', '表示言語', '언어 설정'),
        onPressed: () async {
          final box = buttonContext.findRenderObject() as RenderBox?;
          final overlay =
              Navigator.of(buttonContext).overlay?.context.findRenderObject()
                  as RenderBox?;
          if (box == null || overlay == null) return;
          final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
          final picked = await showJournalMenu<String>(
            context: buttonContext,
            anchorRect: topLeft & box.size,
            width: 168,
            preferUp: true,
            entries: [
              JournalMenuEntry.item(
                value: 'auto',
                icon: Icons.hdr_auto_outlined,
                label: dtr('跟随系统', 'System (Auto)', 'システム連動', '시스템 언어'),
                selected: appLangIsAutoNotifier.value,
              ),
              const JournalMenuEntry.divider(),
              for (final item in AppLang.values)
                JournalMenuEntry.item(
                  value: item.code,
                  icon: Icons.translate_rounded,
                  label: item.nativeName,
                  selected:
                      !appLangIsAutoNotifier.value &&
                      appLangNotifier.value == item,
                ),
            ],
          );
          if (picked == null) return;
          if (picked == 'auto') {
            if (widget.onLanguageChanged != null) {
              widget.onLanguageChanged!(null);
            } else {
              appLangIsAutoNotifier.value = true;
              appLangNotifier.value = resolveSystemAppLang(
                PlatformDispatcher.instance.locale,
              );
            }
          } else {
            final next = AppLang.fromCode(picked);
            if (next != null) {
              if (widget.onLanguageChanged != null) {
                widget.onLanguageChanged!(next);
              } else {
                appLangIsAutoNotifier.value = false;
                appLangNotifier.value = next;
              }
            }
          }
        },
        icon: const Icon(Icons.translate_rounded, size: 17),
      ),
    );
    final appearance = Builder(
      builder: (buttonContext) => IconButton(
        key: const Key('appearance-menu'),
        tooltip: dtr('外观', 'Appearance', '外観', '테마'),
        onPressed: widget.onThemeChanged == null
            ? null
            : () async {
                final box = buttonContext.findRenderObject() as RenderBox?;
                final overlay =
                    Navigator.of(
                          buttonContext,
                        ).overlay?.context.findRenderObject()
                        as RenderBox?;
                if (box == null || overlay == null) return;
                final topLeft = box.localToGlobal(
                  Offset.zero,
                  ancestor: overlay,
                );
                final picked = await showJournalMenu<ThemeMode>(
                  context: buttonContext,
                  anchorRect: topLeft & box.size,
                  width: 156,
                  preferUp: true,
                  entries: [
                    JournalMenuEntry.item(
                      value: ThemeMode.system,
                      icon: Icons.brightness_auto_outlined,
                      label: dtr('跟随系统', 'System', 'システム連動', '시스템 설정'),
                      selected: widget.themeMode == ThemeMode.system,
                    ),
                    JournalMenuEntry.item(
                      value: ThemeMode.light,
                      icon: Icons.light_mode_outlined,
                      label: dtr('浅色模式', 'Light', 'ライト', '라이트 모드'),
                      selected: widget.themeMode == ThemeMode.light,
                    ),
                    JournalMenuEntry.item(
                      value: ThemeMode.dark,
                      icon: Icons.dark_mode_outlined,
                      label: dtr('深色模式', 'Dark', 'ダーク', '다크 모드'),
                      selected: widget.themeMode == ThemeMode.dark,
                    ),
                  ],
                );
                if (picked != null && picked != widget.themeMode) {
                  widget.onThemeChanged?.call(picked);
                }
              },
        icon: Icon(
          colors.brightness == Brightness.dark
              ? Icons.dark_mode_outlined
              : Icons.light_mode_outlined,
          size: 18,
        ),
      ),
    );
    Widget navigation(List<Widget> items) => CustomScrollView(
      slivers: [
        SliverList.list(children: items),
        if (!compact)
          SliverFillRemaining(
            hasScrollBody: false,
            child: IgnorePointer(
              child: CustomPaint(painter: PaperPlane(colors)),
            ),
          ),
      ],
    );
    Widget label(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 18, 8, 8),
      child: Text(title, style: Theme.of(context).textTheme.bodySmall),
    );
    final macTop = !kIsWeb && Platform.isMacOS ? 34.0 : 24.0;
    return Material(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 8 : 14,
          0,
          compact ? 8 : 14,
          18,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WindowDragArea(
              child: Padding(
                padding: EdgeInsets.only(
                  top: compact ? 12 : macTop,
                  bottom: compact ? 10 : 20,
                ),
                child: Row(
                  mainAxisAlignment: compact
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    const SproutMark(),
                    if (!compact) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dtr('回响', 'EchoTodo', 'EchoTodo', 'EchoTodo'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Journal.brand.copyWith(
                                fontSize: appLangNotifier.value == AppLang.zh
                                    ? 26
                                    : 22,
                              ),
                            ),
                            Text(
                              dtr(
                                '凡有所行，皆有回响',
                                'Every act leaves an echo',
                                '日々の歩みに、やさしい響きを',
                                '작은 실천마다 따뜻한 울림',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Tooltip(
              message: '${dtr('全局搜索', 'Quick Search', '全体検索', '전체 검색')}  $shortcut',
              child: OutlinedButton(
                key: const Key('workspace-search'),
                onPressed: _busy ? null : _search,
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12),
                  foregroundColor: context.muted,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.search_rounded, size: 19),
                    if (!compact) ...[
                      const SizedBox(width: 8),
                      Text(dtr('搜索', 'Search', '検索', '검색')),
                      const Spacer(),
                      Text(
                        shortcut,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: navigation([
                if (!compact) label(dtr('清单', 'Lists', 'リスト', '목록')),
                _nav('today', Icons.wb_sunny_outlined, compact),
                _nav('all', Icons.format_list_bulleted_rounded, compact),
                _nav('future', Icons.calendar_month_outlined, compact),
                _nav('inbox', Icons.inbox_outlined, compact),
                if (!compact)
                  label(dtr('工具', 'Tools', 'ツール', '도구'))
                else
                  const SizedBox(height: 4),
                _nav('habits', Icons.task_alt_rounded, compact),
                _nav('focus', Icons.timer_outlined, compact),
                _nav('review', Icons.fact_check_outlined, compact),
                if (!compact)
                  label(dtr('项目与协作', 'Projects & Squads', 'プロジェクト', '프로젝트 & 협업'))
                else
                  const SizedBox(height: 4),
                _nav('projects', Icons.folder_outlined, compact),
                _nav('teams', Icons.groups_outlined, compact),
                if (!compact)
                  for (final project in _controller.state.projects.where(
                    (p) => p.status != 'archived',
                  ))
                    Material(
                      color: _view == 'project' && _projectId == project.id
                          ? colors.primaryContainer
                          : Colors.transparent,
                      borderRadius: Journal.corners,
                      child: InkWell(
                        borderRadius: Journal.corners,
                        onTap: () => setState(() {
                          _view = 'project';
                          if (_projectId != project.id) {
                            _projectDoneExpanded = false;
                          }
                          _projectId = project.id;
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.circle,
                                size: 9,
                                color: Color(projectColorHex(project.color)),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  project.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (project.status == 'paused')
                                Text(
                                  dtr('暂歇', 'Paused', '休止', '일시중지'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ]),
            ),
            const SizedBox(height: 10),
            if (_controller.isLoggedIn) ...[
              Tooltip(
                message: _controller.unreadInboxCount > 0
                    ? dtr(
                        '回响动态（${_controller.unreadInboxCount} 条未读）',
                        'Echo Activity (${_controller.unreadInboxCount} unread)',
                        'アクティビティ（未読 ${_controller.unreadInboxCount} 件）',
                        '울림 소식 (읽지 않음 ${_controller.unreadInboxCount}개)',
                      )
                    : dtr('回响动态', 'Echo Activity', 'アクティビティ', '울림 소식'),
                child: InkWell(
                  key: const Key('echo-inbox-btn'),
                  borderRadius: Journal.corners,
                  onTap: _openEchoInbox,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 4 : 12,
                      vertical: 8,
                    ),
                    child: compact
                        ? Center(
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 18,
                                  color: colors.primary,
                                ),
                                if (_controller.unreadInboxCount > 0)
                                  Positioned(
                                    right: -2,
                                    top: -2,
                                    child: Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: colors.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : Row(
                            children: [
                              Icon(
                                Icons.notifications_none_rounded,
                                size: 17,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  dtr('回响动态', 'Echo Activity', 'アクティビティ', '울림 소식'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              if (_controller.unreadInboxCount > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    '${_controller.unreadInboxCount}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.onPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ],
            if (widget.updater != null)
              ListenableBuilder(
                listenable: widget.updater!,
                builder: (context, _) {
                  final u = widget.updater!;
                  if (!u.shouldShowBanner || u.latest == null) {
                    return const SizedBox.shrink();
                  }
                  final ver = u.latest!.version;
                  if (compact) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: IconButton(
                        key: const Key('sidebar-update-compact'),
                        tooltip: dtr(
                          '发现新版本 $ver',
                          'New version $ver available',
                          '新バージョン $ver が利用可能',
                          '새 버전 $ver 업데이트 가능',
                        ),
                        onPressed: _openAccount,
                        icon: Icon(
                          Icons.system_update_alt_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                      ),
                    );
                  }
                  final downloading = u.status == UpdateStatus.downloading;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      key: const Key('sidebar-update-card'),
                      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: .55),
                        borderRadius: Journal.corners,
                        border: Border.all(
                          color: colors.primary.withValues(alpha: .28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 14,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  downloading
                                      ? dtr(
                                          '更新下载中 ${(u.downloadProgress * 100).round()}%',
                                          'Updating ${(u.downloadProgress * 100).round()}%',
                                          '更新ダウンロード中 ${(u.downloadProgress * 100).round()}%',
                                          '업데이트 다운로드 ${(u.downloadProgress * 100).round()}%',
                                        )
                                      : dtr(
                                          '新版本 $ver',
                                          'Update $ver',
                                          '新バージョン $ver',
                                          '새 버전 $ver',
                                        ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              if (!downloading) ...[
                                InkWell(
                                  key: const Key('sidebar-apply-update'),
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: _busy
                                      ? null
                                      : () => _triggerSidebarUpdate(u),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      u.status == UpdateStatus.readyToInstall
                                          ? dtr('重启更新', 'Restart', '再起動', '재시작')
                                          : dtr('立即更新', 'Update', '更新', '업데이트'),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: colors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                                InkWell(
                                  key: const Key('sidebar-dismiss-update'),
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: u.dismissBanner,
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: context.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (downloading) ...[
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: u.downloadProgress > 0
                                    ? u.downloadProgress
                                    : null,
                                minHeight: 4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            const JournalRule(),
            const SizedBox(height: 12),
            Tooltip(
              message: failed
                  ? dtr(
                      '保存或读取失败，请检查上方错误提示（点击打开账号与云同步）',
                      'Save or load failed — check the error banner above (click for Account & Sync)',
                      '保存または読み込みに失敗しました。上部のエラーを確認してください（クリックでアカウント設定）',
                      '저장 또는 불러오기에 실패했습니다. 상단 오류 안내를 확인해 주세요 (눌러서 계정 및 동기화 열기)',
                    )
                  : _controller.isCloudMode
                  ? dtr(
                      '已登录云端工作区（点击管理账号与同步）',
                      'Signed in to cloud workspace (click to manage account & sync)',
                      'クラウドワークスペースにログイン中（クリックでアカウント・同期管理）',
                      '클라우드 워크스페이스 로그인됨 (눌러서 계정 및 동기화 관리)',
                    )
                  : dtr(
                      '数据保存在本机，点击可登录云端同步。重要事项请另留副本。',
                      'Saved locally on this device. Click to sign in for cloud sync. Keep backups of important data.',
                      'データはこの端末に保存されています。クリックでクラウド同期にログインできます。',
                      '데이터가 이 기기에 저장됩니다. 눌러서 클라우드 동기화에 로그인할 수 있습니다.',
                    ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('account-entry'),
                      borderRadius: Journal.corners,
                      onTap: _openAccount,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisAlignment: compact
                              ? MainAxisAlignment.center
                              : MainAxisAlignment.start,
                          children: [
                            if (!compact ||
                                widget.onThemeChanged == null ||
                                failed)
                              Icon(
                                failed
                                    ? Icons.error_outline
                                    : _controller.isCloudMode
                                    ? Icons.cloud_done_outlined
                                    : _controller.syncMode ==
                                          WorkspaceSyncMode.migration
                                    ? Icons.cloud_upload_outlined
                                    : Icons.laptop_mac_outlined,
                                size: 18,
                                color: failed ? colors.error : context.muted,
                              ),
                            if (!compact) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  failed
                                      ? dtr('请检查保存状态', 'Check save status', '保存状態を確認', '저장 상태 확인')
                                      : saving
                                      ? dtr('正在保存…', 'Saving…', '保存中…', '저장 중…')
                                      : _controller.syncMode ==
                                            WorkspaceSyncMode.migration
                                      ? dtr('待确认云端迁移', 'Migration pending', '移行確認待ち', '이전 확인 대기')
                                      : _controller.isCloudMode
                                      ? '${dtr('云端', 'Cloud', 'クラウド', '클라우드')} · ${_controller.user?.nickname.isNotEmpty == true ? _controller.user!.nickname : _controller.user?.username ?? ''}'
                                      : dtr('回响 · 本地版', 'EchoTodo · Local', 'EchoTodo · ローカル', 'EchoTodo · 로컬'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!compact) languageButton,
                  if (widget.onThemeChanged != null && (!compact || !failed))
                    appearance,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatFocusBadge(FocusSession session) {
    final now = _controller.focus.now();
    final ms = session.mode == 'countup'
        ? session.elapsed(now)
        : session.remaining(now);
    final sec = (ms / 1000).ceil().clamp(0, 99 * 3600);
    return '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';
  }

  Widget _nav(String view, IconData icon, bool compact) {
    final selected = _view == view, colors = context.palette;
    final inbox = view == 'inbox'
        ? WorkspaceRules.select(_controller.state, 'inbox', _today).length
        : 0;
    final ink = selected ? colors.onPrimaryContainer : colors.onSurface;
    final item = Semantics(
      selected: selected,
      button: true,
      label: compact ? _titles[view]! : null,
      child: Material(
        color: selected ? colors.primaryContainer : Colors.transparent,
        animationDuration: context.motion,
        borderRadius: Journal.corners,
        child: InkWell(
          key: Key('nav-$view'),
          borderRadius: Journal.corners,
          onTap: () => setState(() {
            _view = view;
            _focusTaskId = null;
            _projectId = null;
            _pendingTeamId = null;
            _pendingTeamProjectId = null;
          }),
          child: Container(
            height: compact ? 30 : 40,
            padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12),
            child: Row(
              mainAxisAlignment: compact
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: selected ? colors.tertiary : context.muted,
                ),
                if (!compact) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _titles[view]!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ink,
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  if (inbox > 0)
                    Text(
                      '$inbox',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (view == 'habits' &&
                      unlockedRewardsCount(_controller.state) > 0)
                    const Icon(
                      Icons.circle,
                      size: 7,
                      color: Color(0xffd49c2c),
                    ),
                  if (view == 'focus' &&
                      _controller.focus.state.active &&
                      _controller.focus.state.session != null)
                    Container(
                      key: const Key('nav-focus-live-pill'),
                      padding: const EdgeInsets.fromLTRB(7, 2, 3, 2),
                      decoration: BoxDecoration(
                        color: selected
                            ? colors.surface.withValues(alpha: .65)
                            : colors.primaryContainer.withValues(alpha: .78),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: .32),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatFocusBadge(_controller.focus.state.session!),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colors.primary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 2),
                          InkWell(
                            key: const Key('nav-focus-toggle'),
                            borderRadius: BorderRadius.circular(99),
                            onTap: _controller.focus.saving
                                ? null
                                : () => unawaited(
                                    _controller.focus.state.session!.status ==
                                            'running'
                                        ? _controller.focus.pause()
                                        : _controller.focus.resume(),
                                  ),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                _controller.focus.state.session!.status ==
                                        'running'
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 13,
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 1 : 3),
      child: compact
          ? Tooltip(
              message: _titles[view]!,
              excludeFromSemantics: true,
              child: item,
            )
          : item,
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
              child: Text(dtr('重试读取', 'Retry Load', '再読み込み', '다시 불러오기')),
            ),
          ],
        ),
      ),
    ),
  );

  String? _headingSubtitle() {
    if (_view == 'project') {
      final desc = _project?.description.trim() ?? '';
      return desc.isNotEmpty
          ? desc
          : dtr(
              '把阶段与任务拆细，按自己的节奏稳步推进。',
              'Break stages and tasks into small steps, advancing steadily at your own pace.',
              'フェーズとタスクを細かく分け、自分のペースで着実に進めましょう。',
              '단계와 할 일을 세세하게 나누어 나만의 속도로 차근차근 나아가세요.',
            );
    }
    return switch (_view) {
      'all' => dtr(
        '跨日期与项目总览全局事项，按轻重缓急逐件推进。',
        'Overview tasks across dates and projects, tackling them one by one by priority.',
        '日付やプロジェクトを横断して全体を把握し、優先順に進められます。',
        '날짜와 프로젝트를 아울러 전체 항목을 살피고 우선순위에 따라 하나씩 진행하세요.',
      ),
      'future' => dtr(
        '提前安放接下来的日程与跨天计划，心里不慌。',
        'Place upcoming schedules and multi-day plans ahead of time with peace of mind.',
        'これからの予定や複数日の計画をあらかじめ整えて、落ち着いて臨みましょう。',
        '다가올 일정과 여러 날의 계획을 미리 배치해 마음 편히 준비하세요.',
      ),
      'inbox' => dtr(
        '先把脑海里的念头记下来，不必急着立刻排期。',
        'Capture stray thoughts first — no rush to schedule them right away.',
        '頭に浮かんだことをまず書き留めて、日程はあとからゆっくり決めましょう。',
        '떠오른 생각을 먼저 적어 두세요. 당장 날짜를 정하지 않아도 괜찮습니다.',
      ),
      'focus' => dtr(
        '只做眼前这一件事，时间会留下安静的刻度。',
        'Do just the one thing in front of you; time leaves quiet marks.',
        '目の前のひとつだけに集中すれば、時間は静かな目盛りを残してくれます。',
        '눈앞의 한 가지 일에만 집중하면 시간이 조용한 눈금을 남깁니다.',
      ),
      'projects' => dtr(
        '个人目标与多人协作项目统一管理，支持看板、路线图与小队共创。',
        'Manage personal goals and squad projects in one place with kanban, roadmaps, and collaboration.',
        '個人目標も共同プロジェクトも一元管理。カンバン・ロードマップ・小隊コラボに対応。',
        '개인 목표와 다인 협업 프로젝트를 한곳에서 관리하며 칸반, 로드맵, 소대 협업을 지원합니다.',
      ),
      'habits' => dtr(
        '个人习惯打卡、公开大厅共练与心愿奖励，只记录每次点亮。',
        'Personal habits, public Habit Hall practice, and wish rewards — celebrating every check-in.',
        '個人の習慣チェック、ハビットホールでの共習、ご褒美ウィッシュを穏やかに記録します。',
        '개인 습관 인증, 습관 홀 함께하기와 소원 보상까지 매번 밝힌 기록만 따뜻하게 남깁니다.',
      ),
      'teams' => dtr(
        '好友与团队的专属空间，聚合组队打卡、协作项目、共享任务与共同心愿。',
        'A shared space for friends and teams with group check-ins, collaborative projects, shared tasks, and wishes.',
        '友人やチームの専用スペース。グループ習慣・共同プロジェクト・共有タスク・共通の願いを集約。',
        '친구와 팀을 위한 전용 공간으로 그룹 인증, 협업 프로젝트, 공유 할 일과 공동 소원을 모았습니다.',
      ),
      _ => null,
    };
  }

  Widget _heading() {
    final title = _view == 'project'
        ? _project?.title ??
              dtr(
                '项目不存在',
                'Project not found',
                'プロジェクトが見つかりません',
                '프로젝트를 찾을 수 없음',
              )
        : _titles[_view]!;
    final subtitle = _headingSubtitle();
    return Container(
      padding: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: context.palette.outlineVariant.withValues(alpha: .55),
          ),
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: 140,
            top: -4,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: CustomPaint(
                  size: const Size(84, 46),
                  painter: _JournalPostmarkPainter(
                    color: context.palette.primary.withValues(alpha: .11),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 8,
              children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  JournalTitle(title),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: context.muted),
                      ),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
            if (_view == 'project' && _project != null) ...[
              if (featuredProjectReward(_controller.state, _project!.id)
                  case final projectReward?)
                if (rewardProgress(_controller.state, projectReward).unlocked)
                  FilledButton.icon(
                    key: Key('project-redeem-${projectReward.id}'),
                    onPressed: _busy
                        ? null
                        : () => _redeemReward(projectReward),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                    label: Text(
                      dtr(
                        '兑现：${projectReward.title}',
                        'Redeem: ${projectReward.title}',
                        '引き換え：${projectReward.title}',
                        '교환: ${projectReward.title}',
                      ),
                    ),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _openReward(reward: projectReward),
                    icon: const Icon(Icons.card_giftcard_rounded, size: 15),
                    label: Text(
                      dtr(
                        '完工奖励：${projectReward.title}',
                        'Reward: ${projectReward.title}',
                        '完遂ご褒美：${projectReward.title}',
                        '완수 보상: ${projectReward.title}',
                      ),
                    ),
                  )
              else
                OutlinedButton.icon(
                  key: const Key('project-add-reward'),
                  onPressed: _busy
                      ? null
                      : () => _openReward(
                          targetKind: 'project',
                          targetId: _project!.id,
                        ),
                  icon: const Icon(Icons.card_giftcard_outlined, size: 15),
                  label: Text(
                    dtr('设完工奖励', 'Set Reward', 'ご褒美を設定', '완수 보상 설정'),
                  ),
                ),
              OutlinedButton.icon(
                key: const Key('project-invite-collab'),
                onPressed: _busy
                    ? null
                    : () => _openInviteCollaborate(_project!),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 15),
                label: Text(
                  dtr('邀请协作', 'Collaborate', '共同作業に招待', '협업 초대'),
                ),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _openProject(_project),
                child: Text(
                  dtr('项目设置', 'Settings', 'プロジェクト設定', '프로젝트 설정'),
                ),
              ),
            ],
            if (_view != 'focus' && _view != 'teams')
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _view == 'projects'
                    ? _openProject()
                    : _view == 'habits'
                    ? _openHabit()
                    : _openTask(),
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  _view == 'projects'
                      ? dtr('新建项目', 'New Project', '新規プロジェクト', '새 프로젝트')
                      : _view == 'habits'
                      ? dtr('新建习惯', 'New Habit', '新しい習慣', '새 습관')
                      : dtr('添加任务', 'Add Task', 'タスクを追加', '할 일 추가'),
                ),
              ),
            if (_view == 'focus')
              TextButton(
                onPressed: () => setState(() => _view = 'today'),
                child: Text(
                  dtr('回到清单 →', 'Back to List →', 'リストへ戻る →', '목록으로 →'),
                ),
              ),
          ],
        ),
            ],
          ),
          ),
        ],
      ),
    );
  }

  Widget _capture() {
    final colors = context.palette;
    final completedProject =
        _view == 'project' && _project?.status == 'completed';
    final parsed = _parseQuickShorthand(_quickTitle.text);
    final effectiveDay = _quickDayOverride == '__inbox__'
        ? null
        : (_quickDayOverride ?? parsed.detectedDay ?? _newTaskDay);
    final tomorrow = shiftDay(_today, 1);
    final dayLabel = effectiveDay == null
        ? dtr('待安排', 'Inbox', '未定ボックス', '대기함')
        : effectiveDay == _today
        ? dtr('今天', 'Today', '今日', '오늘')
        : effectiveDay == tomorrow
        ? dtr('明天', 'Tomorrow', '明日', '내일')
        : effectiveDay.substring(5);
    final hasDayAccent =
        _quickDayOverride != null || parsed.detectedDay != null;
    final effectiveImportant = _quickImportant || parsed.detectedImportant;
    final selectableProjects = _controller.state.projects
        .where((p) => p.status != 'archived' && p.status != 'completed')
        .toList();
    final pickedProject =
        _quickProjectOverride != null && _quickProjectOverride != '__none__'
        ? _controller.state.project(_quickProjectOverride)
        : null;
    final showQuickBar =
        !completedProject &&
        (_quickFocus.hasFocus ||
            _quickTitle.text.trim().isNotEmpty ||
            _quickDayOverride != null ||
            _quickImportant ||
            _quickProjectOverride != null);

    Widget quickChip({
      Key? key,
      required Widget icon,
      required String label,
      required bool active,
      Color? activeFill,
      Color? activeInk,
      VoidCallback? onTap,
      VoidCallback? onClear,
    }) => Material(
      key: key,
      color: active
          ? (activeFill ?? colors.primaryContainer.withValues(alpha: .78))
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _busy ? null : onTap,
        child: Container(
          padding: EdgeInsets.fromLTRB(9, 4, onClear != null ? 5 : 10, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? (activeInk ?? colors.primary).withValues(alpha: .42)
                  : colors.outlineVariant.withValues(alpha: .65),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active
                      ? (activeInk ?? colors.onPrimaryContainer)
                      : context.muted,
                ),
              ),
              if (onClear != null) ...[
                const SizedBox(width: 3),
                InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: _busy ? null : onClear,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: active
                          ? (activeInk ?? colors.onPrimaryContainer)
                          : context.muted,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (completedProject)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              dtr(
                '这个项目已完成。继续添加任务前，请在项目设置中恢复为“进行中”。',
                'This project is completed. Switch its status back to “Active” in Project Settings to add more tasks.',
                'このプロジェクトは完了しています。タスクを追加するには、プロジェクト設定で「進行中」に戻してください。',
                '이 프로젝트는 완료되었습니다. 할 일을 더 추가하려면 프로젝트 설정에서 상태를 “진행 중”으로 변경해 주세요.',
              ),
            ),
          ),
        TextField(
          key: const Key('quick-title'),
          controller: _quickTitle,
          focusNode: _quickFocus,
          enabled: !_busy && !completedProject,
          maxLength: 200,
          decoration: InputDecoration(
            counterText: '',
            prefixIcon: Icon(
              Icons.add_rounded,
              size: 21,
              color: colors.primary,
            ),
            hintText: _newTaskDay != null
                ? dtr(
                    '记下一件事，按 Enter 添加（支持输入“明天 …”或末尾加 !）',
                    'Add a task, press Enter (supports “tomorrow …” or trailing !)',
                    'タスクを入力してEnter（「明日 …」や末尾の ! に対応）',
                    '할 일을 적고 Enter (“내일 …” 또는 끝에 ! 지원)',
                  )
                : dtr(
                    '记一件事，稍后安排（支持输入“今天 / 明天 …”直接排期）',
                    'Jot a task for Inbox (or type “today / tomorrow …” to schedule)',
                    '未定ボックスへメモ（「今日 / 明日 …」で日付指定も可）',
                    '대기함에 적기 (“오늘 / 내일 …”로 바로 배정 가능)',
                  ),
            suffixIcon: IconButton(
              key: const Key('quick-add'),
              tooltip: effectiveDay == _today
                  ? dtr('加入今天', 'Add to Today', '今日に追加', '오늘에 추가')
                  : effectiveDay != null
                  ? dtr(
                      '加入 $dayLabel',
                      'Add to $dayLabel',
                      '$dayLabel に追加',
                      '$dayLabel에 추가',
                    )
                  : dtr('收进待安排', 'Save to Inbox', '未定ボックスへ', '대기함에 저장'),
              onPressed: _busy || completedProject ? null : _quickAdd,
              icon: const Icon(Icons.keyboard_return_rounded, size: 18),
            ),
          ),
          onSubmitted: (_) => _quickAdd(),
        ),
        JournalCollapsible(
          expanded: showQuickBar,
          reduceMotion: _controller.state.settings.reduceMotion,
          child: Padding(
            padding: const EdgeInsets.only(top: 8, left: 4, right: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Builder(
                  builder: (btnCtx) => quickChip(
                    key: const Key('quick-pill-day'),
                    icon: Icon(
                      effectiveDay == null
                          ? Icons.inbox_outlined
                          : effectiveDay == _today
                          ? Icons.wb_sunny_outlined
                          : Icons.event_outlined,
                      size: 13.5,
                      color: hasDayAccent
                          ? colors.onPrimaryContainer
                          : context.muted,
                    ),
                    label: parsed.detectedDayToken != null &&
                            _quickDayOverride == null
                        ? dtr(
                            '已识别：$dayLabel',
                            'Detected: $dayLabel',
                            '認識：$dayLabel',
                            '인식됨: $dayLabel',
                          )
                        : dayLabel,
                    active: hasDayAccent,
                    onClear: hasDayAccent
                        ? () => setState(() {
                            if (_quickDayOverride != null) {
                              _quickDayOverride = null;
                            } else {
                              _quickIgnoreDateShorthand = true;
                            }
                          })
                        : null,
                    onTap: () async {
                      final box = btnCtx.findRenderObject() as RenderBox?;
                      final overlay =
                          Navigator.of(btnCtx).overlay?.context.findRenderObject()
                              as RenderBox?;
                      if (box == null || overlay == null) return;
                      final topLeft = box.localToGlobal(
                        Offset.zero,
                        ancestor: overlay,
                      );
                      final picked = await showJournalMenu<String>(
                        context: btnCtx,
                        anchorRect: topLeft & box.size,
                        width: 176,
                        entries: [
                          JournalMenuEntry.item(
                            value: _today,
                            icon: Icons.wb_sunny_outlined,
                            label: dtr('今天', 'Today', '今日', '오늘'),
                            selected: effectiveDay == _today,
                          ),
                          JournalMenuEntry.item(
                            value: tomorrow,
                            icon: Icons.event_outlined,
                            label: dtr('明天', 'Tomorrow', '明日', '내일'),
                            selected: effectiveDay == tomorrow,
                          ),
                          JournalMenuEntry.item(
                            value: '__inbox__',
                            icon: Icons.inbox_outlined,
                            label: dtr('放入待安排', 'Save to Inbox', '未定ボックスへ', '대기함으로'),
                            selected: effectiveDay == null,
                          ),
                          const JournalMenuEntry.divider(),
                          JournalMenuEntry.item(
                            value: '__pick__',
                            icon: Icons.calendar_month_outlined,
                            label: dtr('选择具体日期…', 'Pick a date…', '日付を選択…', '날짜 직접 선택…'),
                          ),
                        ],
                      );
                      if (!mounted || picked == null) return;
                      if (picked == '__pick__') {
                        final initial =
                            DateTime.tryParse(effectiveDay ?? _today) ??
                            DateTime.now();
                        final chosen = await showJournalDatePicker(
                          context: context,
                          initialDate: initial,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100, 12, 31),
                          helpText: dtr(
                            '选择安排日期',
                            'Select Scheduled Date',
                            '予定日を選択',
                            '예정일 선택',
                          ),
                        );
                        if (chosen != null && mounted) {
                          setState(() => _quickDayOverride = localDay(chosen));
                        }
                      } else {
                        setState(() => _quickDayOverride = picked);
                      }
                    },
                  ),
                ),
                quickChip(
                  key: const Key('quick-pill-important'),
                  icon: Icon(
                    effectiveImportant
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 14.5,
                    color: effectiveImportant
                        ? const Color(0xFFB57B14)
                        : context.muted,
                  ),
                  label: dtr('重要', 'Priority', '重要', '중요'),
                  active: effectiveImportant,
                  activeFill: colors.secondaryContainer,
                  activeInk: colors.onSecondaryContainer,
                  onTap: () => setState(() {
                    if (parsed.detectedImportant && !_quickImportant) {
                      _quickIgnoreImportantShorthand = true;
                    } else {
                      _quickImportant = !_quickImportant;
                    }
                  }),
                ),
                if (_view != 'project' && selectableProjects.isNotEmpty)
                  Builder(
                    builder: (btnCtx) => quickChip(
                      key: const Key('quick-pill-project'),
                      icon: pickedProject != null
                          ? Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: Color(
                                  projectColorHex(pickedProject.color),
                                ),
                                shape: BoxShape.circle,
                              ),
                            )
                          : Icon(
                              Icons.folder_outlined,
                              size: 13.5,
                              color: context.muted,
                            ),
                      label: pickedProject?.title ?? dtr('归属项目', 'Project', 'プロジェクト', '프로젝트'),
                      active: pickedProject != null,
                      onClear: pickedProject != null
                          ? () => setState(() => _quickProjectOverride = null)
                          : null,
                      onTap: () async {
                        final box = btnCtx.findRenderObject() as RenderBox?;
                        final overlay =
                            Navigator.of(btnCtx)
                                    .overlay
                                    ?.context
                                    .findRenderObject()
                                as RenderBox?;
                        if (box == null || overlay == null) return;
                        final topLeft = box.localToGlobal(
                          Offset.zero,
                          ancestor: overlay,
                        );
                        final picked = await showJournalMenu<String>(
                          context: btnCtx,
                          anchorRect: topLeft & box.size,
                          width: 196,
                          entries: [
                            JournalMenuEntry.item(
                              value: '__none__',
                              icon: Icons.person_outline_rounded,
                              label: dtr('个人待办', 'Personal', '個人タスク', '개인 할 일'),
                              selected: pickedProject == null,
                            ),
                            const JournalMenuEntry.divider(),
                            for (final p in selectableProjects)
                              JournalMenuEntry.item(
                                value: p.id,
                                icon: Icons.circle,
                                label: p.title,
                                selected: pickedProject?.id == p.id,
                              ),
                          ],
                        );
                        if (!mounted || picked == null) return;
                        setState(() {
                          _quickProjectOverride = picked == '__none__'
                              ? null
                              : picked;
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _viewScene() => switch (_view) {
    'all' => 'all',
    'future' => 'lists',
    'inbox' => 'inbox',
    'done' => 'done',
    'projects' || 'project' => 'projects',
    'habits' || 'teams' => 'habits',
    'focus' => 'focus',
    'review' => 'review',
    _ => 'all',
  };

  Alignment _viewSceneAlignment() => switch (_view) {
    'future' => const Alignment(0, .42),
    'inbox' => const Alignment(0, .38),
    'done' => const Alignment(0, .32),
    'projects' || 'project' => const Alignment(0, .34),
    'focus' => const Alignment(0, .20),
    'review' => const Alignment(0, .35),
    _ => const Alignment(0, .35),
  };

  Widget _taskContent({double sideInset = 0}) {
    final inset = sideInset > 0
        ? EdgeInsets.fromLTRB(sideInset, 0, sideInset, 28)
        : const EdgeInsets.only(bottom: 28);
    if (_view == 'future' && _layout == 'calendar') {
      final tasks = WorkspaceRules.select(
        _controller.state,
        'today',
        _selectedOn,
      );
      return CustomScrollView(
        key: const Key('calendar-content'),
        slivers: [
          SliverPadding(
            padding: inset,
            sliver: SliverList.list(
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
                  dtr(
                    '$_selectedOn · ${tasks.length} 件任务',
                    '$_selectedOn · ${tasks.length} tasks',
                    '$_selectedOn · ${tasks.length} 件のタスク',
                    '$_selectedOn · 할 일 ${tasks.length}개',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (tasks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      dtr(
                        '当天暂无任务，可在上方添加。',
                        'No tasks for this day — add one above.',
                        'この日のタスクはありません。上から追加できます。',
                        '이날의 할 일이 없습니다. 위에서 추가해 보세요.',
                      ),
                    ),
                  ),
                ..._taskRows(tasks),
              ],
            ),
          ),
        ],
      );
    }
    final allScoped = _view == 'all' ? _allScopedTasks() : const <TodoTask>[];
    final tasks = _view == 'all'
        ? (_allStatus == 'pending'
              ? allScoped.where((t) => t.status != 'done').toList()
              : _allStatus == 'done'
              ? allScoped.where((t) => t.status == 'done').toList()
              : allScoped)
        : _view == 'project'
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
    if (_view == 'project' &&
        _project != null &&
        (_layout == 'kanban' || _layout == 'roadmap')) {
      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: inset,
            sliver: SliverList.list(
              children: [
                if (_layout == 'kanban')
                  ProjectKanbanBoard(
                    controller: _controller,
                    project: _project!,
                    today: _today,
                    busy: _busy,
                    onEditTask: (t) => _openTask(task: t),
                    onAddTask: () => _openTask(),
                  )
                else
                  ProjectRoadmapView(
                    controller: _controller,
                    project: _project!,
                    today: _today,
                    busy: _busy,
                    onEditTask: (t) => _openTask(task: t),
                  ),
                ProjectNotesCard(controller: _controller, project: _project!),
              ],
            ),
          ),
        ],
      );
    }
    if (_layout == 'quadrants')
      return Padding(
        padding: EdgeInsets.fromLTRB(sideInset, 0, sideInset, 24),
        child: TaskQuadrants(
          tasks: [...tasks, ...overdue],
          busy: _busy,
          taskBuilder: _taskRow,
          onMove: (task, quadrant) => unawaited(_moveTask(task, quadrant)),
        ),
      );
    if (_view == 'today') return _dailyList(tasks, overdue);
    if (_view == 'all') return _allTasksList(allScoped, sideInset: sideInset);
    if (_view == 'project' && _project != null) {
      return _projectTasksList(_project!, tasks, sideInset: sideInset);
    }
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: inset,
          sliver: SliverList.list(
            children: [
              SectionHeading(
                _view == 'all'
                    ? dtr('全部任务', 'All Tasks', 'すべてのタスク', '전체 할 일')
                    : _view == 'project'
                    ? dtr('项目任务', 'Project Tasks', 'プロジェクトタスク', '프로젝트 할 일')
                    : _view == 'inbox'
                    ? dtr('待安排的事', 'Inbox', '未定ボックス', '대기함')
                    : _view == 'done'
                    ? dtr('完成记录', 'Completed', '完了記録', '완료 기록')
                    : dtr('未来安排', 'Upcoming', '今後の予定', '다가오는 일정'),
                note: dtr(
                  '${tasks.length} 件事',
                  '${tasks.length} items',
                  '${tasks.length} 件',
                  '${tasks.length}개',
                ),
              ),
              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 28, bottom: 14),
                  child: Column(
                    children: [
                      AnimatedSproutLogo(
                        reduceMotion: _controller.state.settings.reduceMotion,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        dtr(
                          '这里还没有任务',
                          'No tasks here yet',
                          'ここにはまだタスクがありません',
                          '아직 등록된 할 일이 없습니다',
                        ),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        dtr(
                          '一件一件记下，逐件完成。',
                          'Write them down one by one, finish them one by one.',
                          '一つずつ書き留めて、一つずつ仕上げましょう。',
                          '하나씩 적어 두고, 차근차근 끝내 보세요.',
                        ),
                        style: TextStyle(color: context.muted),
                      ),
                    ],
                  ),
                ),
              _ruledTasks(tasks),
              if (_view == 'project' && _project != null)
                ProjectNotesCard(controller: _controller, project: _project!),
            ],
          ),
        ),
      ],
    );
  }

  String? get _effectiveAllProjectFilter {
    final filter = _allProjectFilter;
    if (filter == null || filter == '__none__') return filter;
    return _controller.state.project(filter) != null ? filter : null;
  }

  ({String from, String through})? _allRangeWindow() {
    if (_allRange == 'all') return null;
    final base = DateTime.parse('${_today}T12:00:00');
    if (_allRange == 'three-days') {
      return (from: _today, through: shiftDay(_today, 2));
    }
    if (_allRange == 'week') {
      final monday = base.subtract(Duration(days: base.weekday - 1));
      final sunday = monday.add(const Duration(days: 6));
      return (from: localDay(monday), through: localDay(sunday));
    }
    if (_allRange == 'month') {
      final first = DateTime(base.year, base.month, 1);
      final last = DateTime(base.year, base.month + 1, 0);
      return (from: localDay(first), through: localDay(last));
    }
    return null;
  }

  List<TodoTask> _allScopedTasks() {
    final all = WorkspaceRules.select(_controller.state, 'all', _today);
    final filter = _effectiveAllProjectFilter;
    final byProject = filter == null
        ? all
        : filter == '__none__'
        ? all.where((t) => t.projectId == null).toList()
        : all.where((t) => t.projectId == filter).toList();
    final window = _allRangeWindow();
    if (window == null) return byProject;
    bool overlaps(TodoTask t) {
      final period = WorkspaceRules.schedulePeriod(t);
      return period != null &&
          period.from.compareTo(window.through) <= 0 &&
          period.through.compareTo(window.from) >= 0;
    }
    final matchingChildParents = {
      for (final t in byProject)
        if (t.parentId != null && overlaps(t)) t.parentId!,
    };
    return byProject
        .where((t) => overlaps(t) || matchingChildParents.contains(t.id))
        .toList();
  }

  Widget _allFilterBar() {
    final colors = context.palette;
    final scoped = _allScopedTasks();
    final pendingCount = scoped.where((t) => t.status != 'done').length;
    final doingCount = scoped.where((t) => t.status == 'doing').length;
    final parentIds = scoped
        .map((t) => t.parentId)
        .whereType<String>()
        .toSet();
    final inboxCount = scoped
        .where(
          (t) =>
              t.status != 'done' &&
              t.scheduledOn == null &&
              !parentIds.contains(t.id),
        )
        .length;
    final doneCount = scoped.where((t) => t.status == 'done').length;
    final projectFilter = _effectiveAllProjectFilter;
    final activeProject = projectFilter != null && projectFilter != '__none__'
        ? _controller.state.project(projectFilter)
        : null;
    final projectLabel = projectFilter == null
        ? dtr('全部项目', 'All Projects', 'すべてのプロジェクト', '전체 프로젝트')
        : projectFilter == '__none__'
        ? dtr('个人待办', 'Personal', '個人タスク', '개인 할 일')
        : activeProject?.title ??
              dtr('全部项目', 'All Projects', 'すべてのプロジェクト', '전체 프로젝트');
    final hasCustomFilter =
        _allStatus != 'pending' || projectFilter != null || _allRange != 'all';

    Widget statChip({
      required String label,
      required int count,
      required bool active,
      Color? dotColor,
      VoidCallback? onTap,
      Key? key,
    }) => Material(
      key: key,
      color: active
          ? colors.primaryContainer
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? colors.primary.withValues(alpha: .45)
                  : colors.outlineVariant.withValues(alpha: .7),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                '$label $count',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? colors.onPrimaryContainer : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Widget statusPill(String value, String label) {
      final selected = _allStatus == value;
      return Material(
        key: Key('all-status-$value'),
        color: selected ? colors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: _busy
              ? null
              : () => setState(() => _allStatus = value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                color: selected ? colors.onPrimaryContainer : context.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Paper(
        key: const Key('all-filter-bar'),
        shadow: false,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                statChip(
                  label: dtr('待办', 'Open', '未完了', '할 일'),
                  count: pendingCount,
                  active: _allStatus == 'pending',
                  dotColor: colors.primary,
                  onTap: () => setState(() => _allStatus = 'pending'),
                ),
                if (doingCount > 0)
                  statChip(
                    label: dtr('进行中', 'Doing', '進行中', '진행 중'),
                    count: doingCount,
                    active: false,
                    dotColor: const Color(0xFF5D8768),
                    onTap: () => setState(() => _allStatus = 'pending'),
                  ),
                statChip(
                  label: dtr('待安排', 'Inbox', '未定', '대기함'),
                  count: inboxCount,
                  active: false,
                  dotColor: const Color(0xFFC68A38),
                  onTap: () => setState(() {
                    _view = 'inbox';
                    _projectId = null;
                  }),
                ),
                statChip(
                  label: dtr('已完成', 'Done', '完了', '완료됨'),
                  count: doneCount,
                  active: _allStatus == 'done',
                  dotColor: context.muted,
                  onTap: () => setState(() => _allStatus = 'done'),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: .7),
                    ),
                  ),
                    child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      statusPill(
                        'pending',
                        dtr('未完成', 'Open', '未完了', '미완료'),
                      ),
                      statusPill('all', dtr('全部', 'All', 'すべて', '전체')),
                      statusPill('done', dtr('已完成', 'Done', '完了', '완료됨')),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: .7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (val, text) in [
                        ('all', dtr('全部时间', 'Any Time', '全期間', '전체 기간')),
                        ('three-days', dtr('三日内', '3 Days', '3日以内', '3일 이내')),
                        ('week', dtr('本周', 'This Week', '今週', '이번 주')),
                        ('month', dtr('本月', 'This Month', '今月', '이번 달')),
                      ])
                        Material(
                          key: Key('all-range-$val'),
                          color: _allRange == val
                              ? colors.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: _busy
                                ? null
                                : () => setState(() => _allRange = val),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              child: Text(
                                text,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: _allRange == val
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: _allRange == val
                                      ? colors.onPrimaryContainer
                                      : context.muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Builder(
                  builder: (buttonContext) => Material(
                    key: const Key('all-project-filter'),
                    color: projectFilter != null
                        ? colors.primaryContainer.withValues(alpha: .65)
                        : colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _busy
                          ? null
                          : () async {
                              final box =
                                  buttonContext.findRenderObject()
                                      as RenderBox?;
                              final overlay =
                                  Navigator.of(buttonContext)
                                          .overlay
                                          ?.context
                                          .findRenderObject()
                                      as RenderBox?;
                              if (box == null || overlay == null) return;
                              final topLeft = box.localToGlobal(
                                Offset.zero,
                                ancestor: overlay,
                              );
                              final picked = await showJournalMenu<String>(
                                context: buttonContext,
                                anchorRect: topLeft & box.size,
                                width: 204,
                                entries: [
                                  JournalMenuEntry.item(
                                    value: '__all__',
                                    icon: Icons.layers_outlined,
                                    label: dtr(
                                      '全部项目',
                                      'All Projects',
                                      'すべてのプロジェクト',
                                      '전체 프로젝트',
                                    ),
                                    selected: projectFilter == null,
                                  ),
                                  JournalMenuEntry.item(
                                    value: '__none__',
                                    icon: Icons.person_outline_rounded,
                                    label: dtr(
                                      '个人待办（未归属项目）',
                                      'Personal (No project)',
                                      '個人タスク（プロジェクト未設定）',
                                      '개인 할 일 (프로젝트 없음)',
                                    ),
                                    selected: projectFilter == '__none__',
                                  ),
                                  if (_controller.state.projects.isNotEmpty)
                                    const JournalMenuEntry.divider(),
                                  for (final p in _controller.state.projects)
                                    JournalMenuEntry.item(
                                      value: p.id,
                                      icon: Icons.circle,
                                      label: p.status == 'archived'
                                          ? '${p.title}${dtr('（已归档）', ' (Archived)', '（アーカイブ）', ' (보관됨)')}'
                                          : p.title,
                                      selected: projectFilter == p.id,
                                    ),
                                ],
                              );
                              if (!mounted || picked == null) return;
                              setState(() {
                                _allProjectFilter = picked == '__all__'
                                    ? null
                                    : picked;
                              });
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: projectFilter != null
                                ? colors.primary.withValues(alpha: .45)
                                : colors.outlineVariant.withValues(alpha: .7),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (activeProject != null) ...[
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: Color(
                                    projectColorHex(activeProject.color),
                                  ),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ] else ...[
                              Icon(
                                Icons.folder_outlined,
                                size: 14,
                                color: context.muted,
                              ),
                              const SizedBox(width: 5),
                            ],
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                projectLabel,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: projectFilter != null
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              Icons.expand_more_rounded,
                              size: 15,
                              color: context.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (hasCustomFilter)
                  TextButton(
                    key: const Key('all-filter-reset'),
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _allStatus = 'pending';
                            _allRange = 'all';
                            _allProjectFilter = null;
                          }),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      dtr('重置', 'Reset', 'リセット', '초기화'),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  ({List<TodoTask> doing, List<TodoTask> priority, List<TodoTask> todo})
  _groupPendingWithStages(List<TodoTask> pendingTasks) {
    final ids = pendingTasks.map((t) => t.id).toSet();
    final roots = pendingTasks.where(
      (t) => t.parentId == null || !ids.contains(t.parentId),
    );
    final doing = <TodoTask>[];
    final priority = <TodoTask>[];
    final todo = <TodoTask>[];
    for (final root in roots) {
      final children = pendingTasks.where((c) => c.parentId == root.id).toList();
      final cluster = [root, ...children];
      if (cluster.any((t) => t.status == 'doing')) {
        doing.addAll(cluster);
      } else if (cluster.any((t) => t.important)) {
        priority.addAll(cluster);
      } else {
        todo.addAll(cluster);
      }
    }
    return (doing: doing, priority: priority, todo: todo);
  }

  Widget _allTasksList(List<TodoTask> scopedAll, {double sideInset = 0}) {
    final colors = context.palette;
    final inset = sideInset > 0
        ? EdgeInsets.symmetric(horizontal: sideInset)
        : EdgeInsets.zero;
    final pendingTasks = scopedAll.where((t) => t.status != 'done').toList();
    final doneTasks = scopedAll.where((t) => t.status == 'done').toList();
    final projectFilter = _effectiveAllProjectFilter;
    final activeProject = projectFilter != null && projectFilter != '__none__'
        ? _controller.state.project(projectFilter)
        : null;
    final scopeTitle = projectFilter == null
        ? dtr('当前范围', 'This scope', '現在の範囲', '현재 범위')
        : projectFilter == '__none__'
        ? dtr('个人待办', 'Personal tasks', '個人タスク', '개인 할 일')
        : dtr(
            '「${activeProject?.title ?? '所选项目'}」',
            '“${activeProject?.title ?? 'Selected project'}”',
            '「${activeProject?.title ?? '選択中のプロジェクト'}」',
            '「${activeProject?.title ?? '선택한 프로젝트'}」',
          );

    Widget doneCollapseBar() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Material(
          key: const Key('all-done-toggle'),
          color: colors.surfaceContainerLow,
          borderRadius: Journal.corners,
          child: InkWell(
            borderRadius: Journal.corners,
            onTap: () => setState(() => _allDoneExpanded = !_allDoneExpanded),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: Journal.corners,
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: .65),
                ),
              ),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: _allDoneExpanded ? 0 : -.25,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: context.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 17,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    dtr('已完成', 'Completed', '完了済み', '완료됨'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: .7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      dtr(
                        '${doneTasks.length} 件',
                        '${doneTasks.length}',
                        '${doneTasks.length} 件',
                        '${doneTasks.length}개',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _allDoneExpanded
                        ? dtr('收起', 'Collapse', '折りたたむ', '접기')
                        : dtr('点击展开', 'Expand', 'クリックで展開', '눌러서 펼치기'),
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
        JournalCollapsible(
          expanded: _allDoneExpanded,
          reduceMotion: _controller.state.settings.reduceMotion,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _ruledTasks(doneTasks),
          ),
        ),
      ],
    );

    Widget emptyCard({
      required String title,
      required String message,
      Key? cardKey,
      List<Widget> actions = const [],
    }) => Paper(
      key: cardKey,
      shadow: false,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      child: Wrap(
        spacing: 20,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          AnimatedSproutLogo(
            size: 82,
            reduceMotion: _controller.state.settings.reduceMotion,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Journal.heading(19)),
                const SizedBox(height: 6),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: context.muted,
                    height: 1.5,
                  ),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final children = <Widget>[];
    if (_allStatus == 'pending') {
      if (pendingTasks.isNotEmpty) {
        final groups = _groupPendingWithStages(pendingTasks);
        final sections = <(String, List<TodoTask>)>[
          if (groups.doing.isNotEmpty)
            (dtr('正在进行', 'In Progress', '進行中', '진행 중'), groups.doing),
          if (groups.priority.isNotEmpty)
            (dtr('重要事项', 'Priority', '重要タスク', '중요 항목'), groups.priority),
          if (groups.todo.isNotEmpty)
            (
              groups.doing.isEmpty && groups.priority.isEmpty
                  ? dtr('待办任务', 'To Do', '未完了タスク', '할 일')
                  : dtr('其余待办', 'Other Tasks', 'その他の未完了', '나머지 할 일'),
              groups.todo,
            ),
        ];
        for (var i = 0; i < sections.length; i++) {
          final (label, items) = sections[i];
          if (i > 0) children.add(const SizedBox(height: 14));
          children.add(
            SectionHeading(
              label,
              note: dtr(
                '${items.length} 件事',
                '${items.length} items',
                '${items.length} 件',
                '${items.length}개',
              ),
            ),
          );
          children.add(_ruledTasks(items));
        }
      } else if (doneTasks.isNotEmpty) {
        children.add(
          emptyCard(
            cardKey: const Key('all-cleared-card'),
            title: dtr(
              '手头待办已全部清空',
              'All caught up!',
              '手元の未完了タスクはすべて片付きました',
              '남은 할 일을 모두 비웠어요',
            ),
            message: dtr(
              '$scopeTitle已累计完成 ${doneTasks.length} 件事。念念不忘，必有回响，可以记下新目标，或随时展开下方回看记录。',
              '$scopeTitle has ${doneTasks.length} completed tasks. Add a new goal anytime, or expand below to look back.',
              '$scopeTitleでは累計 ${doneTasks.length} 件を完了しました。新しい目標を書き留めるか、下から記録を振り返れます。',
              '$scopeTitle에서 누적 ${doneTasks.length}개를 완료했습니다. 새 목표를 적거나 아래에서 완료 기록을 펼쳐 볼 수 있어요.',
            ),
            actions: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _openTask(),
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  dtr('记一件新事', 'New Task', '新しいタスク', '새 할 일'),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('all-cleared-toggle-done'),
                onPressed: () =>
                    setState(() => _allDoneExpanded = !_allDoneExpanded),
                icon: Icon(
                  _allDoneExpanded
                      ? Icons.expand_less_rounded
                      : Icons.history_rounded,
                  size: 16,
                ),
                label: Text(
                  _allDoneExpanded
                      ? dtr('收起已完成', 'Hide Completed', '完了済みを隠す', '완료 항목 접기')
                      : dtr(
                          '查看已完成 (${doneTasks.length})',
                          'View Completed (${doneTasks.length})',
                          '完了済みを表示 (${doneTasks.length})',
                          '완료 항목 보기 (${doneTasks.length})',
                        ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _view = 'projects';
                  _projectId = null;
                }),
                icon: const Icon(Icons.folder_outlined, size: 16),
                label: Text(
                  dtr('项目管理', 'Projects', 'プロジェクト', '프로젝트'),
                ),
              ),
            ],
          ),
        );
      } else {
        children.add(
          emptyCard(
            title: projectFilter != null
                ? dtr(
                    '当前筛选下还没有任务',
                    'No tasks match this filter',
                    '現在の条件に一致するタスクはありません',
                    '현재 필터에 해당하는 할 일이 없습니다',
                  )
                : dtr(
                    '这里还没有任务',
                    'No tasks here yet',
                    'ここにはまだタスクがありません',
                    '아직 등록된 할 일이 없습니다',
                  ),
            message: projectFilter != null
                ? dtr(
                    '$scopeTitle暂时没有记录任务，可以切换其他项目或直接添加新任务。',
                    'No tasks recorded in $scopeTitle yet. Switch projects or add a new task directly.',
                    '$scopeTitleにはまだタスクがありません。他のプロジェクトに切り替えるか、新しいタスクを追加してください。',
                    '$scopeTitle에 아직 기록된 할 일이 없습니다. 다른 프로젝트로 전환하거나 새 할 일을 추가해 보세요.',
                  )
                : dtr(
                    '一件一件记下，逐件完成。在上方输入框按回车即可快速记录。',
                    'Write them down one by one, finish them one by one. Press Enter in the box above to capture quickly.',
                    '一つずつ書き留めて、一つずつ仕上げましょう。上の入力欄でEnterを押すと素早く追加できます。',
                    '하나씩 적어 두고 차근차근 끝내 보세요. 위 입력창에서 Enter를 누르면 빠르게 기록됩니다.',
                  ),
            actions: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _openTask(),
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  dtr('添加任务', 'Add Task', 'タスクを追加', '할 일 추가'),
                ),
              ),
              if (projectFilter != null)
                OutlinedButton(
                  onPressed: () => setState(() => _allProjectFilter = null),
                  child: Text(
                    dtr(
                      '查看全部项目',
                      'Show All Projects',
                      'すべてのプロジェクトを表示',
                      '전체 프로젝트 보기',
                    ),
                  ),
                ),
            ],
          ),
        );
      }
      if (doneTasks.isNotEmpty) {
        children.add(doneCollapseBar());
      }
    } else if (_allStatus == 'done') {
      children.add(
        SectionHeading(
          dtr('已完成', 'Completed', '完了済み', '완료됨'),
          note: dtr(
            '${doneTasks.length} 件事',
            '${doneTasks.length} items',
            '${doneTasks.length} 件',
            '${doneTasks.length}개',
          ),
        ),
      );
      if (doneTasks.isEmpty) {
        children.add(
          emptyCard(
            title: dtr(
              '还没有已完成任务',
              'No completed tasks yet',
              '完了したタスクはまだありません',
              '아직 완료된 할 일이 없습니다',
            ),
            message: dtr(
              '$scopeTitle暂时还没有完成记录，先从手头的待办开始吧。',
              'No completed records in $scopeTitle yet — start with an open task.',
              '$scopeTitleにはまだ完了記録がありません。手元のタスクから始めましょう。',
              '$scopeTitle에 아직 완료 기록이 없습니다. 눈앞의 할 일부터 시작해 보세요.',
            ),
            actions: [
              OutlinedButton(
                onPressed: () => setState(() => _allStatus = 'pending'),
                child: Text(
                  dtr('回到未完成', 'View Open Tasks', '未完了に戻る', '미완료 보기'),
                ),
              ),
            ],
          ),
        );
      } else {
        children.add(_ruledTasks(doneTasks));
      }
    } else {
      if (pendingTasks.isEmpty && doneTasks.isEmpty) {
        children.add(
          emptyCard(
            title: projectFilter != null
                ? dtr(
                    '当前筛选下还没有任务',
                    'No tasks match this filter',
                    '現在の条件に一致するタスクはありません',
                    '현재 필터에 해당하는 할 일이 없습니다',
                  )
                : dtr(
                    '这里还没有任务',
                    'No tasks here yet',
                    'ここにはまだタスクがありません',
                    '아직 등록된 할 일이 없습니다',
                  ),
            message: dtr(
              '一件一件记下，逐件完成。',
              'Write them down one by one, finish them one by one.',
              '一つずつ書き留めて、一つずつ仕上げましょう。',
              '하나씩 적어 두고, 차근차근 끝내 보세요.',
            ),
            actions: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _openTask(),
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  dtr('添加任务', 'Add Task', 'タスクを追加', '할 일 추가'),
                ),
              ),
            ],
          ),
        );
      } else {
        if (pendingTasks.isNotEmpty) {
          children.add(
            SectionHeading(
              dtr('待办任务', 'To Do', '未完了タスク', '할 일'),
              note: dtr(
                '${pendingTasks.length} 件事',
                '${pendingTasks.length} items',
                '${pendingTasks.length} 件',
                '${pendingTasks.length}개',
              ),
            ),
          );
          children.add(_ruledTasks(pendingTasks));
        }
        if (doneTasks.isNotEmpty) {
          if (pendingTasks.isNotEmpty) children.add(const SizedBox(height: 16));
          children.add(
            SectionHeading(
              dtr('已完成', 'Completed', '完了済み', '완료됨'),
              note: dtr(
                '${doneTasks.length} 件事',
                '${doneTasks.length} items',
                '${doneTasks.length} 件',
                '${doneTasks.length}개',
              ),
            ),
          );
          children.add(_ruledTasks(doneTasks));
        }
      }
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: inset.add(const EdgeInsets.only(bottom: 28)),
          sliver: SliverList.list(children: children),
        ),
      ],
    );
  }

  Future<void> _completeProject(TodoProject project) async {
    if (_busy) return;
    await _controller.mutate(
      (state) => WorkspaceRules.upsertProject(
        state,
        project.copyWith(status: 'completed'),
      ),
    );
  }

  Widget _projectTasksList(
    TodoProject project,
    List<TodoTask> projectTasks, {
    double sideInset = 0,
  }) {
    final colors = context.palette;
    final inset = sideInset > 0
        ? EdgeInsets.symmetric(horizontal: sideInset)
        : EdgeInsets.zero;
    final pendingTasks = projectTasks.where((t) => t.status != 'done').toList();
    final doneTasks = projectTasks.where((t) => t.status == 'done').toList();
    final isCompleted = project.status == 'completed';
    final canFinishProject =
        pendingTasks.isEmpty &&
        doneTasks.isNotEmpty &&
        project.status != 'completed' &&
        project.status != 'archived';

    final children = <Widget>[];
    if (pendingTasks.isNotEmpty) {
      children.add(
        SectionHeading(
          dtr('项目任务', 'Project Tasks', 'プロジェクトタスク', '프로젝트 할 일'),
          note: dtr(
            '${pendingTasks.length} 件待办',
            '${pendingTasks.length} open',
            '未完了 ${pendingTasks.length} 件',
            '남은 할 일 ${pendingTasks.length}개',
          ),
        ),
      );
      children.add(_ruledTasks(pendingTasks));
    } else if (doneTasks.isNotEmpty) {
      children.add(
        Paper(
          key: const Key('project-cleared-card'),
          shadow: false,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
          child: Wrap(
            spacing: 20,
            runSpacing: 14,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.center,
            children: [
              AnimatedSproutLogo(
                size: 80,
                reduceMotion: _controller.state.settings.reduceMotion,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isCompleted
                          ? dtr(
                              '这个项目已圆满结项',
                              'Project Completed!',
                              'このプロジェクトは完遂しました',
                              '이 프로젝트가 성공적으로 마무리되었습니다',
                            )
                          : dtr(
                              '本项目任务已全部完成',
                              'All project tasks completed!',
                              'プロジェクトのタスクをすべて完了しました',
                              '이 프로젝트의 할 일을 모두 완료했어요',
                            ),
                      style: Journal.heading(19),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isCompleted
                          ? dtr(
                              '共完成 ${doneTasks.length} 件事。念念不忘，必有回响，可随时展开下方回看完成记录。',
                              'Completed ${doneTasks.length} tasks in total. Expand below anytime to revisit your progress.',
                              '合計 ${doneTasks.length} 件を完了しました。下を展開するといつでも記録を振り返れます。',
                              '총 ${doneTasks.length}개의 할 일을 완료했습니다. 아래를 펼쳐 언제든 완료 기록을 돌아볼 수 있어요.',
                            )
                          : dtr(
                              '全部 ${doneTasks.length} 件事都已推进完成！可以顺手标记项目结项，或在下方展开回看记录。',
                              'All ${doneTasks.length} tasks are done! Mark the project completed, or expand below to review.',
                              '全 ${doneTasks.length} 件が完了しました！プロジェクトを完了にするか、下から記録を確認できます。',
                              '${doneTasks.length}개의 할 일을 모두 끝냈어요! 프로젝트를 완료 처리하거나 아래에서 기록을 확인해 보세요.',
                            ),
                      style: TextStyle(
                        fontSize: 13.5,
                        color: context.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (canFinishProject)
                          FilledButton.icon(
                            key: const Key('project-mark-completed'),
                            onPressed: _busy
                                ? null
                                : () => unawaited(_completeProject(project)),
                            icon: const Icon(
                              Icons.celebration_outlined,
                              size: 16,
                            ),
                            label: Text(
                              dtr(
                                '标记项目结项',
                                'Complete Project',
                                'プロジェクトを完了にする',
                                '프로젝트 완료 표시',
                              ),
                            ),
                          ),
                        OutlinedButton.icon(
                          key: const Key('project-cleared-toggle-done'),
                          onPressed: () => setState(
                            () => _projectDoneExpanded = !_projectDoneExpanded,
                          ),
                          icon: Icon(
                            _projectDoneExpanded
                                ? Icons.expand_less_rounded
                                : Icons.history_rounded,
                            size: 16,
                          ),
                          label: Text(
                            _projectDoneExpanded
                                ? dtr(
                                    '收起已完成',
                                    'Hide Completed',
                                    '完了済みを隠す',
                                    '완료 항목 접기',
                                  )
                                : dtr(
                                    '查看已完成 (${doneTasks.length})',
                                    'View Completed (${doneTasks.length})',
                                    '完了済みを表示 (${doneTasks.length})',
                                    '완료 항목 보기 (${doneTasks.length})',
                                  ),
                          ),
                        ),
                        if (!isCompleted)
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _openTask(),
                            icon: const Icon(Icons.add, size: 16),
                            label: Text(
                              dtr(
                                '添加新任务',
                                'Add Task',
                                '新しいタスクを追加',
                                '새 할 일 추가',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      children.add(
        SectionHeading(
          dtr('项目任务', 'Project Tasks', 'プロジェクトタスク', '프로젝트 할 일'),
          note: dtr('0 件事', '0 items', '0 件', '0개'),
        ),
      );
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 14),
          child: Column(
            children: [
              AnimatedSproutLogo(
                reduceMotion: _controller.state.settings.reduceMotion,
              ),
              const SizedBox(height: 10),
              Text(
                dtr(
                  '这里还没有任务',
                  'No tasks here yet',
                  'ここにはまだタスクがありません',
                  '아직 등록된 할 일이 없습니다',
                ),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                dtr(
                  '一件一件记下，逐件完成。',
                  'Write them down one by one, finish them one by one.',
                  '一つずつ書き留めて、一つずつ仕上げましょう。',
                  '하나씩 적어 두고, 차근차근 끝내 보세요.',
                ),
                style: TextStyle(color: context.muted),
              ),
            ],
          ),
        ),
      );
    }

    if (doneTasks.isNotEmpty) {
      children.add(const SizedBox(height: 16));
      children.add(
        Material(
          key: const Key('project-done-toggle'),
          color: colors.surfaceContainerLow,
          borderRadius: Journal.corners,
          child: InkWell(
            borderRadius: Journal.corners,
            onTap: () =>
                setState(() => _projectDoneExpanded = !_projectDoneExpanded),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: Journal.corners,
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: .65),
                ),
              ),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: _projectDoneExpanded ? 0 : -.25,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: context.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 17,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    dtr('已完成', 'Completed', '完了済み', '완료됨'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: .7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      dtr(
                        '${doneTasks.length} 件',
                        '${doneTasks.length}',
                        '${doneTasks.length} 件',
                        '${doneTasks.length}개',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _projectDoneExpanded
                        ? dtr('收起', 'Collapse', '折りたたむ', '접기')
                        : dtr('点击展开', 'Expand', 'クリックで展開', '눌러서 펼치기'),
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      children.add(
        JournalCollapsible(
          expanded: _projectDoneExpanded,
          reduceMotion: _controller.state.settings.reduceMotion,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _ruledTasks(doneTasks),
          ),
        ),
      );
    }

    children.add(ProjectNotesCard(controller: _controller, project: project));

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: inset.add(const EdgeInsets.only(bottom: 28)),
          sliver: SliverList.list(children: children),
        ),
      ],
    );
  }

  List<TodoTask> _todayEmptySuggestions() {
    final inbox = WorkspaceRules.select(_controller.state, 'inbox', _today);
    if (inbox.length >= 3) return inbox.take(3).toList();
    final seen = {for (final t in inbox) t.id};
    final parents = _controller.state.tasks
        .map((t) => t.parentId)
        .whereType<String>()
        .toSet();
    final activeProjectIds = {
      for (final p in _controller.state.projects)
        if (p.status == 'active') p.id,
    };
    final extra = _controller.state.tasks.where(
      (t) =>
          t.status != 'done' &&
          !parents.contains(t.id) &&
          !seen.contains(t.id) &&
          t.scheduledOn != _dayOn &&
          t.projectId != null &&
          activeProjectIds.contains(t.projectId),
    );
    return [...inbox, ...extra].take(3).toList();
  }

  Future<void> _rescheduleOverdueBatch(
    List<TodoTask> overdue, {
    required bool toInbox,
  }) async {
    if (_busy || overdue.isEmpty) return;
    final ids = {for (final t in overdue) t.id};
    await _controller.mutate((state) {
      var next = state;
      final now = DateTime.now();
      for (final id in ids) {
        final current = next.task(id);
        if (current == null || current.status == 'done') continue;
        final updated = toInbox
            ? current.copyWith(scheduledOn: null, startOn: null, dueOn: null)
            : current.copyWith(scheduledOn: _dayOn);
        next = WorkspaceRules.upsertTask(next, updated, now);
      }
      return next;
    });
  }

  Future<void> _scheduleTaskToDay(TodoTask task, String day) async {
    if (_busy) return;
    await _controller.mutate((state) {
      final current = state.task(task.id);
      if (current == null || current.status == 'done') return state;
      return WorkspaceRules.upsertTask(
        state,
        current.copyWith(scheduledOn: day),
        DateTime.now(),
      );
    });
  }

  Future<void> _scheduleTaskToSelectedDay(TodoTask task) =>
      _scheduleTaskToDay(task, _dayOn);

  Widget _dailyList(List<TodoTask> tasks, List<TodoTask> overdue) {
    final today = _dayOn == _today;
    final suggestions = tasks.isEmpty ? _todayEmptySuggestions() : const <TodoTask>[];
    final colors = context.palette;
    final groups = [
      (
        'doing',
        dtr('正在进行', 'In Progress', '進行中', '진행 중'),
        tasks.where((t) => t.status == 'doing').toList(),
        context.palette.primary,
      ),
      (
        'priority',
        today
            ? dtr('今日重点', 'Today’s Priority', '今日の重点', '오늘의 중점')
            : dtr('当天重点', 'Day’s Priority', '当日の重点', '그날의 중점'),
        tasks.where((t) => t.status == 'todo' && t.important).toList(),
        Journal.highlight,
      ),
      (
        'todo',
        today
            ? dtr('今日待办', 'Today’s Tasks', '今日のタスク', '오늘의 할 일')
            : dtr('当天待办', 'Day’s Tasks', '当日のタスク', '그날의 할 일'),
        tasks.where((t) => t.status == 'todo' && !t.important).toList(),
        Colors.transparent,
      ),
      (
        'overdue',
        dtr('此前未完成', 'Overdue', '以前の未完了', '이전 미완료'),
        overdue,
        Colors.transparent,
      ),
      (
        'completed',
        dtr('已完成', 'Completed', '完了済み', '완료됨'),
        tasks.where((t) => t.status == 'done').toList(),
        Colors.transparent,
      ),
    ];
    return ListView(
      key: ValueKey('daily-$_dayOn'),
      children: [
        if (tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Paper(
              shadow: false,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                children: [
                  const SketchArt(kind: 'letter', width: 124),
                  const SizedBox(height: 6),
                  Text(
                    today
                        ? dtr(
                            '今天还没有安排',
                            'Nothing scheduled for today',
                            '今日の予定はまだありません',
                            '오늘 예정된 할 일이 없습니다',
                          )
                        : dtr(
                            '这天还没有安排',
                            'Nothing scheduled for this day',
                            'この日の予定はまだありません',
                            '이날 예정된 할 일이 없습니다',
                          ),
                    style: Journal.heading(18),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    suggestions.isEmpty
                        ? dtr(
                            '在上方记下一件事，或从待安排中挑选。',
                            'Add a task above, or pick one from Inbox.',
                            '上から追加するか、未定ボックスから選びましょう。',
                            '위에서 할 일을 적거나 대기함에서 골라 보세요.',
                          )
                        : (today
                              ? dtr(
                                  '可以从下面直接挑一件加入今天，或在上方快速记下新事。',
                                  'Pick an item below for Today, or jot a new one above.',
                                  '下から選んで今日に追加するか、上から新しいタスクを記録できます。',
                                  '아래에서 바로 골라 오늘에 추가하거나 위에서 새 할 일을 적어 보세요.',
                                )
                              : dtr(
                                  '可以从下面直接挑一件加入当天，或在上方快速记下新事。',
                                  'Pick an item below for this day, or jot a new one above.',
                                  '下から選んでこの日に追加するか、上から新しいタスクを記録できます。',
                                  '아래에서 바로 골라 이날에 추가하거나 위에서 새 할 일을 적어 보세요.',
                                )),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: Journal.corners,
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: .65),
                        ),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < suggestions.length; i++) ...[
                            if (i > 0) const JournalRule(),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          suggestions[i].title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        if (_controller.state.project(
                                              suggestions[i].projectId,
                                            )
                                            case final proj?)
                                          Text(
                                            proj.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: context.muted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    key: Key('pick-today-${suggestions[i].id}'),
                                    onPressed: _busy
                                        ? null
                                        : () => unawaited(
                                            _scheduleTaskToSelectedDay(
                                              suggestions[i],
                                            ),
                                          ),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      minimumSize: const Size(0, 28),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: Text(
                                      today
                                          ? dtr(
                                              '加入今天',
                                              'Add to Today',
                                              '今日に追加',
                                              '오늘에 추가',
                                            )
                                          : dtr(
                                              '加入当天',
                                              'Add to Day',
                                              'この日に追加',
                                              '이날에 추가',
                                            ),
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => setState(() => _view = 'inbox'),
                    child: Text(
                      dtr(
                        '查看待安排 →',
                        'Open Inbox →',
                        '未定ボックスを見る →',
                        '대기함 보기 →',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final (id, title, items, color) in groups)
          if (items.isNotEmpty) ...[
            const SizedBox(height: 12),
            InkWell(
              key: Key('daily-$id'),
              onTap: () => setState(() {
                if (!_collapsedGroups.remove(id)) _collapsedGroups.add(id);
              }),
              child: Container(
                height: 38,
                child: Row(
                  children: [
                    AnimatedRotation(
                      turns: _collapsedGroups.contains(id) ? -.25 : 0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.expand_more,
                        size: 18,
                        color: context.muted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    CustomPaint(
                      painter: color == Colors.transparent
                          ? null
                          : MarkerStroke(
                              id == 'priority'
                                  ? color.withValues(
                                      alpha:
                                          context.palette.brightness ==
                                              Brightness.dark
                                          ? .3
                                          : .75,
                                    )
                                  : color.withValues(alpha: .22),
                            ),
                      child: Text(
                        title,
                        style: Journal.brand.copyWith(
                          fontSize: 18,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${items.length}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (id == 'overdue') ...[
                      const Spacer(),
                      TextButton.icon(
                        key: const Key('overdue-move-all-today'),
                        onPressed: _busy
                            ? null
                            : () => unawaited(
                                _rescheduleOverdueBatch(items, toInbox: false),
                              ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.wb_sunny_outlined, size: 14),
                        label: Text(
                          today
                              ? dtr(
                                  '全部顺延到今天',
                                  'Move All to Today',
                                  'すべて今日へ順延',
                                  '모두 오늘로 순연',
                                )
                              : dtr(
                                  '全部移到当天',
                                  'Move All to Day',
                                  'すべてこの日へ移動',
                                  '모두 이날로 이동',
                                ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        key: const Key('overdue-move-all-inbox'),
                        onPressed: _busy
                            ? null
                            : () => unawaited(
                                _rescheduleOverdueBatch(items, toInbox: true),
                              ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: context.muted,
                        ),
                        child: Text(
                          dtr(
                            '放回待安排',
                            'Move to Inbox',
                            '未定ボックスへ戻す',
                            '대기함으로 이동',
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            JournalCollapsible(
              expanded: !_collapsedGroups.contains(id),
              reduceMotion: _controller.state.settings.reduceMotion,
              child: Paper(
                shadow: false,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  children: [
                    for (final task in items) ...[
                      if (task != items.first) const JournalRule(),
                      _taskRow(task),
                    ],
                  ],
                ),
              ),
            ),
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

  Widget _ruledTasks(List<TodoTask> tasks) => tasks.isEmpty
      ? const SizedBox.shrink()
      : Paper(
          shadow: false,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(children: _taskRows(tasks)),
        );

  Future<void> _taskMenu(TodoTask task, Offset at) async {
    if (_busy || _dialogOpen) return;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final local = overlay.globalToLocal(at);
    final canAct =
        task.status != 'done' &&
        !_controller.state.tasks.any((t) => t.parentId == task.id);
    final tomorrow = shiftDay(_today, 1);
    final action = await showJournalMenu<String>(
      context: context,
      anchorRect: Rect.fromLTWH(local.dx, local.dy, 0, 0),
      width: 172,
      entries: [
        JournalMenuEntry.item(
          value: 'edit',
          icon: Icons.edit_outlined,
          label: dtr('编辑任务', 'Edit Task', 'タスクを編集', '할 일 편집'),
        ),
        if (canAct) ...[
          JournalMenuEntry.item(
            value: 'activity',
            icon: task.status == 'doing'
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            label: task.status == 'doing'
                ? dtr('回到待办', 'Back to To Do', '未着手に戻す', '할 일로 되돌리기')
                : dtr('开始任务', 'Start Task', '着手する', '시작하기'),
          ),
          JournalMenuEntry.item(
            value: 'focus',
            icon: Icons.timer_outlined,
            label: _controller.focus.state.active
                ? dtr('查看计时', 'View Timer', 'タイマーを見る', '타이머 보기')
                : dtr('专注', 'Focus', '集中する', '집중'),
          ),
          JournalMenuEntry.item(
            value: 'priority',
            icon: task.important
                ? Icons.star_rounded
                : Icons.star_outline_rounded,
            label: task.important
                ? dtr('取消重要', 'Unmark Priority', '重要を解除', '중요 해제')
                : dtr('标记重要', 'Mark Priority', '重要にする', '중요 표시'),
          ),
          const JournalMenuEntry.divider(),
          if (task.scheduledOn != _today)
            JournalMenuEntry.item(
              value: 'today',
              icon: Icons.today_outlined,
              label: dtr('移到今天', 'Move to Today', '今日へ移動', '오늘로 이동'),
            ),
          if (task.scheduledOn != tomorrow)
            JournalMenuEntry.item(
              value: 'tomorrow',
              icon: Icons.event_outlined,
              label: dtr('移到明天', 'Move to Tomorrow', '明日へ移動', '내일로 이동'),
            ),
        ],
        if (task.kind == 'stage')
          JournalMenuEntry.item(
            value: 'child',
            icon: Icons.add_rounded,
            label: dtr('添加子任务', 'Add Subtask', 'サブタスクを追加', '하위 할 일 추가'),
          ),
      ],
    );
    if (!mounted || _busy || action == null) return;
    switch (action) {
      case 'edit':
        await _openTask(task: task);
      case 'child':
        await _openTask(parent: task);
      case 'activity':
        await _changeDailyTask(task);
      case 'priority':
        await _changeDailyTask(task, priority: true);
      case 'focus':
        _openFocus(task);
      case 'today':
      case 'tomorrow':
        await _controller.mutate((state) {
          final current = state.task(task.id);
          if (current == null || current.status == 'done') return state;
          return WorkspaceRules.upsertTask(
            state,
            current.copyWith(
              scheduledOn: action == 'today' ? _today : tomorrow,
            ),
            DateTime.now(),
          );
        });
    }
  }

  Widget _taskRow(TodoTask task) {
    final state = _controller.state;
    final progress = WorkspaceRules.progress(state, task.id);
    final daily = _view == 'today' && _layout != 'quadrants';
    final isInbox = _view == 'inbox' && _layout != 'quadrants';
    final actionable = daily && task.status != 'done' && progress.total == 0;
    final inboxActionable =
        isInbox && task.status != 'done' && progress.total == 0;
    final project = state.project(task.projectId);
    final showProjectBadge = project != null && _view != 'project';
    final badges = <String>[
      if (task.kind == 'stage')
        progress.total == 0
            ? dtr('总任务', 'Stage', '親タスク', '상위 할 일')
            : dtr(
                '总任务 · ${progress.completed}/${progress.total} 子任务',
                'Stage · ${progress.completed}/${progress.total} subtasks',
                '親タスク · ${progress.completed}/${progress.total} サブタスク',
                '상위 할 일 · 하위 ${progress.completed}/${progress.total}',
              ),
      if (task.parentId != null)
        '↳ ${state.task(task.parentId!)?.title ?? dtr('总任务', 'Stage', '親タスク', '상위 할 일')}',
      switch (task.category) {
        'work' => dtr('工作', 'Work', '仕事', '업무'),
        'study' => dtr('学习', 'Study', '学習', '학습'),
        'life' => dtr('生活', 'Life', '生活', '생활'),
        'entertainment' => dtr('娱乐', 'Leisure', '娯楽', '여가'),
        _ => task.category,
      },
      if (task.scheduledOn != null && (!daily || task.scheduledOn != _today))
        dtr(
          '安排 ${task.scheduledOn}',
          'Scheduled ${task.scheduledOn}',
          '予定 ${task.scheduledOn}',
          '예정 ${task.scheduledOn}',
        ),
      if (task.dueOn != null)
        dtr(
          '截止 ${task.dueOn}',
          'Due ${task.dueOn}',
          '期限 ${task.dueOn}',
          '마감 ${task.dueOn}',
        ),
      if (task.reminderAt != null && task.status != 'done')
        dtr(
          '提醒 ${reminderLabel(task.reminderAt!)}',
          'Remind ${reminderLabel(task.reminderAt!)}',
          '通知 ${reminderLabel(task.reminderAt!)}',
          '알림 ${reminderLabel(task.reminderAt!)}',
        ),
    ];
    final colors = context.palette;
    final done = task.status == 'done';
    final doing = task.status == 'doing';
    final tomorrow = shiftDay(_today, 1);

    return _TaskRowHoverScope(
      key: ValueKey('row-hover-${task.id}'),
      builder: (context, hovered) {
        Widget hoverReveal({required Widget child, bool keepVisible = false}) =>
            AnimatedOpacity(
              opacity: (hovered || keepVisible) ? 1.0 : 0.0,
              duration: _controller.state.settings.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 140),
              child: child,
            );

        return GestureDetector(
          onSecondaryTapDown: _busy
              ? null
              : (details) => _taskMenu(task, details.globalPosition),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: EdgeInsets.only(
              left: task.parentId == null ? 0 : 14,
              top: 5,
              bottom: 5,
            ),
            child: AnimatedContainer(
              duration: _controller.state.settings.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: daily && doing
                    ? colors.primaryContainer.withValues(alpha: .5)
                    : hovered
                    ? colors.surfaceContainerLow.withValues(alpha: .72)
                    : Colors.transparent,
                borderRadius: Journal.corners,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: Journal.corners,
                child: Row(
                  children: [
                    AnimatedScale(
                      scale: done ? 1.06 : 1.0,
                      duration: _controller.state.settings.reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      child: Checkbox(
                        key: Key('complete-${task.id}'),
                        value: done,
                        onChanged: _busy || progress.total > 0
                            ? null
                            : (_) => _toggle(task),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: _busy ? null : () => _openTask(task: task),
                        borderRadius: Journal.corners,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.title,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: done
                                      ? FontWeight.normal
                                      : FontWeight.w500,
                                  color: done ? context.muted : colors.onSurface,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              if (task.nextStep.isNotEmpty && !done)
                                Text(
                                  '↳ ${task.nextStep}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.primary,
                                  ),
                                ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 7,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (task.important && !actionable)
                                    _badge(
                                      dtr('★ 重要', '★ Priority', '★ 重要', '★ 중요'),
                                      colors.secondaryContainer,
                                      colors.onSecondaryContainer,
                                    ),
                                  if (task.urgent)
                                    _badge(
                                      dtr('⚡ 紧急', '⚡ Urgent', '⚡ 緊急', '⚡ 긴급'),
                                      colors.errorContainer,
                                      colors.onErrorContainer,
                                    ),
                                  if (doing &&
                                      (!daily || task.scheduledOn != _dayOn))
                                    _badge(
                                      dtr(
                                        '进行中',
                                        'In Progress',
                                        '進行中',
                                        '진행 중',
                                      ),
                                      colors.primaryContainer,
                                      colors.onPrimaryContainer,
                                    ),
                                  if (showProjectBadge)
                                    _projectBadge(project),
                                  for (final badge in badges)
                                    Text(
                                      badge,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                ],
                              ),
                              if (progress.total > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: JournalProgress(
                                    value: progress.completed / progress.total,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (inboxActionable)
                      hoverReveal(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _miniSchedulePill(
                              key: Key('inbox-today-${task.id}'),
                              label: dtr('今天', 'Today', '今日', '오늘'),
                              icon: Icons.wb_sunny_outlined,
                              primary: true,
                              onTap: () =>
                                  unawaited(_scheduleTaskToDay(task, _today)),
                            ),
                            const SizedBox(width: 4),
                            _miniSchedulePill(
                              key: Key('inbox-tomorrow-${task.id}'),
                              label: dtr('明天', 'Tomorrow', '明日', '내일'),
                              icon: Icons.event_outlined,
                              primary: false,
                              onTap: () =>
                                  unawaited(_scheduleTaskToDay(task, tomorrow)),
                            ),
                            const SizedBox(width: 2),
                          ],
                        ),
                      ),
                    if (actionable) ...[
                      hoverReveal(
                        keepVisible: doing,
                        child: IconButton(
                          key: Key('activity-${task.id}'),
                          tooltip: doing
                              ? dtr(
                                  '回到待办',
                                  'Back to To Do',
                                  '未着手に戻す',
                                  '할 일로 되돌리기',
                                )
                              : dtr('开始', 'Start', '開始', '시작'),
                          onPressed: _busy ? null : () => _changeDailyTask(task),
                          icon: Icon(
                            doing
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded,
                            color: colors.primary,
                            size: 20,
                          ),
                        ),
                      ),
                      hoverReveal(
                        child: IconButton(
                          key: Key('focus-${task.id}'),
                          tooltip: _controller.focus.state.active
                              ? dtr('查看计时', 'View Timer', 'タイマーを見る', '타이머 보기')
                              : dtr('专注', 'Focus', '集中する', '집중'),
                          onPressed: _busy ? null : () => _openFocus(task),
                          icon: const Icon(Icons.timer_outlined, size: 19),
                        ),
                      ),
                      hoverReveal(
                        keepVisible: task.important,
                        child: IconButton(
                          key: Key('priority-${task.id}'),
                          tooltip: task.important
                              ? dtr(
                                  '取消重要',
                                  'Unmark Priority',
                                  '重要を解除',
                                  '중요 해제',
                                )
                              : dtr(
                                  '标记重要',
                                  'Mark Priority',
                                  '重要にする',
                                  '중요 표시',
                                ),
                          onPressed: _busy
                              ? null
                              : () => _changeDailyTask(task, priority: true),
                          icon: Icon(
                            task.important
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: task.important
                                ? const Color(0xffd49c2c)
                                : context.muted,
                            size: 21,
                          ),
                        ),
                      ),
                    ],
                    if (task.kind == 'stage' && task.parentId == null)
                      hoverReveal(
                        keepVisible: progress.total == 0,
                        child: IconButton(
                          key: Key('add-child-${task.id}'),
                          tooltip: dtr(
                            '添加子任务',
                            'Add Subtask',
                            'サブタスクを追加',
                            '하위 할 일 추가',
                          ),
                          onPressed: _busy
                              ? null
                              : () => _openTask(parent: task),
                          icon: const Icon(Icons.add, size: 19),
                        ),
                      ),
                    hoverReveal(
                      child: Builder(
                        builder: (button) => IconButton(
                          tooltip: dtr(
                            '更多操作',
                            'More actions',
                            'その他の操作',
                            '더보기',
                          ),
                          onPressed: _busy
                              ? null
                              : () {
                                  final box =
                                      button.findRenderObject() as RenderBox;
                                  _taskMenu(
                                    task,
                                    box.localToGlobal(
                                      Offset(0, box.size.height),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.more_horiz, size: 19),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _miniSchedulePill({
    Key? key,
    required String label,
    required IconData icon,
    required bool primary,
    required VoidCallback onTap,
  }) {
    final colors = context.palette;
    return Material(
      key: key,
      color: primary
          ? colors.primaryContainer.withValues(alpha: .72)
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: primary
                  ? colors.primary.withValues(alpha: .35)
                  : colors.outlineVariant.withValues(alpha: .65),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 12.5,
                color: primary ? colors.onPrimaryContainer : context.muted,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: primary ? colors.onPrimaryContainer : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _projectBadge(TodoProject project) {
    final accent = Color(projectColorHex(project.color));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: .28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            project.title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String label, Color background, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
    ),
  );

  Widget _projectList(double sideInset) {
    final colors = context.palette;
    final allProjects = _controller.state.projects;
    final counts = {
      'all': allProjects.length,
      'active': allProjects.where((p) => p.status == 'active').length,
      'paused': allProjects.where((p) => p.status == 'paused').length,
      'completed': allProjects.where((p) => p.status == 'completed').length,
      'archived': allProjects.where((p) => p.status == 'archived').length,
    };
    final effectiveFilter =
        _projectStatusFilter == 'active' &&
            counts['active'] == 0 &&
            allProjects.isNotEmpty
        ? 'all'
        : _projectStatusFilter;
    final visible = effectiveFilter == 'all'
        ? allProjects
        : allProjects.where((p) => p.status == effectiveFilter).toList();

    return ListenableBuilder(
      listenable: _controller.teams,
      builder: (context, _) {
        final teamProjects = _controller.teams.myProjects;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: sideInset),
              sliver: SliverList.list(
                children: [
                  if (allProjects.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in [
                          ('active', dtr('进行中', 'Active', '進行中', '진행 중')),
                          ('paused', dtr('暂歇', 'Paused', '一時休止', '일시중지')),
                          ('completed', dtr('已完成', 'Completed', '完了', '완료')),
                          ('archived', dtr('已归档', 'Archived', 'アーカイブ', '보관됨')),
                          ('all', dtr('全部', 'All', 'すべて', '전체')),
                        ])
                          ChoiceChip(
                            label: Text('${entry.$2} ${counts[entry.$1] ?? 0}'),
                            selected: effectiveFilter == entry.$1,
                            onSelected: (_) => setState(
                              () => _projectStatusFilter = entry.$1,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (allProjects.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 32, bottom: 16),
                      child: Column(
                        children: [
                          AnimatedSproutLogo(
                            reduceMotion:
                                _controller.state.settings.reduceMotion,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            dtr(
                              '暂无项目。可以从手帐模板快速建一个，或先记录独立待办。',
                              'No projects yet. Create one quickly from a starter template, or jot down standalone tasks first.',
                              'まだプロジェクトがありません。テンプレートから素早く作成するか、個人タスクから始めましょう。',
                              '아직 프로젝트가 없습니다. 템플릿으로 빠르게 만들거나 개인 할 일부터 기록해 보세요.',
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          dtr(
                            '当前状态下还没有项目',
                            'No projects with this status',
                            'このステータスのプロジェクトはありません',
                            '현재 상태에 해당하는 프로젝트가 없습니다',
                          ),
                          style: TextStyle(color: context.muted),
                        ),
                      ),
                    ),
                  for (final project in visible)
                    _buildProjectListCard(context, project, colors),
                  if (_controller.isLoggedIn && teamProjects.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    SectionHeading(
                      dtr(
                        '小队协作项目',
                        'Squad Projects',
                        '小隊の共同プロジェクト',
                        '소대 협업 프로젝트',
                      ),
                      note: dtr(
                        '${teamProjects.length} 个',
                        '${teamProjects.length}',
                        '${teamProjects.length} 件',
                        '${teamProjects.length}개',
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final item in teamProjects)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() {
                            _pendingTeamId = item.teamId;
                            _pendingTeamProjectId = item.project.id;
                            _view = 'teams';
                          }),
                          child: AccentStripCard(
                            accent: Color(
                              projectColorHex(item.project.color),
                            ),
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.primaryContainer,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        item.teamName,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: colors.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        item.project.title,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      dtr(
                                        '${item.project.doneTasks} / ${item.project.totalTasks} 完成',
                                        '${item.project.doneTasks} / ${item.project.totalTasks} done',
                                        '${item.project.doneTasks} / ${item.project.totalTasks} 完了',
                                        '${item.project.doneTasks} / ${item.project.totalTasks} 완료',
                                      ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context.muted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                JournalProgress(value: item.project.ratio),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProjectListCard(
    BuildContext context,
    TodoProject project,
    ColorScheme colors,
  ) {
    final accent = Color(projectColorHex(project.color));
    final health = projectHealthSummary(
      _controller.state,
      project,
      _today,
      focusRecords: _controller.focus.state.records,
    );
    final dueText =
        health.daysRemaining == null ||
            project.status == 'completed' ||
            project.status == 'archived'
        ? null
        : health.daysRemaining! < 0
        ? dtr(
            '逾期 ${health.daysRemaining!.abs()} 天',
            '${health.daysRemaining!.abs()}d overdue',
            '${health.daysRemaining!.abs()}日超過',
            '${health.daysRemaining!.abs()}일 지남',
          )
        : health.daysRemaining == 0
        ? dtr('今天截止', 'Due today', '今日が期限', '오늘 마감')
        : dtr(
            '剩 ${health.daysRemaining} 天',
            '${health.daysRemaining}d left',
            '残り ${health.daysRemaining} 日',
            '${health.daysRemaining}일 남음',
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() {
          _view = 'project';
          if (_projectId != project.id) _projectDoneExpanded = false;
          _projectId = project.id;
        }),
        child: AccentStripCard(
          accent: accent,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      projectStatusLabels[project.status] ??
                          dtr('进行中', 'Active', '進行中', '진행 중'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  if (dueText != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      dueText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: health.daysRemaining! < 0
                            ? const Color(0xFFC06A4B)
                            : context.muted,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      project.title,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: dtr(
                      '邀请别人一起做',
                      'Invite collaborators',
                      'メンバーを招待して共同作業',
                      '함께할 멤버 초대',
                    ),
                    onPressed: _busy
                        ? null
                        : () => _openInviteCollaborate(project),
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 19),
                  ),
                  IconButton(
                    tooltip: dtr(
                      '设定完工奖励',
                      'Set completion reward',
                      '完遂ご褒美を設定',
                      '완수 보상 설정',
                    ),
                    onPressed: _busy
                        ? null
                        : () => _openReward(
                            targetKind: 'project',
                            targetId: project.id,
                          ),
                    icon: const Icon(Icons.card_giftcard_outlined, size: 19),
                  ),
                  IconButton(
                    tooltip: dtr(
                      '项目设置',
                      'Project settings',
                      'プロジェクト設定',
                      '프로젝트 설정',
                    ),
                    onPressed: _busy ? null : () => _openProject(project),
                    icon: const Icon(Icons.tune, size: 19),
                  ),
                ],
              ),
              if (project.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  project.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: [
                  Text(
                    dtr(
                      '${health.done} / ${health.total} 件完成',
                      '${health.done} / ${health.total} done',
                      '${health.done} / ${health.total} 件完了',
                      '${health.done} / ${health.total}개 완료',
                    ),
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                  if (health.stagesTotal > 0)
                    Text(
                      dtr(
                        '${health.stagesDone}/${health.stagesTotal} 阶段',
                        '${health.stagesDone}/${health.stagesTotal} stages',
                        '${health.stagesDone}/${health.stagesTotal} フェーズ',
                        '${health.stagesDone}/${health.stagesTotal} 단계',
                      ),
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                  if (health.focusMinutes > 0)
                    Text(
                      dtr(
                        '专注 ${health.focusMinutes} 分钟',
                        '${health.focusMinutes}m focused',
                        '集中 ${health.focusMinutes} 分',
                        '집중 ${health.focusMinutes}분',
                      ),
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                  if (health.overdue > 0)
                    Text(
                      dtr(
                        '${health.overdue} 逾期',
                        '${health.overdue} overdue',
                        '期限超過 ${health.overdue}',
                        '${health.overdue}개 지연',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFC06A4B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              JournalProgress(value: health.ratio),
              if (health.nextStepTask != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    children: [
                      Text(
                        dtr('下一步', 'Next', '次の一歩', '다음 단계'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          health.nextStepTask!.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (featuredProjectReward(_controller.state, project.id)
                  case final reward?)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: RewardBannerStrip(
                    reward: reward,
                    progress: rewardProgress(_controller.state, reward),
                    busy: _busy,
                    onRedeem: () => _redeemReward(reward),
                    onEdit: () => _openReward(reward: reward),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScrollableSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool enabled;
  const _ScrollableSheet({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final content = Padding(padding: padding, child: child);
      return enabled && box.maxHeight < 680
          ? SingleChildScrollView(child: SizedBox(height: 680, child: content))
          : content;
    },
  );
}

class _JournalPostmarkPainter extends CustomPainter {
  final Color color;
  const _JournalPostmarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..color = color;
    final stampCenter = Offset(size.width - 22, size.height * .52);
    canvas.drawCircle(stampCenter, 15, p);
    canvas.drawCircle(stampCenter, 11.5, p);
    // Wavy cancellation lines + tiny leaf sprout
    for (var i = 0; i < 3; i++) {
      final y = size.height * .34 + i * 7.0;
      final wave = Path()
        ..moveTo(4, y)
        ..quadraticBezierTo(16, y - 3, 28, y)
        ..quadraticBezierTo(40, y + 3, 50, y);
      canvas.drawPath(wave, p);
    }
    final leaf = Path()
      ..moveTo(stampCenter.dx, stampCenter.dy + 5)
      ..lineTo(stampCenter.dx, stampCenter.dy - 4)
      ..moveTo(stampCenter.dx, stampCenter.dy - 1)
      ..quadraticBezierTo(
        stampCenter.dx - 6,
        stampCenter.dy - 6,
        stampCenter.dx - 2,
        stampCenter.dy - 7,
      )
      ..moveTo(stampCenter.dx, stampCenter.dy - 2)
      ..quadraticBezierTo(
        stampCenter.dx + 6,
        stampCenter.dy - 6,
        stampCenter.dx + 2,
        stampCenter.dy - 7,
      );
    canvas.drawPath(leaf, p);
  }

  @override
  bool shouldRepaint(covariant _JournalPostmarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _TaskRowHoverScope extends StatefulWidget {
  final Widget Function(BuildContext context, bool hovered) builder;
  const _TaskRowHoverScope({super.key, required this.builder});

  @override
  State<_TaskRowHoverScope> createState() => _TaskRowHoverScopeState();
}

class _TaskRowHoverScopeState extends State<_TaskRowHoverScope> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: widget.builder(context, _hovered),
  );
}

class _NewTaskIntent extends Intent {
  const _NewTaskIntent();
}

class _SearchIntent extends Intent {
  const _SearchIntent();
}
