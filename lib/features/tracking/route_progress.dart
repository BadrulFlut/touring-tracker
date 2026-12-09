import 'dart:math' as math;

import '../../data/models/route.dart';

/// Posisi user relatif terhadap rute: sisa jarak dan jarak menyimpang.
/// Perhitungan tampilan saja (pendekatan equirectangular, akurat untuk jarak pendek).
class RouteProgress {
  const RouteProgress({required this.remainingM, required this.offRouteM, required this.totalM});

  final double remainingM;
  final double offRouteM;
  final double totalM;

  /// Jarak yang sudah ditempuh di sepanjang rute (dipakai untuk urutan rombongan).
  double get alongM => totalM - remainingM;

  static const offRouteThresholdM = 80.0;
  bool get isOffRoute => offRouteM > offRouteThresholdM;

  String get remainingLabel =>
      remainingM < 1000 ? '${remainingM.round()} m' : '${(remainingM / 1000).toStringAsFixed(1)} km';

  static RouteProgress? compute(TouringRoute route, double lat, double lng) {
    if (route.length < 2) return null;
    const r = 6371000.0;
    final cosLat = math.cos(lat * math.pi / 180);
    // Proyeksi lokal (meter) dengan user di titik asal.
    double x(int i) => (route.lngAt(i) - lng) * math.pi / 180 * r * cosLat;
    double y(int i) => (route.latAt(i) - lat) * math.pi / 180 * r;

    var bestDist = double.infinity;
    var bestSeg = 0;
    var bestT = 0.0;
    final segLen = List<double>.filled(route.length - 1, 0);
    for (var i = 0; i < route.length - 1; i++) {
      final ax = x(i), ay = y(i), bx = x(i + 1), by = y(i + 1);
      final dx = bx - ax, dy = by - ay;
      final len2 = dx * dx + dy * dy;
      segLen[i] = math.sqrt(len2);
      final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
      final px = ax + t * dx, py = ay + t * dy;
      final d = math.sqrt(px * px + py * py);
      if (d < bestDist) {
        bestDist = d;
        bestSeg = i;
        bestT = t;
      }
    }
    var remaining = segLen[bestSeg] * (1 - bestT);
    for (var i = bestSeg + 1; i < segLen.length; i++) {
      remaining += segLen[i];
    }
    final total = segLen.fold<double>(0, (a, b) => a + b);
    return RouteProgress(remainingM: remaining, offRouteM: bestDist, totalM: total);
  }
}
