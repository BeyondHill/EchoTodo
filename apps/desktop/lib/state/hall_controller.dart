import 'package:flutter/foundation.dart';
import '../domain/cloud_sync.dart';
import '../domain/hall.dart';
import '../storage/cloud_client.dart';

class HallController extends ChangeNotifier {
  final CloudClient _cloud;
  final String? Function() _sessionId;

  List<PublicHabitSummary> hallItems = const [];
  List<PublicHabitSummary> myItems = const [];
  PublicHabitDetail? activeDetail;
  bool loading = false;
  bool busy = false;
  String? error;
  String? notice;
  bool _disposed = false;

  HallController(this._cloud, this._sessionId);

  bool get isLoggedIn => _sessionId() != null;

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  String _err(Object e) => e is ApiException ? e.message : '操作失败，请检查网络后重试';

  void clearUserState() {
    myItems = const [];
    activeDetail = null;
    error = null;
    notice = null;
    _publish();
  }

  void _syncSummary(PublicHabitSummary summary) {
    if (summary.isPublic) {
      final idx = hallItems.indexWhere((h) => h.id == summary.id);
      hallItems = idx >= 0
          ? [
              for (var i = 0; i < hallItems.length; i++)
                i == idx ? summary : hallItems[i],
            ]
          : [summary, ...hallItems];
    } else {
      hallItems = hallItems.where((h) => h.id != summary.id).toList();
    }

    if (summary.joined) {
      final idx = myItems.indexWhere((h) => h.id == summary.id);
      myItems = idx >= 0
          ? [
              for (var i = 0; i < myItems.length; i++)
                i == idx ? summary : myItems[i],
            ]
          : [summary, ...myItems];
    } else {
      myItems = myItems.where((h) => h.id != summary.id).toList();
    }
  }

  Future<void> refreshHall({
    required String day,
    String category = '',
    String query = '',
    String sort = 'active',
    bool joinedOnly = false,
  }) async {
    loading = true;
    error = null;
    _publish();
    try {
      hallItems = await _cloud.listHabitHall(
        day: day,
        category: category,
        query: query,
        sort: sort,
        joinedOnly: joinedOnly,
      );
    } catch (e) {
      error = _err(e);
    } finally {
      loading = false;
      _publish();
    }
  }

  Future<void> refreshMine(String day) async {
    final sid = _sessionId();
    if (sid == null) {
      myItems = const [];
      _publish();
      return;
    }
    try {
      final list = await _cloud.listMyHallHabits(day, expectedSessionId: sid);
      if (_sessionId() != sid) return;
      myItems = list;
      _publish();
    } catch (_) {
      /* keep Today & Habits smooth */
    }
  }

  Future<PublicHabitDetail?> openDetail(String habitId, String day) async {
    busy = true;
    error = null;
    _publish();
    try {
      final detail = await _cloud.getHabitHallDetail(habitId, day);
      activeDetail = detail;
      _syncSummary(detail.habit);
      return detail;
    } catch (e) {
      error = _err(e);
      return null;
    } finally {
      busy = false;
      _publish();
    }
  }

  void closeDetail() {
    activeDetail = null;
    _publish();
  }

  Future<PublicHabitDetail?> createHabit({
    required String title,
    String note = '',
    String category = 'other',
    String color = 'ocean',
    String visibility = 'public',
    int maxMembers = 50,
    required String day,
  }) async {
    final sid = _sessionId();
    if (sid == null) {
      error = '请先登录云端账号后再发布到打卡大厅';
      _publish();
      return null;
    }
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      final detail = await _cloud.createHallHabit(
        title: title,
        note: note,
        category: category,
        color: color,
        visibility: visibility,
        maxMembers: maxMembers,
        day: day,
        expectedSessionId: sid,
      );
      _syncSummary(detail.habit);
      notice = detail.habit.isPublic ? '已发布到打卡大厅，大家可以直接加入啦' : '已创建为不公开打卡';
      return detail;
    } catch (e) {
      error = _err(e);
      return null;
    } finally {
      busy = false;
      _publish();
    }
  }

  Future<PublicHabitDetail?> updateHabit(
    String habitId, {
    String? title,
    String? note,
    String? category,
    String? color,
    String? visibility,
    int? maxMembers,
    required String day,
  }) async {
    final sid = _sessionId();
    if (sid == null) return null;
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      final detail = await _cloud.updateHallHabit(
        habitId,
        title: title,
        note: note,
        category: category,
        color: color,
        visibility: visibility,
        maxMembers: maxMembers,
        day: day,
        expectedSessionId: sid,
      );
      _syncSummary(detail.habit);
      if (activeDetail?.habit.id == habitId) activeDetail = detail;
      notice = visibility == 'private'
          ? '已设为不公开（大厅不再展示）'
          : visibility == 'public'
          ? '已公开到打卡大厅'
          : '已更新打卡设置';
      return detail;
    } catch (e) {
      error = _err(e);
      return null;
    } finally {
      busy = false;
      _publish();
    }
  }

  Future<bool> deleteHabit(String habitId) async {
    final sid = _sessionId();
    if (sid == null) return false;
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      await _cloud.deleteHallHabit(habitId, expectedSessionId: sid);
      hallItems = hallItems.where((h) => h.id != habitId).toList();
      myItems = myItems.where((h) => h.id != habitId).toList();
      if (activeDetail?.habit.id == habitId) activeDetail = null;
      notice = '已删除该公开打卡';
      return true;
    } catch (e) {
      error = _err(e);
      return false;
    } finally {
      busy = false;
      _publish();
    }
  }

  Future<PublicHabitDetail?> joinHabit(String habitId, String day) async {
    final sid = _sessionId();
    if (sid == null) {
      error = '请先登录云端账号再加入公开打卡';
      _publish();
      return null;
    }
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      final detail = await _cloud.joinHallHabit(
        habitId,
        day,
        expectedSessionId: sid,
      );
      _syncSummary(detail.habit);
      if (activeDetail?.habit.id == habitId) activeDetail = detail;
      notice = '已加入「${detail.habit.title}」，现在可以每天一起打卡啦';
      return detail;
    } catch (e) {
      error = _err(e);
      return null;
    } finally {
      busy = false;
      _publish();
    }
  }

  Future<bool> leaveHabit(String habitId) async {
    final sid = _sessionId();
    if (sid == null) return false;
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      await _cloud.leaveHallHabit(habitId, expectedSessionId: sid);
      myItems = myItems.where((h) => h.id != habitId).toList();
      hallItems = hallItems
          .map(
            (h) => h.id == habitId
                ? h.copyWith(
                    joined: false,
                    myRole: '',
                    memberCount: h.memberCount > 0 ? h.memberCount - 1 : 0,
                  )
                : h,
          )
          .toList();
      if (activeDetail?.habit.id == habitId) activeDetail = null;
      notice = '已退出该打卡';
      return true;
    } catch (e) {
      error = _err(e);
      return false;
    } finally {
      busy = false;
      _publish();
    }
  }

  Future<PublicHabitDetail?> checkIn(String habitId, String day) async {
    final sid = _sessionId();
    if (sid == null) {
      error = '请先登录云端账号';
      _publish();
      return null;
    }
    busy = true;
    error = null;
    notice = null;
    _publish();
    try {
      final detail = await _cloud.checkInHallHabit(
        habitId,
        day,
        expectedSessionId: sid,
      );
      _syncSummary(detail.habit);
      if (activeDetail?.habit.id == habitId) activeDetail = detail;
      notice = '已点亮今日「${detail.habit.title}」';
      return detail;
    } catch (e) {
      error = _err(e);
      return null;
    } finally {
      busy = false;
      _publish();
    }
  }

  Future<PublicHabitDetail?> echoParticipant(
    String habitId,
    int targetUserId,
    String day,
  ) async {
    final sid = _sessionId();
    if (sid == null) return null;
    busy = true;
    error = null;
    _publish();
    try {
      final detail = await _cloud.echoHallHabitCheckin(
        habitId,
        targetUserId: targetUserId,
        day: day,
        expectedSessionId: sid,
      );
      _syncSummary(detail.habit);
      activeDetail = detail;
      return detail;
    } catch (e) {
      error = _err(e);
      return null;
    } finally {
      busy = false;
      _publish();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
