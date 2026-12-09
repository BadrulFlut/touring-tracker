import 'dart:math' as math;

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

  Future<void> render({TouringRoute? route, required List<Place> points}) async {
    await clear();
    if (route != null && route.length >= 2) {
      final geometry = [for (var i = 0; i < route.length; i++) LatLng(route.latAt(i), route.lngAt(i))];
      _lines.add(await map.addLine(LineOptions(
        geometry: geometry,
        lineColor: MapColors.routeCasing,
        lineWidth: 9,
        lineJoin: 'round',
      )));
      _lines.add(await map.addLine(LineOptions(
        geometry: geometry,
        lineColor: MapColors.route,
        lineWidth: 5.5,
        lineJoin: 'round',
      )));
    }
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      if (!p.hasCoordinate) continue;
      final isStart = i == 0;
      final isFinish = i == points.length - 1 && points.length > 1;
      final color = isStart ? MapColors.start : (isFinish ? MapColors.finish : MapColors.waypoint);
      final geometry = LatLng(p.lat!, p.lng!);
      _circles.add(await map.addCircle(CircleOptions(
        geometry: geometry,
        circleRadius: isStart || isFinish ? 10 : 7,
        circleColor: color,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
      )));
      _symbols.add(await map.addSymbol(SymbolOptions(
        geometry: geometry,
        textField: isStart ? 'Mulai: ${p.name}' : (isFinish ? 'Tujuan: ${p.name}' : p.name),
        textSize: 12,
        textOffset: const Offset(0, -1.8),
        textColor: '#111111',
        textHaloColor: '#FFFFFF',
        textHaloWidth: 1.5,
      )));
    }
  }

  Future<void> clear() async {
    if (_lines.isNotEmpty) await map.removeLines(_lines);
    if (_circles.isNotEmpty) await map.removeCircles(_circles);
    if (_symbols.isNotEmpty) await map.removeSymbols(_symbols);
    _lines.clear();
    _circles.clear();
    _symbols.clear();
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
    await map.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(
        southwest: LatLng(lats.reduce(math.min), lngs.reduce(math.min)),
        northeast: LatLng(lats.reduce(math.max), lngs.reduce(math.max)),
      ),
      left: 48,
      right: 48,
      top: topPadding,
      bottom: bottomPadding,
    ));
  }
}
