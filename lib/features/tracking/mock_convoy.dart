import 'dart:async';
import 'dart:math' as math;

import '../../data/models/live_position.dart';
import '../../data/models/route.dart';
import '../../data/models/touring.dart';

/// Rider simulasi untuk mencoba tampilan rombongan tanpa HP lain (khusus debug).
class MockRider {
  const MockRider(this.uid, this.name, this.role, this.offsetM, this.wobblePeriodS);
  final String uid;
  final String name;
  final RiderRole role;

  /// Jarak relatif terhadap posisi saya di sepanjang rute (+ di depan, - di belakang).
  final double offsetM;
  final double wobblePeriodS;
}

class MockFrame {
  const MockFrame({required this.me, required this.riders});
  final DeviceHeading me;
  final List<LivePosition> riders;
}

/// Menjalankan rombongan di sepanjang rute secara realtime (~40 km/jam).
/// Tidak menulis apa pun ke database.
class MockConvoy {
  MockConvoy(this.route) {
    _cum = List<double>.filled(route.length, 0);
    for (var i = 1; i < route.length; i++) {
      _cum[i] = _cum[i - 1] + _dist(route.latAt(i - 1), route.lngAt(i - 1), route.latAt(i), route.lngAt(i));
    }
  }

  final TouringRoute route;
  late final List<double> _cum;

  static const riders = [
    MockRider('mock-raka', 'Raka Pratama', RiderRole.roadCaptain, 180, 23),
    MockRider('mock-dimas', 'Dimas', RiderRole.marshal, -70, 17),
    MockRider('mock-sari', 'Sari Wulandari', RiderRole.member, -150, 29),
    MockRider('mock-yoga', 'Yoga', RiderRole.sweeper, -330, 19),
  ];

  static const _tick = Duration(milliseconds: 500);
  static const _speedMs = 11.1; // ~40 km/jam

  final _frames = StreamController<MockFrame>.broadcast();
  Timer? _timer;
  double _selfD = 400; // mulai sedikit setelah titik kumpul agar Sweeper juga di rute
  double _t = 0;

  Stream<MockFrame> get frames => _frames.stream;
  Stream<DeviceHeading> get me => frames.map((f) => f.me);
  MockFrame? last;

  double get total => _cum.last;

  void start() {
    _emit();
    _timer = Timer.periodic(_tick, (_) {
      _t += _tick.inMilliseconds / 1000;
      _selfD = math.min(total, _selfD + _speedMs * _tick.inMilliseconds / 1000);
      _emit();
    });
  }

  void dispose() {
    _timer?.cancel();
    _frames.close();
  }

  void _emit() {
    final self = _pointAt(_selfD);
    final now = DateTime.now();
    final frame = MockFrame(
      me: DeviceHeading(lat: self.$1, lng: self.$2, bearing: self.$3, fromCompass: false, speed: _speedMs),
      riders: [
        for (final r in riders)
          () {
            // Jarak antar rider sedikit melar-menyusut seperti rombongan sungguhan.
            final d = (_selfD + r.offsetM + 25 * math.sin(2 * math.pi * _t / r.wobblePeriodS)).clamp(0.0, total);
            final p = _pointAt(d);
            return LivePosition(
              uid: r.uid,
              lat: p.$1,
              lng: p.$2,
              updatedAt: now,
              speed: _speedMs,
              heading: p.$3,
              battery: 70,
              moving: d < total,
            );
          }(),
      ],
    );
    last = frame;
    if (!_frames.isClosed) _frames.add(frame);
  }

  /// (lat, lng, bearing) pada jarak [d] meter dari awal rute.
  (double, double, double) _pointAt(double d) {
    var lo = 0;
    var hi = _cum.length - 1;
    while (lo < hi - 1) {
      final mid = (lo + hi) >> 1;
      if (_cum[mid] <= d) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final seg = _cum[hi] - _cum[lo];
    final f = seg <= 0 ? 0.0 : ((d - _cum[lo]) / seg).clamp(0.0, 1.0);
    final lat1 = route.latAt(lo), lng1 = route.lngAt(lo), lat2 = route.latAt(hi), lng2 = route.lngAt(hi);
    return (lat1 + (lat2 - lat1) * f, lng1 + (lng2 - lng1) * f, _bearing(lat1, lng1, lat2, lng2));
  }

  static double _rad(double d) => d * math.pi / 180;

  static double _dist(double lat1, double lng1, double lat2, double lng2) {
    final dLat = _rad(lat2 - lat1), dLng = _rad(lng2 - lng1);
    final a =
        math.pow(math.sin(dLat / 2), 2) + math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
    return 6371000 * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _bearing(double lat1, double lng1, double lat2, double lng2) {
    final y = math.sin(_rad(lng2 - lng1)) * math.cos(_rad(lat2));
    final x =
        math.cos(_rad(lat1)) * math.sin(_rad(lat2)) -
        math.sin(_rad(lat1)) * math.cos(_rad(lat2)) * math.cos(_rad(lng2 - lng1));
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }
}
