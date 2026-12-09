import 'parse.dart';
import 'sos.dart';

enum TouringStatus {
  draft('Draft'),
  open('Open'),
  full('Penuh'),
  ready('Siap'),
  ongoing('Berlangsung'),
  completed('Selesai'),
  cancelled('Dibatalkan');

  const TouringStatus(this.label);
  final String label;

  static TouringStatus parse(Object? raw) =>
      values.firstWhere((s) => s.name == raw, orElse: () => TouringStatus.draft);

  /// Harus sama dengan TouringStatus.kt (native tetap memvalidasi).
  List<TouringStatus> get nextOptions => switch (this) {
        draft => [open, cancelled],
        open => [ready, full, draft, cancelled],
        full => [open, ready, cancelled],
        ready => [ongoing, open, cancelled],
        ongoing => [completed],
        completed || cancelled => const [],
      };
}

enum RiderRole {
  roadCaptain('road_captain', 'Road Captain'),
  sweeper('sweeper', 'Sweeper'),
  marshal('marshal', 'Marshal'),
  member('member', 'Member');

  const RiderRole(this.value, this.label);
  final String value;
  final String label;

  static RiderRole parse(Object? raw) =>
      values.firstWhere((r) => r.value == raw, orElse: () => RiderRole.member);
}

class Place {
  const Place({required this.name, this.lat, this.lng});

  final String name;
  final double? lat;
  final double? lng;

  bool get hasCoordinate => lat != null && lng != null;

  Map<String, Object?> toMap() => {'name': name, 'lat': lat, 'lng': lng};

  static Place? fromRaw(Object? raw) {
    final m = asMap(raw);
    final name = m['name'] as String?;
    if (name == null) return null;
    return Place(name: name, lat: asDouble(m['lat']), lng: asDouble(m['lng']));
  }
}

class RouteSummary {
  const RouteSummary({
    required this.distanceM,
    required this.durationS,
    required this.warnings,
    this.computedAt,
  });

  final double distanceM;
  final double durationS;
  final List<String> warnings;
  final DateTime? computedAt;

  String get distanceLabel =>
      distanceM < 1000 ? '${distanceM.round()} m' : '${(distanceM / 1000).toStringAsFixed(1)} km';

  String get durationLabel {
    final d = Duration(seconds: durationS.round());
    return d.inHours > 0 ? '${d.inHours} j ${d.inMinutes % 60} mnt' : '${d.inMinutes} mnt';
  }

  static RouteSummary? fromRaw(Object? raw) {
    final m = asMap(raw);
    final distance = asDouble(m['distanceM']);
    if (distance == null) return null;
    return RouteSummary(
      distanceM: distance,
      durationS: asDouble(m['durationS']) ?? 0,
      warnings: asStringList(m['warnings']),
      computedAt: asDate(m['computedAt']),
    );
  }
}

class Touring {
  const Touring({
    required this.id,
    required this.groupId,
    required this.groupName,
    required this.name,
    required this.description,
    required this.status,
    required this.visibility,
    required this.adminIds,
    required this.participantIds,
    required this.roles,
    this.startAt,
    this.meetingPoint,
    this.destination,
    this.province,
    this.city,
    this.capacity,
    this.waypoints = const [],
    this.routeSummary,
    this.routeStale = false,
    this.sosTargets = const SosTargets(),
  });

  final String id;
  final String groupId;
  final String groupName;
  final String name;
  final String description;
  final TouringStatus status;
  final String visibility;
  final List<String> adminIds;
  final List<String> participantIds;
  final Map<String, RiderRole> roles;
  final DateTime? startAt;
  final Place? meetingPoint;
  final Place? destination;
  final String? province;
  final String? city;
  final int? capacity;
  final List<Place> waypoints;
  final RouteSummary? routeSummary;
  final bool routeStale;
  final SosTargets sosTargets;

  bool get hasRoute => routeSummary != null;
  bool get canPlanRoute => (meetingPoint?.hasCoordinate ?? false) && (destination?.hasCoordinate ?? false);

  bool isAdmin(String? uid) => uid != null && adminIds.contains(uid);
  bool isParticipant(String? uid) => uid != null && participantIds.contains(uid);
  RiderRole roleOf(String uid) => roles[uid] ?? RiderRole.member;
  bool get canJoin => status == TouringStatus.open || status == TouringStatus.ready;
  String get region => [city, province].whereType<String>().join(', ');

  factory Touring.fromMap(Map<String, Object?> m) => Touring(
        id: m['id'] as String,
        groupId: (m['groupId'] as String?) ?? '',
        groupName: (m['groupName'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        status: TouringStatus.parse(m['status']),
        visibility: (m['visibility'] as String?) ?? 'group',
        adminIds: asStringList(m['adminIds']),
        participantIds: asStringList(m['participantIds']),
        roles: asMap(m['roles']).map((k, v) => MapEntry(k, RiderRole.parse(v))),
        startAt: asDate(m['startAt']),
        meetingPoint: Place.fromRaw(m['meetingPoint']),
        destination: Place.fromRaw(m['destination']),
        province: m['province'] as String?,
        city: m['city'] as String?,
        capacity: asInt(m['capacity']),
        waypoints: (m['waypoints'] is List ? m['waypoints'] as List : const [])
            .map(Place.fromRaw)
            .whereType<Place>()
            .toList(),
        routeSummary: RouteSummary.fromRaw(m['routeSummary']),
        routeStale: m['routeStale'] == true,
        sosTargets: SosTargets.fromRaw(m['sosTargets']),
      );
}
