import 'dart:convert';
import 'cloud_sync.dart';
import 'models.dart';

enum BackupSourceKind { workspace, cloudSnapshot }

class ParsedBackupImport {
  final Workspace workspace;
  final BackupSourceKind sourceKind;
  final int projectCount;
  final int taskCount;
  final int habitCount;
  final int rewardCount;
  final int completedCount;
  final int stageCount;
  final bool hasReviewNotes;

  const ParsedBackupImport({
    required this.workspace,
    required this.sourceKind,
    required this.projectCount,
    required this.taskCount,
    this.habitCount = 0,
    this.rewardCount = 0,
    required this.completedCount,
    required this.stageCount,
    required this.hasReviewNotes,
  });
}

const _maxImportBytes = 5 * 1024 * 1024;
const _allowedTopKeys = {
  'schemaVersion',
  'revision',
  'projects',
  'tasks',
  'habits',
  'rewards',
  'settings',
  'reviewNotes',
};

String formatWorkspaceExportJson(Workspace workspace) {
  validateWorkspace(workspace);
  return const JsonEncoder.withIndent('  ').convert(workspace.toJson());
}

ParsedBackupImport parseBackupImportJson(String rawText) {
  if (rawText.trim().isEmpty) {
    throw const FormatException('备份文件内容为空；没有替换现有数据');
  }
  if (utf8.encode(rawText).length > _maxImportBytes) {
    throw const FormatException('备份文件超过 5 MB 限制；没有替换现有数据');
  }
  Object? decoded;
  try {
    decoded = jsonDecode(rawText);
  } catch (_) {
    throw const FormatException('备份文件不是有效的 JSON 格式；没有替换现有数据');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('备份文件顶层必须是 JSON 对象；没有替换现有数据');
  }

  Workspace workspace;
  BackupSourceKind sourceKind;
  var hasReviewNotes = false;

  if (decoded.containsKey('serverRevision') && decoded.containsKey('workspace')) {
    final snapshot = ServerSnapshot.fromJson(decoded);
    workspace = snapshot.workspace;
    sourceKind = BackupSourceKind.cloudSnapshot;
  } else {
    for (final key in decoded.keys) {
      if (!_allowedTopKeys.contains(key)) {
        throw FormatException('备份文件包含无法识别的字段 $key；没有替换现有数据');
      }
    }
    if (decoded['schemaVersion'] != 1) {
      throw const FormatException('备份文件 schemaVersion 不受支持；没有替换现有数据');
    }
    final rev = decoded['revision'];
    if (rev != null && (rev is! int || rev < 0)) {
      throw const FormatException('备份文件版本号无效；没有替换现有数据');
    }
    if (decoded['projects'] is! List || decoded['tasks'] is! List) {
      throw const FormatException('备份文件缺少有效的项目或任务列表；没有替换现有数据');
    }
    final rawSettings = decoded['settings'];
    if (rawSettings is! Map<String, dynamic>) {
      throw const FormatException('备份文件缺少有效的 settings 配置；没有替换现有数据');
    }
    final rawNotes = decoded['reviewNotes'];
    var notes = const <String, String>{};
    if (rawNotes != null) {
      if (rawNotes is! Map<String, dynamic>) {
        throw const FormatException('备份文件回顾备注格式无效；没有替换现有数据');
      }
      final parsedNotes = <String, String>{};
      for (final entry in rawNotes.entries) {
        if (!validDay(entry.key) || entry.value is! String) {
          throw const FormatException('备份文件回顾备注格式无效；没有替换现有数据');
        }
        parsedNotes[entry.key] = entry.value as String;
      }
      notes = parsedNotes;
      hasReviewNotes = parsedNotes.isNotEmpty;
    }

    final rawHabits = decoded['habits'];
    if (rawHabits != null && rawHabits is! List) {
      throw const FormatException('备份文件习惯列表格式无效；没有替换现有数据');
    }
    final rawRewards = decoded['rewards'];
    if (rawRewards != null && rawRewards is! List) {
      throw const FormatException('备份文件奖励列表格式无效；没有替换现有数据');
    }

    workspace = Workspace(
      revision: (rev as int?) ?? 0,
      projects: (decoded['projects'] as List).map(TodoProject.fromJson).toList(),
      tasks: (decoded['tasks'] as List).map(TodoTask.fromJson).toList(),
      habits: rawHabits == null
          ? const []
          : (rawHabits as List).map(TodoHabit.fromJson).toList(),
      rewards: rawRewards == null
          ? const []
          : (rawRewards as List).map(TodoReward.fromJson).toList(),
      settings: WorkspaceSettings.fromJson(rawSettings),
      reviewNotes: notes,
    );
    validateWorkspace(workspace);
    sourceKind = BackupSourceKind.workspace;
  }

  return ParsedBackupImport(
    workspace: workspace,
    sourceKind: sourceKind,
    projectCount: workspace.projects.length,
    taskCount: workspace.tasks.length,
    habitCount: workspace.habits.length,
    rewardCount: workspace.rewards.length,
    completedCount: workspace.tasks.where((t) => t.status == 'done').length,
    stageCount: workspace.tasks.where((t) => t.kind == 'stage').length,
    hasReviewNotes: hasReviewNotes,
  );
}
