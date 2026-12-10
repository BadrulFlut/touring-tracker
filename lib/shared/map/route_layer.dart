import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../data/models/route.dart';
import '../../data/models/touring.dart';
import 'map_style.dart';

/// Menggambar garis rute + penanda titik kumpul, singgah, dan tujuan pada peta.
/// Satu instance per peta; panggil [render] setiap data berubah.
class RouteLayer {
  RouteLayer(this.map);
  final MapLibreMapController map;

  final _lines = <Line>[];
  final _circles = <Circle>[];
  final _symbols = <Symbol>[];

  Future<void> _queue = Future.value();
  int _gen = 0;
  bool _disposed = false;

  /// Peta sudah ditutup: abaikan render berikutnya.
  void dispose() => _disposed = true;

  /// Render dijalankan berurutan; kalau ada beberapa permintaan beruntun (mis. snapshot Firestore
  /// lokal lalu server), hanya yang terakhir yang digambar. Tanpa ini dua render bisa saling
  /// menghapus/menambah anotasi yang sama di tengah jalan.
  Future<void> render({TouringRoute? route, required List<Place> points}) {
    final gen = ++_gen;
    return _queue = _queue.then((_) async {
      if (_disposed || gen != _gen) return;
      try {
        await _render(route: route, points: points, gen: gen);
      } catch (e) {
        // Peta ditutup/di-reload di tengah render — bukan kesalahan fatal.
        debugPrint('RouteLayer.render dilewati: $e');
      }
    });
  }

  Future<void> _render({TouringRoute? route, required List<Place> points, required int gen}) async {
    bool stale() => _disposed || gen != _gen;
    await clear();
    if (stale()) return;
    if (route != null && route.length >= 2) {
      final geometry = [for (var i = 0; i < route.length; i++) LatLng(route.latAt(i), route.lngAt(i))];
      _lines.add(
        await map.addLine(
          LineOptions(geometry: geometry, lineColor: MapColors.routeCasing, lineWidth: 9, lineJoin: 'round'),
        ),
      );
      if (stale()) return;
      _lines.add(
        await map.addLine(
          LineOptions(geometry: geometry, lineColor: MapColors.route, lineWidth: 5.5, lineJoin: 'round'),
        ),
      );
    }
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      if (stale()) return;
      if (!p.hasCoordinate) continue;
      final isStart = i == 0;
      final isFinish = i == points.length - 1 && points.length > 1;
      final color = isStart ? MapColors.start : (isFinish ? MapColors.finish : MapColors.waypoint);
      final geometry = LatLng(p.lat!, p.lng!);
      _circles.add(
        await map.addCircle(
          CircleOptions(
            geometry: geometry,
            circleRadius: isStart || isFinish ? 10 : 7,
            circleColor: color,
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
        ),
      );
      _symbols.add(
        await map.addSymbol(
          SymbolOptions(
            geometry: geometry,
            textField: isStart ? 'Mulai: ${p.name}' : (isFinish ? 'Tujuan: ${p.name}' : p.name),
            textSize: 12,
            textOffset: const Offset(0, -1.8),
            textColor: '#111111',
            textHaloColor: '#FFFFFF',
            textHaloWidth: 1.5,
          ),
        ),
      );
    }
  }

  Future<void> clear() async {
    // Kosongkan daftar dulu supaya panggilan lain tidak menghapus anotasi yang sama dua kali.
    final lines = [..._lines], circles = [..._circles], symbols = [..._symbols];
    _lines.clear();
    _circles.clear();
    _symbols.clear();
    if (_disposed) return;
    if (lines.isNotEmpty) await map.removeLines(lines);
    if (circles.isNotEmpty) await map.removeCircles(circles);
    if (symbols.isNotEmpty) await map.removeSymbols(symbols);
  }

  /// Arahkan kamera agar seluruh rute/titik terlihat.
  static Future<void> fit(
    MapLibreMapController map, {
    TouringRoute? route,
    required List<Place> points,
    double bottomPadding = 80,
    double topPadding = 80,
  }) async {
    final lats = <double>[];
    final lngs = <double>[];
    if (route != null) {
      for (var i = 0; i < route.length; i++) {
        lats.add(route.latAt(i));
        lngs.add(route.lngAt(i));
      }
    }
    for (final p in points.where((p) => p.hasCoordinate)) {
      lats.add(p.lat!);
      lngs.add(p.lng!);
    }
    if (lats.isEmpty) return;
    if (lats.length == 1) {
      await map.animateCamera(CameraUpdate.newLatLngZoom(LatLng(lats.first, lngs.first), 14));
      return;
    }
    await map.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(lats.reduce(math.min), lngs.reduce(math.min)),
          northeast: LatLng(lats.reduce(math.max), lngs.reduce(math.max)),
        ),
        left: 48,
        right: 48,
        top: topPadding,
        bottom: bottomPadding,
      ),
    );
  }
}
