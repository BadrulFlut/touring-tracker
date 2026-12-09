import 'parse.dart';

/// Posisi terakhir satu anggota dari RTDB /live/{touringId}/{uid}.
class LivePosition {
  const LivePosition({
    required this.uid,
    required this.lat,
    required this.lng,
    required this.updatedAt,
    this.speed,
    this.heading,
    this.accuracy,
    this.battery,
    this.moving = false,
  });

  final String uid;
  final double lat;
  final double lng;
  final DateTime updatedAt;
  final double? speed;
  final double? heading;
  final double? accuracy;
  final int? battery;
  final bool moving;

  static const staleAfter = Duration(minutes: 2);

  Duration get age => DateTime.now().difference(updatedAt);
  bool get isStale => age > staleAfter;
  double? get speedKmh => speed == null ? null : speed! * 3.6;

  static LivePosition? fromRaw(Object? raw) {
    final m = asMap(raw);
    final lat = asDouble(m['lat']);
    final lng = asDouble(m['lng']);
    final uid = m['uid'] as String?;
    if (lat == null || lng == null || uid == null) return null;
    return LivePosition(
      uid: uid,
      lat: lat,
      lng: lng,
      updatedAt: asDate(m['ts']) ?? asDate(m['clientTs']) ?? DateTime.now(),
      speed: asDouble(m['speed']),
      heading: asDouble(m['heading']),
      accuracy: asDouble(m['accuracy']),
      battery: asInt(m['battery']),
      moving: m['moving'] == true,
    );
  }
}

/// Posisi + arah perangkat sendiri untuk kamera navigasi (dari native, ~1 detik / kompas).
class DeviceHeading {
  const DeviceHeading({required this.lat, required this.lng, required this.bearing, required this.fromCompass, this.speed});

  final double lat;
  final double lng;
  final double bearing;
  final bool fromCompass;
  final double? speed;

  static DeviceHeading? fromRaw(Object? raw) {
    final m = asMap(raw);
    final lat = asDouble(m['lat']);
    final lng = asDouble(m['lng']);
    if (lat == null || lng == null) return null;
    return DeviceHeading(
      lat: lat,
      lng: lng,
      bearing: asDouble(m['bearing']) ?? 0,
      fromCompass: m['source'] != 'gps',
      speed: asDouble(m['speed']),
    );
  }
}
