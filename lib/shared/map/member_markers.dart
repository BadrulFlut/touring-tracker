import 'package:characters/characters.dart';

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Data satu anggota untuk digambar di peta.
class MemberMarker {
  const MemberMarker({
    required this.uid,
    required this.lat,
    required this.lng,
    required this.name,
    required this.color,
    this.photoUrl,
    this.heading,
    this.stale = false,
  });

  final String uid;
  final double lat;
  final double lng;
  final String name;
  final Color color;
  final String? photoUrl;

  /// Arah laju (derajat dari utara). Null = diam / tidak diketahui -> tanpa panah.
  final double? heading;
  final bool stale;
}

/// Anggota rombongan sebagai layer peta: avatar (foto/inisial, cincin warna peran)
/// + panah kecil di tepi avatar yang menunjuk arah laju. Menempel di koordinat,
/// berputar bersama peta, tetap tegak saat peta dimiringkan.
class MemberMarkers {
  MemberMarkers(this.map);
  final MapLibreMapController map;

  static const _source = 'members-src';
  static const _dirLayer = 'members-dir';
  static const _avatarLayer = 'members-avatar';

  final _images = <String>{};
  final _photos = <String, ui.Image?>{};
  bool _added = false;
  bool _busy = false;
  List<MemberMarker>? _pending;

  /// Aman dipanggil sering: panggilan yang menumpuk digabung jadi satu.
  Future<void> render(List<MemberMarker> items) async {
    if (_busy) {
      _pending = items;
      return;
    }
    _busy = true;
    try {
      await _render(items);
    } catch (e, st) {
      debugPrint('MemberMarkers.render gagal: $e\n$st');
    }
    try {
      while (_pending != null) {
        final next = _pending!;
        _pending = null;
        await _render(next);
      }
    } finally {
      _busy = false;
    }
  }

  /// Dipanggil saat style peta dimuat ulang (layer & gambar ikut hilang).
  void reset() {
    _added = false;
    _images.clear();
  }

  Future<void> _render(List<MemberMarker> items) async {
    final features = <Map<String, Object?>>[];
    for (final m in items) {
      final photo = m.photoUrl == null ? null : await _photo(m.photoUrl!);
      final color = m.stale ? const Color(0xFF9E9E9E) : m.color;
      final avatarKey = 'av-${m.uid}-${color.toARGB32()}-${photo != null}-${m.stale}';
      if (_images.add(avatarKey)) {
        await map.addImage(avatarKey, await _drawAvatar(m.name, color, photo, m.stale));
      }
      final dirKey = 'dir-${color.toARGB32()}';
      if (_images.add(dirKey)) await map.addImage(dirKey, await _drawDirection(color));
      features.add({
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [m.lng, m.lat],
        },
        'properties': {
          'avatar': avatarKey,
          'dir': dirKey,
          'name': m.name,
          'heading': m.heading ?? 0,
          'hasDir': m.heading != null && !m.stale,
        },
      });
    }
    final data = {'type': 'FeatureCollection', 'features': features};
    if (_added) {
      await map.setGeoJsonSource(_source, data);
      return;
    }
    _added = true;
    // Idempoten: bersihkan sisa layer/source lama (mis. render yang berpacu dengan load style).
    for (final layer in [_avatarLayer, _dirLayer]) {
      try {
        await map.removeLayer(layer);
      } catch (_) {}
    }
    try {
      await map.removeSource(_source);
    } catch (_) {}
    await map.addGeoJsonSource(_source, data);
    await map.addSymbolLayer(
      _source,
      _dirLayer,
      const SymbolLayerProperties(
        iconImage: [Expressions.get, 'dir'],
        iconRotate: [Expressions.get, 'heading'],
        iconRotationAlignment: 'map',
        iconPitchAlignment: 'viewport',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      filter: [
        '==',
        [Expressions.get, 'hasDir'],
        true,
      ],
    );
    await map.addSymbolLayer(
      _source,
      _avatarLayer,
      const SymbolLayerProperties(
        iconImage: [Expressions.get, 'avatar'],
        iconPitchAlignment: 'viewport',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        textField: [Expressions.get, 'name'],
        // Wajib font yang ada di style OpenFreeMap; font default (Open Sans) 404
        // dan membuat seluruh layer simbol gagal tampil.
        textFont: ['Noto Sans Bold'],
        textSize: 12,
        textOffset: [
          Expressions.literal,
          [0, 2.4],
        ],
        textColor: '#111111',
        textHaloColor: '#FFFFFF',
        textHaloWidth: 1.5,
        textAllowOverlap: true,
      ),
    );
  }

  Future<ui.Image?> _photo(String url) async {
    if (_photos.containsKey(url)) return _photos[url];
    _photos[url] = null; // jangan unduh berulang saat gagal / sedang jalan
    try {
      final data = await NetworkAssetBundle(Uri.parse(url)).load(url).timeout(const Duration(seconds: 6));
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 120);
      final frame = await codec.getNextFrame();
      return _photos[url] = frame.image;
    } catch (_) {
      return null;
    }
  }

  // Ukuran gambar (piksel perangkat). Avatar dan panah berbagi titik tengah.
  static const _canvas = 200.0;
  static const _ring = 60.0;

  static Future<Uint8List> _drawAvatar(String name, Color color, ui.Image? photo, bool stale) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const c = Offset(_canvas / 2, _canvas / 2);
    canvas.drawCircle(
      c + const Offset(0, 3),
      _ring,
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(c, _ring, Paint()..color = color); // cincin warna peran
    canvas.drawCircle(c, _ring - 7, Paint()..color = const Color(0xFFFFFFFF));
    const inner = _ring - 12;
    if (photo != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: inner)));
      canvas.drawImageRect(
        photo,
        Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
        Rect.fromCircle(center: c, radius: inner),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = stale ? const ColorFilter.mode(Color(0x99FFFFFF), BlendMode.srcATop) : null,
      );
      canvas.restore();
    } else {
      canvas.drawCircle(c, inner, Paint()..color = color);
      final tp = TextPainter(
        text: TextSpan(
          text: _initials(name),
          style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 40, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    return _png(recorder);
  }

  /// Segitiga di luar cincin avatar, menunjuk ke atas (utara) sebelum diputar.
  static Future<Uint8List> _drawDirection(Color color) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const cx = _canvas / 2;
    const cy = _canvas / 2;
    final path = Path()
      ..moveTo(cx, cy - _ring - 36)
      ..lineTo(cx + 26, cy - _ring + 4)
      ..lineTo(cx - 26, cy - _ring + 4)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(path, Paint()..color = color);
    return _png(recorder);
  }

  static Future<Uint8List> _png(ui.PictureRecorder recorder) async {
    final image = await recorder.endRecording().toImage(_canvas.toInt(), _canvas.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final second = parts.length > 1 ? parts[1].characters.first : '';
    return (first + second).toUpperCase();
  }
}
