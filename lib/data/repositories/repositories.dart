import '../../core/native/native_bridge.dart';
import '../models/intercom.dart';
import '../models/app_user.dart';
import '../models/group.dart';
import '../models/live_position.dart';
import '../models/parse.dart';
import '../models/route.dart';
import '../models/sos.dart';
import '../models/touring.dart';

/// Repository tipis: hanya menerjemahkan panggilan native ke model Dart.

class AuthRepository {
  AuthRepository(this._native);
  final NativeBridge _native;

  Stream<AppUser?> authState() => _native.watch('auth.state', map: AppUser.fromRaw);
  Future<bool> isConfigured() async => await _native.call<bool>('auth.isConfigured') ?? false;
  Future<AppUser?> signInWithGoogle() async => AppUser.fromRaw(await _native.call('auth.signInWithGoogle'));
  Future<void> signOut() => _native.call('auth.signOut');
}

class GroupRepository {
  GroupRepository(this._native);
  final NativeBridge _native;

  Stream<List<TouringGroup>> myGroups() =>
      _native.watch('group.mine', map: (raw) => asMapList(raw).map(TouringGroup.fromMap).toList());

  Stream<TouringGroup?> group(String groupId) => _native.watch(
        'group.detail',
        args: {'groupId': groupId},
        map: (raw) => raw == null ? null : TouringGroup.fromMap(asMap(raw)),
      );

  Future<String> create({required String name, String description = '', String visibility = 'private'}) async =>
      (await _native.call<String>('group.create', {
        'name': name,
        'description': description,
        'visibility': visibility,
      }))!;

  Future<String> joinByCode(String code) async => (await _native.call<String>('group.joinByCode', {'code': code}))!;
  Future<void> leave(String groupId) => _native.call('group.leave', {'groupId': groupId});

  Future<List<AppUser>> members(String groupId) async {
    final raw = await _native.call<List<Object?>>('group.members', {'groupId': groupId});
    return (raw ?? const []).map(AppUser.fromRaw).whereType<AppUser>().toList();
  }
}

class TouringRepository {
  TouringRepository(this._native);
  final NativeBridge _native;

  List<Touring> _list(Object? raw) => asMapList(raw).map(Touring.fromMap).toList();

  Stream<List<Touring>> byGroup(String groupId) =>
      _native.watch('touring.byGroup', args: {'groupId': groupId}, map: _list);

  Stream<List<Touring>> mine() => _native.watch('touring.mine', map: _list);

  /// Riwayat (selesai/batal), sekali ambil per halaman. Tanpa [groupId] = touring yang saya ikuti.
  Future<List<Touring>> history({String? groupId, DateTime? before}) async =>
      _list(await _native.call<Object?>('touring.history', {
        'groupId': groupId,
        'before': before?.millisecondsSinceEpoch,
      }));

  Stream<List<Touring>> discover({String? province, String? city}) =>
      _native.watch('touring.discover', args: {'province': province, 'city': city}, map: _list);

  Stream<Touring?> touring(String touringId) => _native.watch(
        'touring.detail',
        args: {'touringId': touringId},
        map: (raw) => raw == null ? null : Touring.fromMap(asMap(raw)),
      );

  Future<String> create({
    required String groupId,
    required String name,
    String description = '',
    DateTime? startAt,
    Place? meetingPoint,
    Place? destination,
    String? province,
    String? city,
    int? capacity,
    String visibility = 'group',
  }) async =>
      (await _native.call<String>('touring.create', {
        'groupId': groupId,
        'name': name,
        'description': description,
        'startAt': startAt?.millisecondsSinceEpoch,
        'meetingPoint': meetingPoint?.toMap(),
        'destination': destination?.toMap(),
        'province': province,
        'city': city,
        'capacity': capacity,
        'visibility': visibility,
      }))!;

  Future<void> updatePoints(String touringId, {Place? meetingPoint, Place? destination}) =>
      _native.call('touring.update', {
        'touringId': touringId,
        if (meetingPoint != null) 'meetingPoint': meetingPoint.toMap(),
        if (destination != null) 'destination': destination.toMap(),
      });

  Future<void> setStatus(String touringId, TouringStatus status) =>
      _native.call('touring.setStatus', {'touringId': touringId, 'status': status.name});

  Future<void> join(String touringId) => _native.call('touring.join', {'touringId': touringId});
  Future<void> leave(String touringId) => _native.call('touring.leave', {'touringId': touringId});

  Future<void> setRole(String touringId, String uid, RiderRole role) =>
      _native.call('touring.setRole', {'touringId': touringId, 'uid': uid, 'role': role.value});
}

class TrackingPermissionStatus {
  const TrackingPermissionStatus({
    required this.location,
    required this.notification,
    required this.batteryOptimizationIgnored,
    required this.manufacturer,
  });

  final bool location;
  final bool notification;
  final bool batteryOptimizationIgnored;
  final String manufacturer;

  factory TrackingPermissionStatus.fromRaw(Object? raw) {
    final m = asMap(raw);
    return TrackingPermissionStatus(
      location: m['location'] == true,
      notification: m['notification'] == true,
      batteryOptimizationIgnored: m['batteryOptimizationIgnored'] == true,
      manufacturer: (m['manufacturer'] as String?) ?? '',
    );
  }
}

class TrackingRepository {
  TrackingRepository(this._native);
  final NativeBridge _native;

  /// touringId yang sedang dibagikan lokasinya oleh perangkat ini, atau null.
  Stream<String?> activeTouring() => _native.watch('tracking.state', map: (raw) => raw as String?);

  Stream<List<LivePosition>> live(String touringId) => _native.watch(
        'tracking.live',
        args: {'touringId': touringId},
        map: (raw) => (raw is List ? raw : const []).map(LivePosition.fromRaw).whereType<LivePosition>().toList(),
      );

  /// Posisi & arah perangkat ini untuk mode navigasi. Native aktif hanya selama didengarkan.
  Stream<DeviceHeading> deviceHeading() =>
      _native.watch('tracking.device', map: DeviceHeading.fromRaw).where((h) => h != null).cast<DeviceHeading>();

  Future<TrackingPermissionStatus> permissionStatus() async =>
      TrackingPermissionStatus.fromRaw(await _native.call('tracking.permissionStatus'));

  Future<TrackingPermissionStatus> requestPermissions() async =>
      TrackingPermissionStatus.fromRaw(await _native.call('tracking.requestPermissions'));

  Future<void> openBatterySettings() => _native.call('tracking.openBatterySettings');
  Future<void> start(String touringId) => _native.call('tracking.start', {'touringId': touringId});
  Future<void> stop() => _native.call('tracking.stop');
}

class RouteRepository {
  RouteRepository(this._native);
  final NativeBridge _native;

  Stream<TouringRoute?> route(String touringId) =>
      _native.watch('route.current', args: {'touringId': touringId}, map: TouringRoute.fromRaw);

  /// Hitung rute (Valhalla, motor, hindari tol) lalu simpan untuk semua anggota.
  Future<RouteSummary?> compute(String touringId) async =>
      RouteSummary.fromRaw(await _native.call('route.compute', {'touringId': touringId}));

  Future<void> setWaypoints(String touringId, List<Place> waypoints) =>
      _native.call('route.setWaypoints', {
        'touringId': touringId,
        'waypoints': waypoints.map((w) => w.toMap()).toList(),
      });

  Future<List<PlaceResult>> searchPlace(String query, {double? lat, double? lng}) async {
    final raw = await _native.call<List<Object?>>('route.searchPlace', {'query': query, 'lat': lat, 'lng': lng});
    return (raw ?? const []).map(PlaceResult.fromRaw).whereType<PlaceResult>().toList();
  }
}

class SosRepository {
  SosRepository(this._native);
  final NativeBridge _native;

  Stream<List<SosAlert>> active(String touringId) => _native.watch(
        'sos.active',
        args: {'touringId': touringId},
        map: (raw) => asMapList(raw).map(SosAlert.fromMap).toList(),
      );

  /// Kirim SOS dengan lokasi terkini; notifikasi dikirim Cloud Function ke penerima touring.
  Future<String> send(String touringId, SosType type, {String? note}) async =>
      (await _native.call<String>('sos.send', {'touringId': touringId, 'type': type.value, 'note': note}))!;

  Future<void> resolve(String touringId, String sosId) =>
      _native.call('sos.resolve', {'touringId': touringId, 'sosId': sosId});

  Future<void> setTargets(String touringId, SosTargetMode mode, {List<String> uids = const []}) =>
      _native.call('sos.setTargets', {'touringId': touringId, 'mode': mode.value, 'uids': uids});
}

/// Notifikasi yang ditekan (saat cold start maupun app berjalan).
class PushRepository {
  PushRepository(this._native);
  final NativeBridge _native;

  Stream<Map<String, Object?>> opened() => _native.watch('push.opened', map: asMap);

  Future<Map<String, Object?>?> takeLaunchPayload() async {
    final raw = await _native.call<Object?>('push.takeLaunchPayload');
    return raw == null ? null : asMap(raw);
  }
}


/// Interkom offline (POC): voice note antar-HP terdekat tanpa internet.
class IntercomRepository {
  IntercomRepository(this._native);
  final NativeBridge _native;

  Stream<IntercomState> state() => _native.watch('intercom.state', map: IntercomState.fromRaw);
  Future<bool> granted() async => await _native.call<bool>('intercom.permissionGranted') ?? false;
  Future<bool> requestPermissions() async => await _native.call<bool>('intercom.requestPermissions') ?? false;
  Future<void> start(String touringId) => _native.call('intercom.start', {'touringId': touringId});
  Future<void> stop() => _native.call('intercom.stop');
  Future<void> startTalk() => _native.call('intercom.startTalk');

  /// Kirim; hasilnya jumlah HP yang menerima langsung.
  Future<int> stopTalk() async => await _native.call<int>('intercom.stopTalk') ?? 0;
  Future<void> cancelTalk() => _native.call('intercom.cancelTalk');
}
