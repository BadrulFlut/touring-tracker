import 'parse.dart';

class AppUser {
  const AppUser({required this.uid, this.displayName, this.email, this.photoUrl});

  final String uid;
  final String? displayName;
  final String? email;
  final String? photoUrl;

  String get name => displayName ?? email ?? 'Rider';

  static AppUser? fromRaw(Object? raw) {
    final m = asMap(raw);
    final uid = (m['uid'] ?? m['id']) as String?;
    if (uid == null) return null;
    return AppUser(
      uid: uid,
      displayName: m['displayName'] as String?,
      email: m['email'] as String?,
      photoUrl: m['photoUrl'] as String?,
    );
  }
}
