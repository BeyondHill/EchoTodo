const hallCategories = <String>[
  'morning',
  'study',
  'fitness',
  'reading',
  'life',
  'other',
];

const hallCategoryLabels = <String, String>{
  'morning': '早起',
  'study': '学习',
  'fitness': '运动',
  'reading': '阅读',
  'life': '生活',
  'other': '其他',
};

String hallDisplayName(String nickname, String username) {
  final nick = nickname.trim();
  if (nick.isNotEmpty) return nick;
  final user = username.trim();
  return user.isNotEmpty ? '@$user' : '伙伴';
}

String hallCapacityText(int memberCount, int maxMembers) =>
    maxMembers <= 0 ? '$memberCount 人参与' : '$memberCount / $maxMembers 人';

int _readInt(Object? raw, [int fallback = 0]) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw) ?? fallback;
  return fallback;
}

String _readString(Object? raw, [String fallback = '']) =>
    raw == null ? fallback : raw.toString();

bool _readBool(Object? raw) => raw == true;

class PublicHabitSummary {
  final String id;
  final String title;
  final String note;
  final String category;
  final String color;
  final String visibility;
  final int maxMembers;
  final int ownerUserId;
  final String ownerUsername;
  final String ownerNickname;
  final int memberCount;
  final int checkedInTodayCount;
  final int totalCheckins;
  final bool joined;
  final String myRole;
  final bool checkedInToday;
  final int myTotalDays;
  final String createdAt;
  final String updatedAt;

  const PublicHabitSummary({
    required this.id,
    required this.title,
    this.note = '',
    this.category = 'other',
    this.color = 'ocean',
    this.visibility = 'public',
    this.maxMembers = 50,
    this.ownerUserId = 0,
    this.ownerUsername = '',
    this.ownerNickname = '',
    this.memberCount = 0,
    this.checkedInTodayCount = 0,
    this.totalCheckins = 0,
    this.joined = false,
    this.myRole = '',
    this.checkedInToday = false,
    this.myTotalDays = 0,
    this.createdAt = '',
    this.updatedAt = '',
  });

  bool get isOwner => myRole == 'owner';
  bool get isPublic => visibility == 'public';
  bool get isFull => !joined && maxMembers > 0 && memberCount >= maxMembers;

  PublicHabitSummary copyWith({
    bool? joined,
    String? myRole,
    int? memberCount,
    bool? checkedInToday,
    int? checkedInTodayCount,
    String? visibility,
  }) => PublicHabitSummary(
    id: id,
    title: title,
    note: note,
    category: category,
    color: color,
    visibility: visibility ?? this.visibility,
    maxMembers: maxMembers,
    ownerUserId: ownerUserId,
    ownerUsername: ownerUsername,
    ownerNickname: ownerNickname,
    memberCount: memberCount ?? this.memberCount,
    checkedInTodayCount: checkedInTodayCount ?? this.checkedInTodayCount,
    totalCheckins: totalCheckins,
    joined: joined ?? this.joined,
    myRole: myRole ?? this.myRole,
    checkedInToday: checkedInToday ?? this.checkedInToday,
    myTotalDays: myTotalDays,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  factory PublicHabitSummary.fromJson(Object? raw) {
    final map = raw is Map<String, dynamic>
        ? raw
        : raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    return PublicHabitSummary(
      id: _readString(map['id']),
      title: _readString(map['title']),
      note: _readString(map['note']),
      category: _readString(map['category'], 'other'),
      color: _readString(map['color'], 'ocean'),
      visibility: _readString(map['visibility'], 'public'),
      maxMembers: _readInt(map['maxMembers'], 50),
      ownerUserId: _readInt(map['ownerUserId']),
      ownerUsername: _readString(map['ownerUsername']),
      ownerNickname: _readString(map['ownerNickname']),
      memberCount: _readInt(map['memberCount']),
      checkedInTodayCount: _readInt(map['checkedInTodayCount']),
      totalCheckins: _readInt(map['totalCheckins']),
      joined: _readBool(map['joined']),
      myRole: _readString(map['myRole']),
      checkedInToday: _readBool(map['checkedInToday']),
      myTotalDays: _readInt(map['myTotalDays']),
      createdAt: _readString(map['createdAt']),
      updatedAt: _readString(map['updatedAt']),
    );
  }
}

class HallParticipant {
  final int userId;
  final String username;
  final String nickname;
  final String checkedAt;
  final int echoCount;
  final bool echoedByMe;

  const HallParticipant({
    required this.userId,
    required this.username,
    required this.nickname,
    required this.checkedAt,
    required this.echoCount,
    required this.echoedByMe,
  });

  factory HallParticipant.fromJson(Object? raw) {
    final map = raw is Map<String, dynamic>
        ? raw
        : raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    return HallParticipant(
      userId: _readInt(map['userId']),
      username: _readString(map['username']),
      nickname: _readString(map['nickname']),
      checkedAt: _readString(map['checkedAt']),
      echoCount: _readInt(map['echoCount']),
      echoedByMe: _readBool(map['echoedByMe']),
    );
  }
}

class PublicHabitDetail {
  final PublicHabitSummary habit;
  final String day;
  final List<HallParticipant> todayParticipants;
  final List<String> myRecentCheckins;

  const PublicHabitDetail({
    required this.habit,
    required this.day,
    required this.todayParticipants,
    required this.myRecentCheckins,
  });

  factory PublicHabitDetail.fromJson(Object? raw) {
    final map = raw is Map<String, dynamic>
        ? raw
        : raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    final participants = map['todayParticipants'] is List
        ? (map['todayParticipants'] as List)
              .map(HallParticipant.fromJson)
              .toList()
        : const <HallParticipant>[];
    final recent = map['myRecentCheckins'] is List
        ? (map['myRecentCheckins'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    return PublicHabitDetail(
      habit: PublicHabitSummary.fromJson(map['habit']),
      day: _readString(map['day']),
      todayParticipants: participants,
      myRecentCheckins: recent,
    );
  }
}
