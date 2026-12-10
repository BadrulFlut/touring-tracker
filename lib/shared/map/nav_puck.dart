import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Penanda posisi sendiri di mode navigasi, digambar SEBAGAI BAGIAN PETA
/// (GeoJSON source + symbol layer), jadi menempel di koordinat asli, ikut miring
/// (pitch) dan berputar bersama peta, termasuk saat peta digeser jari.
class NavPuck {
  NavPuck(this.map);
  final MapLibreMapController map;

  static const _image = 'nav-puck';
  static const _source = 'nav-puck-src';
  static const _layer = 'nav-puck-layer';
  bool _added = false;

  Future<void> update({required double lat, required double lng, required double bearing}) async {
    final data = {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [lng, lat],
          },
          'properties': {'bearing': bearing},
        },
      ],
    };
    if (_added) {
      await map.setGeoJsonSource(_source, data);
      return;
    }
    _added = true;
    await map.addImage(_image, await _drawArrow());
    await map.addGeoJsonSource(_source, data);
    await map.addSymbolLayer(
      _source,
      _layer,
      const SymbolLayerProperties(
        iconImage: _image,
        iconSize: 1.0,
        iconRotate: [Expressions.get, 'bearing'],
        iconRotationAlignment: 'map', // arah relatif utara peta, bukan layar
        iconPitchAlignment: 'viewport', // tetap tegak & besar walau peta dimiringkan
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
    );
  }

  Future<void> remove() async {
    if (!_added) return;
    _added = false;
    try {
      await map.removeLayer(_layer);
      await map.removeSource(_source);
    } catch (_) {
      // Style mungkin sudah diganti/dibuang; tidak masalah.
    }
  }

  /// Lingkaran putih + panah biru (piksel perangkat, ~60dp di layar 3x).
  static Future<Uint8List> _drawArrow() async {
    const size = 180.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(1.5);
    const c = Offset(60, 60); // koordinat gambar dasar 120x120
    canvas.drawCircle(
      c + const Offset(0, 3),
      46,
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(c, 46, Paint()..color = const Color(0xFFFFFFFF));
    final arrow = Path()
      ..moveTo(c.dx, c.dy - 32)
      ..lineTo(c.dx + 24, c.dy + 26)
      ..lineTo(c.dx, c.dy + 14)
      ..lineTo(c.dx - 24, c.dy + 26)
      ..close();
    canvas.drawPath(arrow, Paint()..color = const Color(0xFF1E88E5));
    final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
    // Gambar dasar 120x120 diskalakan 1.5x ke kanvas 180x180.
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }
}
