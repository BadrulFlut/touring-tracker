import '../../data/models/app_user.dart';
import '../../data/models/live_position.dart';
import '../../data/models/route.dart';
import '../../data/models/touring.dart';
import 'mock_convoy.dart';
import 'route_progress.dart';

/// Satu rider dalam urutan rombongan.
class ConvoyEntry {
  const ConvoyEntry({
    required this.position,
    required this.name,
    required this.photoUrl,
    required this.role,
    required this.isMe,
    required this.alongM,
    required this.deltaM,
    required this.lagging,
  });

  final LivePosition position;
  final String name;
  final String? photoUrl;
  final RiderRole role;
  final bool isMe;

  /// Jarak tempuh di rute; null bila rute belum ada.
  final double? alongM;

  /// Selisih terhadap saya (+ di depan, − di belakang); null bila tidak bisa dihitung.
  final double? deltaM;

  /// Tertinggal dari rombongan (di belakang sweeper) atau sinyal hilang.
  final bool lagging;

  String get uid => position.uid;
  bool get stale => position.isStale;
}

/// Ringkasan rombongan: urutan dari terdepan ke paling belakang.
class Convoy {
  const Convoy({required this.entries, required this.total});

  final List<ConvoyEntry> entries;

  /// Jumlah peserta touring (termasuk yang belum berbagi lokasi).
  final int total;

  /// Batas tertinggal di belakang sweeper / rider terakhir.
  static const lagThresholdM = 700.0;

  int get together => entries.where((e) => !e.lagging).length;
  List<ConvoyEntry> get lagging => entries.where((e) => e.lagging).toList();
  ConvoyEntry? get me => entries.where((e) => e.isMe).firstOrNull;
  ConvoyEntry? get leader => entries.where((e) => !e.lagging).firstOrNull;
  ConvoyEntry? get sweeper => entries.where((e) => e.role == RiderRole.sweeper).firstOrNull;
  bool get allTogether => lagging.isEmpty && entries.length >= total;

  static Convoy build({
    required Touring? touring,
    required TouringRoute? route,
    required List<LivePosition> positions,
    required Map<String, AppUser> users,
    required String? myUid,
  }) {
    final mockNames = {for (final r in MockConvoy.riders) r.uid: r};
    double? along(LivePosition p) => route == null ? null : RouteProgress.compute(route, p.lat, p.lng)?.alongM;

    final raw = [
      for (final p in positions)
        (
          p: p,
          along: along(p),
          role: mockNames[p.uid]?.role ?? touring?.roleOf(p.uid) ?? RiderRole.member,
        ),
    ]..sort((a, b) => (b.along ?? -1).compareTo(a.along ?? -1));

    final myAlong = raw.where((r) => r.p.uid == myUid).firstOrNull?.along;
    final sweeperAlong = raw.where((r) => r.role == RiderRole.sweeper && !r.p.isStale).firstOrNull?.along;

    // Tanpa sweeper: rider dianggap tertinggal bila celah ke rider di depannya terlalu jauh.
    final lagged = <String>{};
    if (sweeperAlong != null) {
      for (final r in raw) {
        if (r.along != null && r.along! < sweeperAlong - lagThresholdM) lagged.add(r.p.uid);
      }
    } else {
      for (var i = 1; i < raw.length; i++) {
        final prev = raw[i - 1].along, cur = raw[i].along;
        if (prev != null && cur != null && prev - cur > lagThresholdM * 1.5) {
          for (final r in raw.skip(i)) {
            lagged.add(r.p.uid);
          }
          break;
        }
      }
    }

    final entries = [
      for (final r in raw)
        ConvoyEntry(
          position: r.p,
          name: users[r.p.uid]?.name ?? mockNames[r.p.uid]?.name ?? 'Rider',
          photoUrl: users[r.p.uid]?.photoUrl,
          role: r.role,
          isMe: r.p.uid == myUid,
          alongM: r.along,
          deltaM: (r.along == null || myAlong == null) ? null : r.along! - myAlong,
          lagging: r.p.uid != myUid && (lagged.contains(r.p.uid) || r.p.isStale),
        ),
    ];
    final mockCount = positions.where((p) => p.uid.startsWith('mock-')).length;
    return Convoy(entries: entries, total: (touring?.participantIds.length ?? entries.length) + mockCount);
  }
}
