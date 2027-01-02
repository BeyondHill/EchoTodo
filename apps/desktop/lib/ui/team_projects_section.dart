import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/projects.dart';
import '../domain/teams.dart';
import '../i18n/app_locale.dart';
import '../state/team_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import 'project_views.dart';

String _teamProjectStatusLabel(String status) => switch (status) {
  'active' => dtr('进行中', 'Active', '進行中', '진행 중'),
  'paused' => dtr('暂歇', 'Paused', '休止中', '일시 중지'),
  'completed' => dtr('已完成', 'Completed', '完了', '완료'),
  'archived' => dtr('已归档', 'Archived', 'アーカイブ', '보관됨'),
  _ => dtr('进行中', 'Active', '進行中', '진행 중'),
};

String _teamTemplateName(ProjectTemplate tpl) => switch (tpl.id) {
  'blank' => dtr('空白项目', 'Blank Project', '空白プロジェクト', '빈 프로젝트'),
  'product-launch' => dtr(
    '产品开发上线',
    'Product Launch',
    'プロダクト開発・リリース',
    '제품 개발 출시',
  ),
  'study-sprint' => dtr(
    '学习备考冲刺',
    'Study Sprint',
    '学習・試験スプリント',
    '학습 시험 스퍼트',
  ),
  'trip-event' => dtr(
    '旅行活动筹备',
    'Trip & Event Prep',
    '旅行・イベント準備',
    '여행 및 행사 준비',
  ),
  _ => tpl.name,
};

String _teamColorLabel(String id, String fallback) => switch (id) {
  'ocean' => dtr('海蓝', 'Ocean', 'オーシャン', '오션'),
  'amber' => dtr('琥珀', 'Amber', 'アンバー', '앰버'),
  'terracotta' => dtr('赤陶', 'Terracotta', 'テラコッタ', '테라코타'),
  'sage' => dtr('青苔', 'Sage', 'セージ', '세이지'),
  'lavender' => dtr('薰衣草', 'Lavender', 'ラベンダー', '라벤더'),
  _ => fallback,
};

class TeamProjectsSection extends StatefulWidget {
  final TeamController teams;
  final TeamDetail detail;
  final String today;
  final String myUserId;
  final bool reduceMotion;
  final String? initialProjectId;

  const TeamProjectsSection({
    super.key,
    required this.teams,
    required this.detail,
    required this.today,
    required this.myUserId,
    required this.reduceMotion,
    this.initialProjectId,
  });

  @override
  State<TeamProjectsSection> createState() => _TeamProjectsSectionState();
}

class _TeamProjectsSectionState extends State<TeamProjectsSection> {
  String? _selectedProjectId;
  String _stageFilter = 'all';
  final _taskTitleCtrl = TextEditingController();
  final _taskStageCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _assignToMe = false;
  bool _notesDirty = false;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _syncInitial();
  }

  @override
  void didUpdateWidget(covariant TeamProjectsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail.team.id != widget.detail.team.id ||
        oldWidget.initialProjectId != widget.initialProjectId) {
      _syncInitial();
    } else if (_selectedProjectId != null &&
        !widget.detail.projects.any((p) => p.id == _selectedProjectId)) {
      _selectedProjectId = null;
    } else {
      final active = _activeProject;
      if (active != null && !_notesDirty && _notesCtrl.text != active.notes) {
        _notesCtrl.text = active.notes;
      }
    }
  }

  void _syncInitial() {
    if (widget.initialProjectId != null &&
        widget.detail.projects.any((p) => p.id == widget.initialProjectId)) {
      _selectedProjectId = widget.initialProjectId;
      _stageFilter = 'all';
      _notesCtrl.text = _activeProject?.notes ?? '';
      _notesDirty = false;
    } else if (_selectedProjectId != null &&
        !widget.detail.projects.any((p) => p.id == _selectedProjectId)) {
      _selectedProjectId = null;
    }
  }

  TeamProject? get _activeProject {
    if (_selectedProjectId == null) return null;
    for (final p in widget.detail.projects) {
      if (p.id == _selectedProjectId) return p;
    }
    return null;
  }

  @override
  void dispose() {
    _taskTitleCtrl.dispose();
    _taskStageCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _openProjectDialog([TeamProject? editing]) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      final createdId = await showJournalDialog<String>(
        context: context,
        reduceMotion: widget.reduceMotion,
        builder: (_) => _TeamProjectFormDialog(
          teams: widget.teams,
          teamId: widget.detail.team.id,
          today: widget.today,
          editing: editing,
        ),
      );
      if (createdId != null && mounted) {
        setState(() {
          _selectedProjectId = createdId;
          _stageFilter = 'all';
          _notesCtrl.text = _activeProject?.notes ?? '';
          _notesDirty = false;
        });
      }
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _addTask(TeamProject project) async {
    final title = _taskTitleCtrl.text.trim();
    if (title.isEmpty || widget.teams.busy) return;
    final ok = await widget.teams.createTask(
      widget.detail.team.id,
      projectId: project.id,
      title: title,
      stageTitle: _taskStageCtrl.text.trim(),
      assignToMe: _assignToMe,
      day: widget.today,
    );
    if (ok && mounted) _taskTitleCtrl.clear();
  }

  Future<void> _saveNotes(TeamProject project) async {
    final ok = await widget.teams.updateProject(
      widget.detail.team.id,
      project.id,
      notes: _notesCtrl.text,
      day: widget.today,
    );
    if (ok && mounted) setState(() => _notesDirty = false);
  }

  @override
  Widget build(BuildContext context) {
    final project = _activeProject;
    if (project == null) {
      return _projectListView(context);
    }
    return _projectBoardView(context, project);
  }

  Widget _projectListView(BuildContext context) {
    final colors = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                dtr(
                  '和小队成员一起推进长期项目，用 3 列看板协作分工',
                  'Advance long-term projects together with a 3-column collaborative board',
                  '3列カンバンで小隊メンバーと長期プロジェクトを協力して進めます',
                  '3열 칸반 보드로 소대원과 함께 장기 프로젝트를 분담해 추진하세요',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            OutlinedButton.icon(
              key: const Key('team-create-project-btn'),
              onPressed: widget.teams.busy ? null : () => _openProjectDialog(),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(
                dtr('新建协作项目', 'New Team Project', '協力プロジェクトを作成', '새 협업 프로젝트'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (widget.detail.projects.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              dtr(
                '小队还没有协作项目。新建一个项目（支持套用模板），把目标拆成大家可认领的任务吧。',
                'No team projects yet. Create one (templates supported) and break goals into tasks anyone can claim.',
                '協力プロジェクトはまだありません。プロジェクト（テンプレート対応）を作成し、メンバーが担当できるタスクに分けましょう。',
                '아직 협업 프로젝트가 없습니다. 프로젝트(템플릿 지원)를 만들고 목표를 함께 맡을 수 있는 할 일로 나누어 보세요.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          for (final proj in widget.detail.projects) ...[
            _projectCard(context, proj),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _projectCard(BuildContext context, TeamProject proj) {
    final colors = context.palette;
    final accent = Color(projectColorHex(proj.color));
    final canDelete =
        widget.detail.team.isOwner || proj.createdBy == widget.myUserId;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() {
        _selectedProjectId = proj.id;
        _stageFilter = 'all';
        _notesCtrl.text = proj.notes;
        _notesDirty = false;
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _teamProjectStatusLabel(proj.status),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    proj.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (proj.dueOn != null)
                  Text(
                    dtr(
                      '截止 ${proj.dueOn!.substring(5)}',
                      'Due ${proj.dueOn!.substring(5)}',
                      '期限 ${proj.dueOn!.substring(5)}',
                      '마감 ${proj.dueOn!.substring(5)}',
                    ),
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                IconButton(
                  tooltip: dtr(
                    '编辑项目',
                    'Edit project',
                    'プロジェクトを編集',
                    '프로젝트 편집',
                  ),
                  onPressed: widget.teams.busy
                      ? null
                      : () => _openProjectDialog(proj),
                  icon: const Icon(Icons.tune, size: 18),
                ),
                if (canDelete)
                  IconButton(
                    tooltip: dtr(
                      '删除项目',
                      'Delete project',
                      'プロジェクトを削除',
                      '프로젝트 삭제',
                    ),
                    onPressed: widget.teams.busy
                        ? null
                        : () => widget.teams.deleteProject(
                            widget.detail.team.id,
                            proj.id,
                            widget.today,
                          ),
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: colors.error,
                    ),
                  ),
              ],
            ),
            if (proj.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                proj.description,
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
                    '${proj.doneTasks} / ${proj.totalTasks} 完成',
                    '${proj.doneTasks} / ${proj.totalTasks} done',
                    '${proj.doneTasks} / ${proj.totalTasks} 完了',
                    '${proj.doneTasks} / ${proj.totalTasks} 완료',
                  ),
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
                if (proj.doingTasks > 0)
                  Text(
                    dtr(
                      '${proj.doingTasks} 进行中',
                      '${proj.doingTasks} doing',
                      '${proj.doingTasks} 進行中',
                      '${proj.doingTasks} 진행 중',
                    ),
                    style: TextStyle(fontSize: 12, color: colors.primary),
                  ),
                if (proj.overdueTasks > 0)
                  Text(
                    dtr(
                      '${proj.overdueTasks} 逾期',
                      '${proj.overdueTasks} overdue',
                      '${proj.overdueTasks} 期限超過',
                      '${proj.overdueTasks} 지연',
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
            JournalProgress(value: proj.ratio),
          ],
        ),
      ),
    );
  }

  Widget _projectBoardView(BuildContext context, TeamProject project) {
    final colors = context.palette;
    final accent = Color(projectColorHex(project.color));
    final allTasks = widget.detail.tasks
        .where((t) => t.projectId == project.id)
        .toList();
    final stages = {
      for (final t in allTasks)
        if (t.stageTitle.trim().isNotEmpty) t.stageTitle.trim(),
    }.toList();
    final filtered = _stageFilter == 'all'
        ? allTasks
        : allTasks.where((t) => t.stageTitle.trim() == _stageFilter).toList();
    final todo = filtered.where((t) => t.status == 'todo').toList();
    final doing = filtered.where((t) => t.status == 'doing').toList();
    final done = filtered.where((t) => t.status == 'done').toList();

    final workload = <String, ({String name, int active, int done})>{};
    for (final t in allTasks) {
      final key = t.assigneeUserId ?? 'unassigned';
      final name =
          t.assigneeName ?? dtr('待认领', 'Unclaimed', '未担当', '미지정');
      final cur = workload[key] ?? (name: name, active: 0, done: 0);
      workload[key] = (
        name: name,
        active: cur.active + (t.isDone ? 0 : 1),
        done: cur.done + (t.isDone ? 1 : 0),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AccentStripCard(
          accent: accent,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _selectedProjectId = null),
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: Text(
                      dtr(
                        '返回项目列表',
                        'Back to Projects',
                        'プロジェクト一覧へ',
                        '프로젝트 목록으로',
                      ),
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final code = widget.detail.team.inviteCode;
                      await Clipboard.setData(ClipboardData(text: code));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            dtr(
                              '已复制协作邀请码：$code（发给朋友在「小队」输入即可加入）',
                              'Copied invite code: $code (share with friends to join in Squads)',
                              '招待コードをコピーしました：$code（「小隊」で入力すると参加できます）',
                              '초대 코드를 복사했습니다: $code (친구에게 보내 「소대」에서 입력하면 참여 가능)',
                            ),
                          ),
                          duration: const Duration(seconds: 3),
                        ),
                      );
                    },
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                    label: Text(
                      dtr(
                        '邀请成员 · ${widget.detail.team.inviteCode}',
                        'Invite · ${widget.detail.team.inviteCode}',
                        'メンバー招待 · ${widget.detail.team.inviteCode}',
                        '멤버 초대 · ${widget.detail.team.inviteCode}',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: widget.teams.busy
                        ? null
                        : () => _openProjectDialog(project),
                    child: Text(
                      dtr(
                        '项目设置',
                        'Project Settings',
                        'プロジェクト設定',
                        '프로젝트 설정',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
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
                      _teamProjectStatusLabel(project.status),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(project.title, style: Journal.heading(20)),
                  ),
                ],
              ),
              if (project.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  project.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (workload.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final w in workload.values)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Text(
                          dtr(
                            '${w.name}：${w.active} 待办 · ${w.done} 已完',
                            '${w.name}: ${w.active} open · ${w.done} done',
                            '${w.name}：${w.active} 未完了 · ${w.done} 完了',
                            '${w.name}: ${w.active} 대기 · ${w.done} 완료',
                          ),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _taskTitleCtrl,
                  enabled: !widget.teams.busy,
                  decoration: InputDecoration(
                    hintText: dtr(
                      '给这个协作项目添加任务…',
                      'Add a task to this team project…',
                      'このプロジェクトにタスクを追加…',
                      '이 협업 프로젝트에 할 일 추가…',
                    ),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                  onSubmitted: (_) => _addTask(project),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _taskStageCtrl,
                  enabled: !widget.teams.busy,
                  decoration: InputDecoration(
                    hintText: dtr(
                      '阶段标签（可选）',
                      'Stage tag (optional)',
                      'フェーズ名（任意）',
                      '단계 태그 (선택)',
                    ),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              FilterChip(
                label: Text(
                  dtr('认领', 'Claim', '担当', '맡기'),
                  style: const TextStyle(fontSize: 12),
                ),
                selected: _assignToMe,
                onSelected: (v) => setState(() => _assignToMe = v),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: widget.teams.busy ? null : () => _addTask(project),
                child: Text(dtr('添加', 'Add', '追加', '추가')),
              ),
            ],
          ),
        ),
        if (stages.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: Text(
                  dtr('全部阶段', 'All Stages', '全フェーズ', '전체 단계'),
                ),
                selected: _stageFilter == 'all',
                onSelected: (_) => setState(() => _stageFilter = 'all'),
              ),
              for (final st in stages)
                ChoiceChip(
                  label: Text(st),
                  selected: _stageFilter == st,
                  onSelected: (_) => setState(() => _stageFilter = st),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final cols = [
              _teamCol(context, 'todo', dtr('待办', 'To Do', '未着手', '할 일'), todo),
              _teamCol(
                context,
                'doing',
                dtr('进行中', 'Doing', '進行中', '진행 중'),
                doing,
              ),
              _teamCol(
                context,
                'done',
                dtr('已完成', 'Done', '完了', '완료'),
                done,
              ),
            ];
            if (box.maxWidth < 720) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final c in cols) ...[c, const SizedBox(height: 10)],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cols[0]),
                const SizedBox(width: 10),
                Expanded(child: cols[1]),
                const SizedBox(width: 10),
                Expanded(child: cols[2]),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      dtr(
                        '项目备忘 & 协作复盘',
                        'Project Notes & Retro',
                        'プロジェクトメモ & 振り返り',
                        '프로젝트 메모 및 회고',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: widget.teams.busy || !_notesDirty
                        ? null
                        : () => _saveNotes(project),
                    child: Text(
                      dtr('保存备忘', 'Save Notes', 'メモを保存', '메모 저장'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                enabled: !widget.teams.busy,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: dtr(
                    '记录共同约定、会议纪要或结项复盘…',
                    'Record shared agreements, meeting notes, or retrospectives…',
                    '共通の約束、議事メモ、振り返りなどを記録…',
                    '공동 약속, 회의록 또는 마무리 회고를 기록하세요…',
                  ),
                ),
                onChanged: (v) {
                  final dirty = v != project.notes;
                  if (dirty != _notesDirty) setState(() => _notesDirty = dirty);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _teamCol(
    BuildContext context,
    String status,
    String label,
    List<TeamTask> items,
  ) {
    final colors = context.palette;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Text(
                '${items.length}',
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                dtr('暂无任务', 'No tasks', 'タスクなし', '할 일 없음'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            )
          else
            for (final task in items) ...[
              _teamTaskCard(context, status, task),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _teamTaskCard(BuildContext context, String status, TeamTask task) {
    final colors = context.palette;
    final isMine = task.assigneeUserId == widget.myUserId;
    final canDelete =
        widget.detail.team.isOwner || task.createdBy == widget.myUserId;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            task.title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              decoration: task.isDone ? TextDecoration.lineThrough : null,
              color: task.isDone ? context.muted : colors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (task.stageTitle.isNotEmpty)
                Text(
                  task.stageTitle,
                  style: TextStyle(fontSize: 11, color: context.muted),
                ),
              Text(
                task.assigneeName != null
                    ? dtr(
                        '认领：${task.assigneeName}',
                        'Claimed: ${task.assigneeName}',
                        '担当：${task.assigneeName}',
                        '담당: ${task.assigneeName}',
                      )
                    : dtr('未认领', 'Unclaimed', '未担当', '미지정'),
                style: TextStyle(
                  fontSize: 11,
                  color: task.assigneeName != null
                      ? colors.primary
                      : context.muted,
                ),
              ),
              if (task.dueOn != null)
                Text(
                  dtr(
                    '截止 ${task.dueOn!.substring(5)}',
                    'Due ${task.dueOn!.substring(5)}',
                    '期限 ${task.dueOn!.substring(5)}',
                    '마감 ${task.dueOn!.substring(5)}',
                  ),
                  style: TextStyle(fontSize: 11, color: context.muted),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              if (!task.isDone)
                _miniBtn(
                  isMine
                      ? dtr('取消认领', 'Unclaim', '担当を外す', '맡기 취소')
                      : dtr('我来认领', 'Claim', '自分が担当', '내가 맡기'),
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    claim: !isMine,
                    unclaim: isMine,
                    day: widget.today,
                  ),
                  colors,
                ),
              if (status != 'todo')
                _miniBtn(
                  dtr('待办', 'To Do', '未着手', '할 일'),
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    status: 'todo',
                    day: widget.today,
                  ),
                  colors,
                ),
              if (status != 'doing')
                _miniBtn(
                  dtr('进行中', 'Doing', '進行中', '진행 중'),
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    status: 'doing',
                    day: widget.today,
                  ),
                  colors,
                ),
              if (status != 'done')
                _miniBtn(
                  dtr('完成 ✓', 'Done ✓', '完了 ✓', '완료 ✓'),
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    status: 'done',
                    day: widget.today,
                  ),
                  colors,
                  primary: true,
                ),
              if (canDelete)
                _miniBtn(
                  dtr('删', 'Del', '削除', '삭제'),
                  () => widget.teams.deleteTask(
                    widget.detail.team.id,
                    task.id,
                    widget.today,
                  ),
                  colors,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniBtn(
    String label,
    VoidCallback onTap,
    ColorScheme colors, {
    bool primary = false,
  }) => InkWell(
    borderRadius: BorderRadius.circular(7),
    onTap: widget.teams.busy ? null : onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: primary ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: primary
              ? colors.primary.withValues(alpha: 0.4)
              : colors.outlineVariant,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: primary ? FontWeight.w600 : FontWeight.normal,
          color: primary ? colors.onPrimaryContainer : colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

class _TeamProjectFormDialog extends StatefulWidget {
  final TeamController teams;
  final String teamId;
  final String today;
  final TeamProject? editing;

  const _TeamProjectFormDialog({
    required this.teams,
    required this.teamId,
    required this.today,
    this.editing,
  });

  @override
  State<_TeamProjectFormDialog> createState() => _TeamProjectFormDialogState();
}

class _TeamProjectFormDialogState extends State<_TeamProjectFormDialog> {
  late final TextEditingController _title, _desc, _notes;
  late String _color, _status;
  String? _startOn, _dueOn;
  String _templateId = 'blank';

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _title = TextEditingController(text: e?.title ?? '');
    _desc = TextEditingController(text: e?.description ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _color = e?.color ?? 'ocean';
    _status = e?.status ?? 'active';
    _startOn = e?.startOn;
    _dueOn = e?.dueOn;
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty) return;
    if (widget.editing != null) {
      final ok = await widget.teams.updateProject(
        widget.teamId,
        widget.editing!.id,
        title: _title.text,
        description: _desc.text,
        color: _color,
        status: _status,
        startOn: _startOn,
        clearStartOn: _startOn == null,
        dueOn: _dueOn,
        clearDueOn: _dueOn == null,
        notes: _notes.text,
        day: widget.today,
      );
      if (ok && mounted) Navigator.of(context).pop(widget.editing!.id);
    } else {
      final ok = await widget.teams.createProject(
        widget.teamId,
        title: _title.text,
        description: _desc.text,
        color: _color,
        startOn: _startOn,
        dueOn: _dueOn,
        notes: _notes.text,
        initialTasks: templateInitialTeamTasks(_templateId),
        day: widget.today,
      );
      if (ok && mounted) {
        final createdId = widget.teams.activeTeam?.projects.firstOrNull?.id;
        Navigator.of(context).pop(createdId);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.editing == null
                    ? dtr(
                        '新建小队协作项目',
                        'New Team Project',
                        '小隊プロジェクトを作成',
                        '새 소대 협업 프로젝트',
                      )
                    : dtr(
                        '编辑协作项目',
                        'Edit Team Project',
                        '協力プロジェクトを編集',
                        '협업 프로젝트 편집',
                      ),
                style: Journal.heading(20),
              ),
              const SizedBox(height: 12),
              if (widget.editing == null) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tpl in projectTemplates)
                      ChoiceChip(
                        label: Text(_teamTemplateName(tpl)),
                        selected: _templateId == tpl.id,
                        onSelected: (_) => setState(() {
                          _templateId = tpl.id;
                          _color = tpl.defaultColor;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _title,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: dtr(
                    '项目名称',
                    'Project name',
                    'プロジェクト名',
                    '프로젝트 이름',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _desc,
                minLines: 2,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: dtr(
                    '项目说明（可选）',
                    'Description (optional)',
                    '説明（任意）',
                    '프로젝트 설명 (선택)',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in projectColorOptions)
                    ChoiceChip(
                      selected: _color == opt.id,
                      avatar: CircleAvatar(
                        radius: 6,
                        backgroundColor: Color(opt.hex),
                      ),
                      label: Text(_teamColorLabel(opt.id, opt.label)),
                      onSelected: (_) => setState(() => _color = opt.id),
                    ),
                ],
              ),
              if (widget.editing != null) ...[
                const SizedBox(height: 10),
                JournalSelect<String>(
                  label: dtr(
                    '项目状态',
                    'Project status',
                    'ステータス',
                    '프로젝트 상태',
                  ),
                  value: _status,
                  options: [
                    JournalOption(
                      'active',
                      dtr('进行中', 'Active', '進行中', '진행 중'),
                    ),
                    JournalOption(
                      'paused',
                      dtr('暂歇', 'Paused', '休止中', '일시 중지'),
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
                  onChanged: (v) => setState(() => _status = v),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: dtr(
                    '项目备忘（可选）',
                    'Project notes (optional)',
                    'プロジェクトメモ（任意）',
                    '프로젝트 메모 (선택)',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: widget.teams.busy ? null : _submit,
                    child: Text(dtr('保存', 'Save', '保存', '저장')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
