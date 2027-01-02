import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/projects.dart';
import '../domain/workspace_rules.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import 'sketch_art.dart';

String _projectTemplateName(ProjectTemplate tpl) => switch (tpl.id) {
  'blank' => dtr('空白项目', 'Blank Project', '空白のプロジェクト', '빈 프로젝트'),
  'product-launch' => dtr(
    '产品开发上线',
    'Product Launch',
    'プロダクト開発・公開',
    '제품 개발 및 출시',
  ),
  'study-sprint' => dtr(
    '学习备考冲刺',
    'Study & Exam Sprint',
    '学習・試験スプリント',
    '학습 및 시험 스프린트',
  ),
  'trip-event' => dtr(
    '旅行活动筹备',
    'Trip & Event Prep',
    '旅行・イベント準備',
    '여행 및 행사 준비',
  ),
  _ => tpl.name,
};

String _projectTemplateSummary(ProjectTemplate tpl) => switch (tpl.id) {
  'blank' => dtr(
    '轻装出发，自由添加阶段与步骤',
    'Start fresh and add stages freely',
    '自由にフェーズとステップを追加',
    '가볍게 시작해 단계와 할 일을 자유롭게 추가',
  ),
  'product-launch' => dtr(
    '需求、实现、测试与上线回响',
    'Specs, implementation, QA, and launch',
    '要件定義、実装、テスト、リリース',
    '기획, 구현, 테스트 및 출시 회고',
  ),
  'study-sprint' => dtr(
    '夯实基础、专项演练、复盘查漏',
    'Foundations, targeted practice, and review',
    '基礎固め、重点演習、復習',
    '기초 다지기, 집중 연습, 오답 복습',
  ),
  'trip-event' => dtr(
    '路线预算、预订确认、行前准备',
    'Itinerary, bookings, and packing checklist',
    'ルート・予算、予約確認、出発準備',
    '일정·예산, 예약 확인, 출발 전 체크',
  ),
  _ => tpl.summary,
};

String _projectColorLabel(String id, String fallback) => switch (id) {
  'ocean' => dtr('海蓝', 'Ocean', 'オーシャン', '오션 블루'),
  'amber' => dtr('琥珀', 'Amber', 'アンバー', '앰버'),
  'terracotta' => dtr('赤陶', 'Terracotta', 'テラコッタ', '테라코타'),
  'sage' => dtr('青苔', 'Sage', 'セージ', '세이지 그린'),
  'lavender' => dtr('薰衣草', 'Lavender', 'ラベンダー', '라벤더'),
  _ => fallback,
};

class ProjectEditor extends StatefulWidget {
  final WorkspaceController controller;
  final TodoProject? project;
  final void Function(String teamId, String projectId)? onOpenTeamProject;

  const ProjectEditor({
    super.key,
    required this.controller,
    this.project,
    this.onOpenTeamProject,
  });

  @override
  State<ProjectEditor> createState() => _ProjectEditorState();
}

class _ProjectEditorState extends State<ProjectEditor> {
  late final TodoProject _original;
  late final TextEditingController _title, _description, _notes;
  late String _status, _building, _color;
  String? _startOn, _dueOn;
  String _templateId = 'blank';
  String _mode = 'personal'; // 'personal' | 'team'
  String _targetTeamId = '__new__';
  String? _error;
  bool _copied = false;
  bool _confirmingDiscard = false;
  bool _lastHasChanges = false;
  ({String teamId, String projectId, String inviteCode, String teamName})?
  _teamResult;

  bool get _hasChanges =>
      _teamResult == null &&
      (_title.text != _original.title ||
          _description.text != _original.description ||
          _notes.text != _original.notes ||
          _status != _original.status ||
          _building != _original.building ||
          _color != _original.color ||
          _startOn != _original.startOn ||
          _dueOn != _original.dueOn);

  void _syncTextDirty() {
    final dirty = _hasChanges;
    if (dirty != _lastHasChanges && mounted) {
      setState(() => _lastHasChanges = dirty);
    }
  }

  Future<void> _handleDismissAttempt(bool busy) async {
    if (busy || _confirmingDiscard) return;
    _confirmingDiscard = true;
    try {
      final discard = await confirmDiscardChanges(context);
      if (discard && mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      _confirmingDiscard = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _original = widget.project ?? TodoProject(id: newId(), title: '');
    _title = TextEditingController(text: _original.title)
      ..addListener(_syncTextDirty);
    _description = TextEditingController(text: _original.description)
      ..addListener(_syncTextDirty);
    _notes = TextEditingController(text: _original.notes)
      ..addListener(_syncTextDirty);
    _status = _original.status;
    _building = _original.building;
    _color = _original.color;
    _startOn = _original.startOn;
    _dueOn = _original.dueOn;
    if (widget.project == null &&
        widget.controller.isLoggedIn &&
        widget.controller.teams.teams.isEmpty) {
      Future.microtask(
        () => widget.controller.teams.refreshAll(localDay(DateTime.now())),
      );
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final current = isStart ? _startOn : _dueOn;
    final initial = current != null
        ? (DateTime.tryParse(current) ?? DateTime.now())
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startOn = localDay(picked);
      } else {
        _dueOn = localDay(picked);
      }
    });
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (widget.project == null && _mode == 'team') {
      if (!widget.controller.isLoggedIn) {
        setState(
          () => _error = dtr(
            '创建多人协作项目需要先登录云端账号',
            'Please sign in to your cloud account to create a collaborative project',
            '共同プロジェクトの作成にはクラウドアカウントへのログインが必要です',
            '협업 프로젝트를 만들려면 먼저 클라우드 계정에 로그인해 주세요',
          ),
        );
        return;
      }
      if (_title.text.trim().isEmpty) {
        setState(
          () => _error = dtr(
            '请填写项目名称',
            'Please enter a project name',
            'プロジェクト名を入力してください',
            '프로젝트 이름을 입력해 주세요',
          ),
        );
        return;
      }
      final created = await widget.controller.teams.launchCollaborativeProject(
        existingTeamId: _targetTeamId == '__new__' ? null : _targetTeamId,
        newTeamName: _title.text,
        title: _title.text,
        description: _description.text,
        color: _color,
        startOn: _startOn,
        dueOn: _dueOn,
        notes: _notes.text,
        initialTasks: templateInitialTeamTasks(_templateId),
        day: localDay(DateTime.now()),
      );
      if (!mounted) return;
      if (created != null) {
        setState(() => _teamResult = created);
      } else {
        setState(
          () => _error =
              widget.controller.teams.error ??
              dtr(
                '创建协作项目失败',
                'Failed to create collaborative project',
                '共同プロジェクトの作成に失敗しました',
                '협업 프로젝트 생성에 실패했습니다',
              ),
        );
      }
      return;
    }

    final draft = _original.copyWith(
      title: _title.text,
      description: _description.text,
      status: _status,
      building: _building,
      color: _color,
      startOn: _startOn,
      dueOn: _dueOn,
      notes: _notes.text,
    );
    final saved = await widget.controller.mutate((state) {
      var next = WorkspaceRules.upsertProject(state, draft);
      if (widget.project == null && _templateId != 'blank') {
        final now = DateTime.now();
        final starter = instantiateProjectTemplate(draft.id, _templateId);
        for (final t in starter) {
          next = WorkspaceRules.upsertTask(next, t, now);
        }
      }
      return next;
    });
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(draft.id);
    } else {
      setState(() => _error = widget.controller.error);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.controller,
      widget.controller.teams,
      appLangNotifier,
    ]),
    builder: (context, _) {
      final busy =
          widget.controller.saving ||
          widget.controller.closing ||
          widget.controller.teams.busy;
      final colors = context.palette;

      if (_teamResult != null) {
        final res = _teamResult!;
        return AlertDialog(
          title: Text(
            dtr(
              '✨ 多人协作项目已创建',
              '✨ Collaborative Project Created',
              '✨ 共同プロジェクトを作成しました',
              '✨ 협업 프로젝트가 생성되었습니다',
            ),
            style: Journal.heading(22),
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dtr(
                    '已在协作组「${res.teamName}」中创建项目。把下方 6 位邀请码发给朋友，他们在「小队 → 输入邀请码加入」即可一起认领任务与推进看板！',
                    'Created in squad “${res.teamName}”. Share the 6-digit invite code below so friends can join via “Squads → Join with Invite Code” and collaborate on the board!',
                    '小隊「${res.teamName}」にプロジェクトを作成しました。下の6桁の招待コードを共有すると、「小隊チーム → 招待コードで参加」から一緒にタスクを進められます！',
                    '소대 「${res.teamName}」에 프로젝트를 만들었습니다. 아래 6자리 초대 코드를 친구에게 보내면 「소대(팀) → 초대 코드로 참여」에서 함께 칸반을 진행할 수 있어요!',
                  ),
                  style: TextStyle(fontSize: 13.5, color: context.muted),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.primary),
                  ),
                  child: Column(
                    children: [
                      Text(
                        dtr(
                          '6 位协作邀请码',
                          '6-Digit Invite Code',
                          '6桁の招待コード',
                          '6자리 협업 초대 코드',
                        ),
                        style: TextStyle(fontSize: 12, color: context.muted),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        res.inviteCode,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 6,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: res.inviteCode),
                          );
                          if (!mounted) return;
                          setState(() => _copied = true);
                        },
                        icon: Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _copied
                              ? dtr('已复制 ✓', 'Copied ✓', 'コピー済み ✓', '복사됨 ✓')
                              : dtr(
                                  '复制邀请码',
                                  'Copy Code',
                                  '招待コードをコピー',
                                  '초대 코드 복사',
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(dtr('完成', 'Done', '完了', '완료')),
            ),
            if (widget.onOpenTeamProject != null)
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenTeamProject!(res.teamId, res.projectId);
                },
                child: Text(
                  dtr(
                    '进入协作看板 →',
                    'Open Squad Board →',
                    '共同ボードを開く →',
                    '협업 보드로 이동 →',
                  ),
                ),
              ),
          ],
        );
      }

      final teamOptions = <JournalOption<String>>[
        JournalOption(
          '__new__',
          dtr(
            '＋ 自动新建同名协作组并生成邀请码（推荐）',
            '＋ Auto-create a matching squad & invite code (Recommended)',
            '＋ 同名の小隊を自動作成して招待コードを発行（推奨）',
            '＋ 같은 이름의 소대를 자동 생성하고 초대 코드 발급 (추천)',
          ),
        ),
        for (final t in widget.controller.teams.teams)
          JournalOption(
            t.id,
            dtr(
              '放入已有小队：${t.name}（${t.memberCount}人）',
              'Add to existing squad: ${t.name} (${t.memberCount} members)',
              '既存の小隊に追加：${t.name}（${t.memberCount}人）',
              '기존 소대에 추가: ${t.name} (${t.memberCount}명)',
            ),
          ),
      ];

      final hasChanges = _hasChanges;
      _lastHasChanges = hasChanges;
      return PopScope(
        canPop: !busy && !hasChanges,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !busy && hasChanges) {
            _handleDismissAttempt(busy);
          }
        },
        child: AlertDialog(
          title: Row(
            children: [
              const SketchArt(kind: 'sprout', width: 50),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dtr('项目便签', 'Project Note', 'プロジェクトメモ', '프로젝트 메모'),
                      style: TextStyle(fontSize: 10, color: context.muted),
                    ),
                    Text(
                      widget.project == null
                          ? dtr('新建项目', 'New Project', '新規プロジェクト', '새 프로젝트')
                          : dtr(
                              '项目设置',
                              'Project Settings',
                              'プロジェクト設定',
                              '프로젝트 설정',
                            ),
                      style: Journal.heading(27),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.project == null) ...[
                    Text(
                      dtr(
                        '协作方式',
                        'Collaboration Mode',
                        'コラボレーション方式',
                        '협업 방식',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          selected: _mode == 'personal',
                          label: Text(
                            dtr(
                              '个人项目',
                              'Personal Project',
                              '個人プロジェクト',
                              '개인 프로젝트',
                            ),
                          ),
                          onSelected: busy
                              ? null
                              : (_) => setState(() => _mode = 'personal'),
                        ),
                        ChoiceChip(
                          selected: _mode == 'team',
                          label: Text(
                            dtr(
                              '👥 多人协作（可拉别人加入）',
                              '👥 Squad Project (Invite others)',
                              '👥 共同プロジェクト（メンバー招待可）',
                              '👥 다인 협업 (멤버 초대 가능)',
                            ),
                          ),
                          onSelected: busy
                              ? null
                              : (_) => setState(() => _mode = 'team'),
                        ),
                      ],
                    ),
                    JournalCollapsible(
                      expanded: _mode == 'team',
                      reduceMotion:
                          widget.controller.state.settings.reduceMotion,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: !widget.controller.isLoggedIn
                            ? Text(
                                dtr(
                                  '创建多人协作项目需要先登录云端账号（左下角账号入口）。',
                                  'Sign in to your cloud account (bottom-left) to create a collaborative project.',
                                  '共同プロジェクトを作成するにはクラウドアカウント（左下）にログインしてください。',
                                  '협업 프로젝트를 만들려면 클라우드 계정(왼쪽 하단)에 로그인해 주세요.',
                                ),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: colors.error,
                                ),
                              )
                            : JournalSelect<String>(
                                label: dtr(
                                  '协作组归属',
                                  'Target Squad',
                                  '所属する小隊',
                                  '소속 소대',
                                ),
                                value: teamOptions.any(
                                      (o) => o.value == _targetTeamId,
                                    )
                                    ? _targetTeamId
                                    : '__new__',
                                options: teamOptions,
                                onChanged: busy
                                    ? null
                                    : (v) => setState(() => _targetTeamId = v),
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      dtr('手帐模板', 'Starter Template', 'テンプレート', '템플릿'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tpl in projectTemplates)
                          ChoiceChip(
                            selected: _templateId == tpl.id,
                            label: Text(_projectTemplateName(tpl)),
                            tooltip: _projectTemplateSummary(tpl),
                            onSelected: busy
                                ? null
                                : (_) => setState(() {
                                    _templateId = tpl.id;
                                    _color = tpl.defaultColor;
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: _title,
                    autofocus: true,
                    enabled: !busy,
                    maxLength: 100,
                    decoration: InputDecoration(
                      labelText: dtr(
                        '项目名称',
                        'Project Name',
                        'プロジェクト名',
                        '프로젝트 이름',
                      ),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _description,
                    enabled: !busy,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: dtr('说明', 'Description', '説明', '설명'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    dtr('主题色标', 'Theme Color', 'テーマカラー', '테마 색상'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final opt in projectColorOptions)
                        ChoiceChip(
                          selected: _color == opt.id,
                          avatar: CircleAvatar(
                            radius: 6,
                            backgroundColor: Color(opt.hex),
                          ),
                          label: Text(_projectColorLabel(opt.id, opt.label)),
                          onSelected: busy
                              ? null
                              : (_) => setState(() => _color = opt.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => _pickDate(true),
                          icon: const Icon(Icons.event_outlined, size: 16),
                          label: Text(
                            _startOn == null
                                ? dtr('开始日期', 'Start Date', '開始日', '시작일')
                                : dtr(
                                    '开始 $_startOn',
                                    'Start $_startOn',
                                    '開始 $_startOn',
                                    '시작 $_startOn',
                                  ),
                          ),
                        ),
                      ),
                      if (_startOn != null)
                        IconButton(
                          tooltip: dtr(
                            '清空开始日期',
                            'Clear start date',
                            '開始日をクリア',
                            '시작일 지우기',
                          ),
                          onPressed: busy
                              ? null
                              : () => setState(() => _startOn = null),
                          icon: const Icon(Icons.clear, size: 16),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => _pickDate(false),
                          icon: const Icon(Icons.flag_outlined, size: 16),
                          label: Text(
                            _dueOn == null
                                ? dtr('目标截止', 'Target Due', '目標期限', '목표 마감일')
                                : dtr(
                                    '截止 $_dueOn',
                                    'Due $_dueOn',
                                    '期限 $_dueOn',
                                    '마감 $_dueOn',
                                  ),
                          ),
                        ),
                      ),
                      if (_dueOn != null)
                        IconButton(
                          tooltip: dtr(
                            '清空截止日期',
                            'Clear due date',
                            '期限日をクリア',
                            '마감일 지우기',
                          ),
                          onPressed: busy
                              ? null
                              : () => setState(() => _dueOn = null),
                          icon: const Icon(Icons.clear, size: 16),
                        ),
                    ],
                  ),
                  if (widget.project != null || _mode == 'personal') ...[
                    const SizedBox(height: 16),
                    JournalSelect<String>(
                      label: dtr('项目状态', 'Project Status', 'ステータス', '프로젝트 상태'),
                      value: _status,
                      options: [
                        JournalOption(
                          'active',
                          dtr('进行中', 'Active', '進行中', '진행 중'),
                        ),
                        JournalOption(
                          'paused',
                          dtr('暂歇', 'Paused', '一時休止', '일시중지'),
                        ),
                        JournalOption(
                          'completed',
                          dtr('已完成', 'Completed', '完了', '완료'),
                        ),
                        JournalOption(
                          'archived',
                          dtr('已归档', 'Archived', 'アーカイブ', '보관됨'),
                        ),
                      ],
                      onChanged: busy ? null : (v) => setState(() => _status = v),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: _notes,
                    enabled: !busy,
                    minLines: 2,
                    maxLines: 5,
                    decoration: InputDecoration(
                      labelText: dtr(
                        '项目备忘 / 结项复盘（可选）',
                        'Project Notes / Retrospective (Optional)',
                        'プロジェクトメモ・振り返り（任意）',
                        '프로젝트 메모 / 회고 (선택)',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.project == null && _mode == 'team'
                        ? dtr(
                            '创建后会生成 6 位邀请码，朋友加入即可共同认领任务与看板协作。',
                            'Generates a 6-digit invite code after creation so friends can claim tasks and collaborate.',
                            '作成後に6桁の招待コードが発行され、メンバーと一緒にタスクやカンバンを進められます。',
                            '생성 후 6자리 초대 코드가 발급되며, 친구가 참여해 함께 할 일과 칸반을 진행할 수 있습니다.',
                          )
                        : dtr(
                            '归档会保留任务，可在项目管理中恢复。结束前请先处理未完成事项。',
                            'Archiving keeps all tasks and can be restored anytime from Projects. Please handle open tasks first.',
                            'アーカイブしてもタスクは保持され、プロジェクト管理から復元できます。完了前に未完了タスクをご確認ください。',
                            '보관해도 할 일은 유지되며 프로젝트 관리에서 복원할 수 있습니다. 종료 전 미완료 항목을 먼저 정리해 주세요.',
                          ),
                    style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
            ),
            FilledButton(
              onPressed: busy ||
                      (widget.project == null &&
                          _mode == 'team' &&
                          !widget.controller.isLoggedIn)
                  ? null
                  : _save,
              child: Text(
                busy
                    ? dtr('正在保存…', 'Saving…', '保存中…', '저장 중…')
                    : (widget.project == null && _mode == 'team'
                          ? dtr(
                              '创建并生成邀请码',
                              'Create & Generate Code',
                              '作成して招待コードを発行',
                              '생성 및 초대 코드 발급',
                            )
                          : dtr('保存', 'Save', '保存', '저장')),
              ),
            ),
          ],
        ),
      );
    },
  );
}
