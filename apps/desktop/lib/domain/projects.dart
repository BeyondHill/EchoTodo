import 'focus.dart';
import 'models.dart';
import 'workspace_rules.dart';

class ProjectTemplateStage {
  final String title;
  final List<String> steps;
  const ProjectTemplateStage({required this.title, required this.steps});
}

class ProjectTemplate {
  final String id;
  final String name;
  final String summary;
  final String defaultColor;
  final List<ProjectTemplateStage> stages;
  const ProjectTemplate({
    required this.id,
    required this.name,
    required this.summary,
    required this.defaultColor,
    required this.stages,
  });
}

const projectColorOptions = [
  (id: 'ocean', label: '海蓝', hex: 0xFF4B728F),
  (id: 'amber', label: '琥珀', hex: 0xFFC68A38),
  (id: 'terracotta', label: '赤陶', hex: 0xFFC06A4B),
  (id: 'sage', label: '青苔', hex: 0xFF5D8768),
  (id: 'lavender', label: '薰衣草', hex: 0xFF7D6A9E),
];

int projectColorHex(String color) {
  for (final item in projectColorOptions) {
    if (item.id == color) return item.hex;
  }
  return 0xFF4B728F;
}

const projectTemplates = [
  ProjectTemplate(
    id: 'blank',
    name: '空白项目',
    summary: '轻装出发，自由添加阶段与步骤',
    defaultColor: 'ocean',
    stages: [],
  ),
  ProjectTemplate(
    id: 'product-launch',
    name: '产品开发上线',
    summary: '需求、实现、测试与上线回响',
    defaultColor: 'ocean',
    stages: [
      ProjectTemplateStage(
        title: '需求与设计',
        steps: ['梳理核心目标与边界', '确认界面草图与数据契约'],
      ),
      ProjectTemplateStage(
        title: '开发实现',
        steps: ['搭建核心功能与数据层', '打通关键交互流程'],
      ),
      ProjectTemplateStage(
        title: '测试与上线',
        steps: ['核心路径回归检查', '发布上线并记录复盘'],
      ),
    ],
  ),
  ProjectTemplate(
    id: 'study-sprint',
    name: '学习备考冲刺',
    summary: '夯实基础、专项演练、复盘查漏',
    defaultColor: 'sage',
    stages: [
      ProjectTemplateStage(
        title: '梳理知识框架',
        steps: ['整理目录与重点清单', '完成首轮精读笔记'],
      ),
      ProjectTemplateStage(
        title: '专项练习与模拟',
        steps: ['按模块完成练习题', '限时模拟并统计薄弱项'],
      ),
      ProjectTemplateStage(
        title: '冲刺复盘',
        steps: ['重做错题本', '调整作息与考前清单'],
      ),
    ],
  ),
  ProjectTemplate(
    id: 'trip-event',
    name: '旅行活动筹备',
    summary: '路线预算、预订确认、行前准备',
    defaultColor: 'amber',
    stages: [
      ProjectTemplateStage(
        title: '路线与预算',
        steps: ['确定出行日期与同行人', '列出交通住宿与必去清单'],
      ),
      ProjectTemplateStage(
        title: '预订与确认',
        steps: ['预订车票/机票与住宿', '预约门票或餐厅'],
      ),
      ProjectTemplateStage(
        title: '行前准备',
        steps: ['核对证件与行李清单', '整理随行备忘与紧急联络'],
      ),
    ],
  ),
];

List<TodoTask> instantiateProjectTemplate(
  String projectId,
  String templateId, {
  String category = 'work',
}) {
  final tpl = projectTemplates.where((t) => t.id == templateId).firstOrNull;
  if (tpl == null || tpl.stages.isEmpty) return const [];
  final out = <TodoTask>[];
  for (final st in tpl.stages) {
    final stage = TodoTask(
      id: newId(),
      title: st.title,
      kind: 'stage',
      category: category,
      projectId: projectId,
    );
    out.add(stage);
    for (final step in st.steps) {
      out.add(
        TodoTask(
          id: newId(),
          title: step,
          kind: 'task',
          category: category,
          projectId: projectId,
          parentId: stage.id,
        ),
      );
    }
  }
  return out;
}

List<Map<String, String>> templateInitialTeamTasks(String templateId) {
  final tpl = projectTemplates.where((t) => t.id == templateId).firstOrNull;
  if (tpl == null || tpl.stages.isEmpty) return const [];
  final out = <Map<String, String>>[];
  for (final st in tpl.stages) {
    for (final step in st.steps) {
      out.add({'title': step, 'stageTitle': st.title});
    }
  }
  return out;
}

int diffDays(String fromDay, String toDay) {
  final a = DateTime.parse('${fromDay}T00:00:00Z');
  final b = DateTime.parse('${toDay}T00:00:00Z');
  return b.difference(a).inDays;
}

String _shiftDay(String day, int offset) {
  final dt = DateTime.parse('${day}T00:00:00Z').add(Duration(days: offset));
  return localDay(dt);
}

List<TodoTask> actionableProjectTasks(List<TodoTask> tasks, String projectId) {
  final all = tasks.where((t) => t.projectId == projectId).toList();
  final parentsWithChildren = all
      .where((t) => t.parentId != null)
      .map((t) => t.parentId!)
      .toSet();
  return all
      .where((t) => !(t.kind == 'stage' && parentsWithChildren.contains(t.id)))
      .toList();
}

class ProjectHealthSummary {
  final int total;
  final int done;
  final int doing;
  final int todo;
  final double ratio;
  final int stagesTotal;
  final int stagesDone;
  final int overdue;
  final int dueThisWeek;
  final int focusMinutes;
  final int? daysRemaining;
  final TodoTask? nextStepTask;

  const ProjectHealthSummary({
    required this.total,
    required this.done,
    required this.doing,
    required this.todo,
    required this.ratio,
    required this.stagesTotal,
    required this.stagesDone,
    required this.overdue,
    required this.dueThisWeek,
    required this.focusMinutes,
    required this.daysRemaining,
    required this.nextStepTask,
  });
}

ProjectHealthSummary projectHealthSummary(
  Workspace state,
  TodoProject project,
  String today, {
  List<FocusRecord> focusRecords = const [],
}) {
  final all = state.tasks.where((t) => t.projectId == project.id).toList();
  final allIds = all.map((t) => t.id).toSet();
  final stages = all.where((t) => t.kind == 'stage').toList();
  final actionable = actionableProjectTasks(state.tasks, project.id);
  final done = actionable.where((t) => t.status == 'done').length;
  final doing = actionable.where((t) => t.status == 'doing').length;
  final todo = actionable.where((t) => t.status == 'todo').length;
  final weekEnd = _shiftDay(today, 7);
  final overdue = actionable
      .where((t) => t.status != 'done' && t.dueOn != null && t.dueOn!.compareTo(today) < 0)
      .length;
  final dueThisWeek = actionable
      .where(
        (t) =>
            t.status != 'done' &&
            t.dueOn != null &&
            t.dueOn!.compareTo(today) >= 0 &&
            t.dueOn!.compareTo(weekEnd) <= 0,
      )
      .length;
  final focusMinutes = focusRecords
      .where((r) => r.taskId != null && allIds.contains(r.taskId))
      .fold<int>(0, (sum, r) => sum + (r.durationMs / 60000).round());
  final daysRemaining =
      project.dueOn == null ? null : diffDays(today, project.dueOn!);

  final openTasks = actionable.where((t) => t.status != 'done').toList();
  openTasks.sort((a, b) {
    final aDoing = a.status == 'doing' ? 0 : 1;
    final bDoing = b.status == 'doing' ? 0 : 1;
    if (aDoing != bDoing) return aDoing.compareTo(bDoing);
    final aDue = a.dueOn ?? a.scheduledOn ?? '9999-99-99';
    final bDue = b.dueOn ?? b.scheduledOn ?? '9999-99-99';
    final cmp = aDue.compareTo(bDue);
    if (cmp != 0) return cmp;
    return (b.important ? 1 : 0).compareTo(a.important ? 1 : 0);
  });

  return ProjectHealthSummary(
    total: actionable.length,
    done: done,
    doing: doing,
    todo: todo,
    ratio: actionable.isNotEmpty
        ? done / actionable.length
        : (project.status == 'completed' ? 1.0 : 0.0),
    stagesTotal: stages.length,
    stagesDone: stages.where((s) => s.status == 'done').length,
    overdue: overdue,
    dueThisWeek: dueThisWeek,
    focusMinutes: focusMinutes,
    daysRemaining: daysRemaining,
    nextStepTask: openTasks.firstOrNull,
  );
}

class ProjectKanbanColumns {
  final List<TodoTask> todo;
  final List<TodoTask> doing;
  final List<TodoTask> done;
  const ProjectKanbanColumns({
    required this.todo,
    required this.doing,
    required this.done,
  });
}

ProjectKanbanColumns projectKanbanColumns(
  List<TodoTask> tasks,
  String projectId,
) {
  final actionable = actionableProjectTasks(tasks, projectId);
  return ProjectKanbanColumns(
    todo: actionable.where((t) => t.status == 'todo').toList(),
    doing: actionable.where((t) => t.status == 'doing').toList(),
    done: actionable.where((t) => t.status == 'done').toList(),
  );
}

class RoadmapStageItem {
  final TodoTask stage;
  final List<TodoTask> children;
  final int completed;
  final int total;
  final double ratio;
  final String? startOn;
  final String? dueOn;
  final bool overdue;
  const RoadmapStageItem({
    required this.stage,
    required this.children,
    required this.completed,
    required this.total,
    required this.ratio,
    required this.startOn,
    required this.dueOn,
    required this.overdue,
  });
}

class ProjectRoadmapData {
  final List<RoadmapStageItem> stages;
  final List<TodoTask> looseTasks;
  final String? rangeStart;
  final String? rangeEnd;
  const ProjectRoadmapData({
    required this.stages,
    required this.looseTasks,
    required this.rangeStart,
    required this.rangeEnd,
  });
}

ProjectRoadmapData projectRoadmap(
  Workspace state,
  TodoProject project,
  String today,
) {
  final all = state.tasks.where((t) => t.projectId == project.id).toList();
  final stageTasks = all.where((t) => t.kind == 'stage').toList();
  final stageIds = stageTasks.map((s) => s.id).toSet();
  final looseTasks = all
      .where(
        (t) =>
            t.kind != 'stage' &&
            (t.parentId == null || !stageIds.contains(t.parentId)),
      )
      .toList();

  final dateCandidates = <String>[
    if (project.startOn != null) project.startOn!,
    if (project.dueOn != null) project.dueOn!,
  ];

  final stages = stageTasks.map((stage) {
    final children = all.where((t) => t.parentId == stage.id).toList();
    final prog = WorkspaceRules.progress(state, stage.id);
    final starts = <String>[
      if (stage.startOn != null) stage.startOn!,
      for (final c in children)
        if ((c.startOn ?? c.scheduledOn) != null) (c.startOn ?? c.scheduledOn)!,
    ]..sort();
    final dues = <String>[
      if (stage.dueOn != null) stage.dueOn!,
      for (final c in children)
        if ((c.dueOn ?? c.scheduledOn) != null) (c.dueOn ?? c.scheduledOn)!,
    ]..sort();
    final startOn = starts.isEmpty ? null : starts.first;
    final dueOn = dues.isEmpty ? null : dues.last;
    if (startOn != null) dateCandidates.add(startOn);
    if (dueOn != null) dateCandidates.add(dueOn);
    final overdue = stage.status != 'done' &&
        dueOn != null &&
        dueOn.compareTo(today) < 0;
    final ratio = prog.total > 0
        ? prog.completed / prog.total
        : (stage.status == 'done' ? 1.0 : 0.0);
    return RoadmapStageItem(
      stage: stage,
      children: children,
      completed: prog.completed,
      total: prog.total,
      ratio: ratio,
      startOn: startOn,
      dueOn: dueOn,
      overdue: overdue,
    );
  }).toList();

  dateCandidates.sort();
  return ProjectRoadmapData(
    stages: stages,
    looseTasks: looseTasks,
    rangeStart: dateCandidates.isEmpty ? null : dateCandidates.first,
    rangeEnd: dateCandidates.isEmpty ? null : dateCandidates.last,
  );
}
