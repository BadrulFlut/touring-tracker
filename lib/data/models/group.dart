import 'parse.dart';

class TouringGroup {
  const TouringGroup({
    required this.id,
    required this.name,
    required this.description,
    required this.visibility,
    required this.ownerId,
    required this.adminIds,
    required this.memberIds,
    required this.inviteCode,
    this.createdAt,
  });

  final String id;
  final String name;
  final String description;
  final String visibility;
  final String ownerId;
  final List<String> adminIds;
  final List<String> memberIds;
  final String inviteCode;
  final DateTime? createdAt;

  bool isAdmin(String? uid) => uid != null && adminIds.contains(uid);
  bool get isPublic => visibility == 'public';

  factory TouringGroup.fromMap(Map<String, Object?> m) => TouringGroup(
        id: m['id'] as String,
        name: (m['name'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        visibility: (m['visibility'] as String?) ?? 'private',
        ownerId: (m['ownerId'] as String?) ?? '',
        adminIds: asStringList(m['adminIds']),
        memberIds: asStringList(m['memberIds']),
        inviteCode: (m['inviteCode'] as String?) ?? '',
        createdAt: asDate(m['createdAt']),
      );
}
