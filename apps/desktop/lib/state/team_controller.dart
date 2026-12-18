import 'package:flutter/foundation.dart';
import '../domain/cloud_sync.dart';
import '../domain/teams.dart';
import '../storage/cloud_client.dart';

class TeamController extends ChangeNotifier {
  final CloudClient _cloud;
  final String? Function() _sessionId;
  List<TeamSummary> teams = const [];
  TeamDetail? activeTeam;
  List<MyTeamTaskItem> myTasks = const [];
  bool loading = false;
  bool busy = false;
  String? error;
  String? notice;
  bool _disposed = false;

  TeamController(this._cloud, this._sessionId);

  bool get isLoggedIn => _sessionId() != null;
  int get totalUnlockedRewards =>
      teams.fold(0, (sum, item) => sum + item.unlockedRewardCount);

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  String _message(Object err) => err is ApiException
      ? err.message
      : err is FormatException
      ? err.message
      : '小队请求失败，请检查网络后重试';

  void clear() {
    teams = const [];
    activeTeam = null;
    myTasks = const [];
    loading = false;
    busy = false;
    error = null;
    notice = null;
    _publish();
  }

  Future<void> refreshMyTasks(String day) async {
    final sid = _sessionId();
    if (sid == null) {
      if (myTasks.isNotEmpty) {
        myTasks = const [];
        _publish();
      }
      return;
    }
    try {
      final list = await _cloud.listMyTeamTasks(day, expectedSessionId: sid);
      if (_sessionId() != sid) return;
      myTasks = list;
      _publish();
    } catch (_) {
      // Keep today page smooth even if team endpoint is temporarily unreachable.
    }
  }

  Future<void> refreshAll(String day, {String? selectTeamId}) async {
    final sid = _sessionId();
    if (sid == null) {
      clear();
      return;
    }
    loading = true;
    error = null;
    _publish();
    try {
      final list = await _cloud.listTeams(day, expectedSessionId: sid);
      if (_sessionId() != sid) return;
      teams = list;
      final targetId = selectTeamId ??
          (activeTeam != null && list.any((t) => t.id == activeTeam!.team.id)
              ? activeTeam!.team.id
              : (list.isNotEmpty ? list.first.id : null));
      if (targetId != null) {
        final detail = await _cloud.getTeamDetail(
          targetId,
          day,
          expectedSessionId: sid,
        );
        if (_sessionId() != sid) return;
        activeTeam = detail;
      } else {
        activeTeam = null;
      }
      myTasks = await _cloud.listMyTeamTasks(day, expectedSessionId: sid);
    } catch (e) {
      if (_sessionId() == sid) error = _message(e);
    } finally {
      if (_sessionId() == sid) {
        loading = false;
        _publish();
      }
    }
  }

  Future<void> selectTeam(String teamId, String day) async {
    final sid = _sessionId();
    if (sid == null) return;
    loading = true;
    error = null;
    _publish();
    try {
      final detail = await _cloud.getTeamDetail(
        teamId,
        day,
        expectedSessionId: sid,
      );
      if (_sessionId() != sid) return;
      activeTeam = detail;
      _syncSummary(detail.team);
    } catch (e) {
      if (_sessionId() == sid) error = _message(e);
    } finally {
      if (_sessionId() == sid) {
        loading = false;
        _publish();
      }
    }
  }

  void _syncSummary(TeamSummary summary) {
    final exists = teams.any((t) => t.id == summary.id);
    teams = exists
        ? [for (final t in teams) t.id == summary.id ? summary : t]
        : [...teams, summary];
  }

  Future<bool> _mutateDetail(
    String day,
    Future<TeamDetail> Function(String sid) action, {
    String? successNotice,
    bool reloadMyTasks = false,
  }) async {
    final sid = _sessionId();
    if (sid == null || busy) return false;
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      final detail = await action(sid);
      if (_sessionId() != sid) return false;
      activeTeam = detail;
      _syncSummary(detail.team);
      if (reloadMyTasks) {
        myTasks = await _cloud.listMyTeamTasks(day, expectedSessionId: sid);
      }
      notice = successNotice;
      return true;
    } catch (e) {
      if (_sessionId() == sid) error = _message(e);
      return false;
    } finally {
      if (_sessionId() == sid) {
        busy = false;
        _publish();
      }
    }
  }

  Future<bool> createTeam({
    required String name,
    String motto = '',
    required String day,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.createTeam(
      name: name,
      motto: motto,
      day: day,
      expectedSessionId: sid,
    ),
    successNotice: '小队已创建，快把邀请码分享给搭子吧',
  );

  Future<bool> joinTeam({required String inviteCode, required String day}) =>
      _mutateDetail(
        day,
        (sid) => _cloud.joinTeam(
          inviteCode: inviteCode,
          day: day,
          expectedSessionId: sid,
        ),
        successNotice: '已加入小队',
        reloadMyTasks: true,
      );

  Future<bool> updateTeam(
    String teamId, {
    required String name,
    required String motto,
    required String day,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.updateTeam(
      teamId,
      name: name,
      motto: motto,
      day: day,
      expectedSessionId: sid,
    ),
    successNotice: '小队信息已更新',
  );

  Future<bool> rotateInviteCode(String teamId, String day) => _mutateDetail(
    day,
    (sid) => _cloud.rotateTeamInviteCode(teamId, day, expectedSessionId: sid),
    successNotice: '邀请码已刷新',
  );

  Future<bool> leaveOrDeleteTeam(
    String teamId, {
    required bool isDelete,
    required String day,
  }) async {
    final sid = _sessionId();
    if (sid == null || busy) return false;
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      if (isDelete) {
        await _cloud.deleteTeam(teamId, expectedSessionId: sid);
      } else {
        await _cloud.leaveTeam(teamId, expectedSessionId: sid);
      }
      if (_sessionId() != sid) return false;
      teams = teams.where((t) => t.id != teamId).toList();
      activeTeam = null;
      if (teams.isNotEmpty) {
        activeTeam = await _cloud.getTeamDetail(
          teams.first.id,
          day,
          expectedSessionId: sid,
        );
      }
      myTasks = await _cloud.listMyTeamTasks(day, expectedSessionId: sid);
      notice = isDelete ? '小队已解散' : '已退出小队';
      return true;
    } catch (e) {
      if (_sessionId() == sid) error = _message(e);
      return false;
    } finally {
      if (_sessionId() == sid) {
        busy = false;
        _publish();
      }
    }
  }

  Future<bool> removeMember(String teamId, String userId, String day) =>
      _mutateDetail(
        day,
        (sid) => _cloud.removeTeamMember(
          teamId,
          userId,
          day,
          expectedSessionId: sid,
        ),
        successNotice: '已移除成员',
      );

  Future<bool> createHabit(
    String teamId, {
    required String title,
    String note = '',
    String color = 'ocean',
    required String day,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.createTeamHabit(
      teamId,
      title: title,
      note: note,
      color: color,
      day: day,
      expectedSessionId: sid,
    ),
    successNotice: '已添加组队习惯',
  );

  Future<bool> deleteHabit(String teamId, String habitId, String day) =>
      _mutateDetail(
        day,
        (sid) => _cloud.deleteTeamHabit(
          teamId,
          habitId,
          day,
          expectedSessionId: sid,
        ),
        successNotice: '已删除组队习惯',
      );

  Future<bool> checkInHabit(String teamId, String habitId, String day) =>
      _mutateDetail(
        day,
        (sid) => _cloud.checkInTeamHabit(
          teamId,
          habitId,
          day,
          expectedSessionId: sid,
        ),
        successNotice: '今日小队打卡已点亮 ✨',
      );

  Future<bool> echoCheckin(
    String teamId,
    String habitId, {
    required String targetUserId,
    required String day,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.echoTeamHabitCheckin(
      teamId,
      habitId,
      targetUserId: targetUserId,
      day: day,
      expectedSessionId: sid,
    ),
    successNotice: '已送出一个温暖回响 ✨',
  );

  Future<bool> createTask(
    String teamId, {
    required String title,
    String note = '',
    String? scheduledOn,
    bool assignToMe = false,
    required String day,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.createTeamTask(
      teamId,
      title: title,
      note: note,
      scheduledOn: scheduledOn,
      assignToMe: assignToMe,
      day: day,
      expectedSessionId: sid,
    ),
    successNotice: '已添加小队任务',
    reloadMyTasks: assignToMe,
  );

  Future<bool> updateTask(
    String teamId,
    String taskId, {
    bool claim = false,
    bool unclaim = false,
    String? status,
    required String day,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.updateTeamTask(
      teamId,
      taskId,
      claim: claim,
      unclaim: unclaim,
      status: status,
      day: day,
      expectedSessionId: sid,
    ),
    reloadMyTasks: true,
  );

  Future<bool> deleteTask(String teamId, String taskId, String day) =>
      _mutateDetail(
        day,
        (sid) => _cloud.deleteTeamTask(
          teamId,
          taskId,
          day,
          expectedSessionId: sid,
        ),
        reloadMyTasks: true,
      );

  Future<bool> createReward(
    String teamId, {
    required String title,
    String note = '',
    required String targetKind,
    String? habitId,
    required int targetCount,
    required String day,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.createTeamReward(
      teamId,
      title: title,
      note: note,
      targetKind: targetKind,
      habitId: habitId,
      targetCount: targetCount,
      day: day,
      expectedSessionId: sid,
    ),
    successNotice: '已设定小队共同心愿',
  );

  Future<bool> redeemReward(
    String teamId,
    String rewardId, {
    required String day,
    String? note,
  }) => _mutateDetail(
    day,
    (sid) => _cloud.redeemTeamReward(
      teamId,
      rewardId,
      day: day,
      note: note,
      expectedSessionId: sid,
    ),
    successNotice: '全队心愿已兑现 ✨',
  );

  Future<bool> deleteReward(String teamId, String rewardId, String day) =>
      _mutateDetail(
        day,
        (sid) => _cloud.deleteTeamReward(
          teamId,
          rewardId,
          day,
          expectedSessionId: sid,
        ),
      );

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
