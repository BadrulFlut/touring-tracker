import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../data/models/touring.dart';

/// Token visual untuk layar map-first (design/map-first.html).
abstract final class Ink2 {
  static const ink = Color(0xFF111111);
  static const muted = Color(0xFF555555);
  static const soft = Color(0xFFF3F3F1);
  static const page = Color(0xFFECECEA);
  static const accent = Color(0xFFFF6A13);
  static const sos = Color(0xFFFF3B30);
  static const sosDeep = Color(0xFFB4231B);
  static const ok = Color(0xFF22C55E);
  static const warn = Color(0xFFF5B400);
  static const warnBg = Color(0xFFFFF4D6);
  static const warnInk = Color(0xFF8A6100);
}

/// Teks. Font variabel butuh sumbu `wght` diset eksplisit agar ketebalan berubah.
TextStyle ui2({double size = 15, FontWeight weight = FontWeight.w600, Color color = Ink2.ink, double? height}) =>
    TextStyle(
      fontFamily: 'Manrope',
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      color: color,
      height: height,
    );

/// Angka besar (jarak, waktu).
TextStyle num2({double size = 28, FontWeight weight = FontWeight.w600, Color color = Ink2.ink, double height = 1}) =>
    TextStyle(
      fontFamily: 'SpaceGrotesk',
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      letterSpacing: -size * 0.04,
      color: color,
      height: height,
    );

/// Panel kaca buram (CSS: backdrop-filter blur + background putih 72%).
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 999,
    this.padding = EdgeInsets.zero,
    this.dark = false,
    this.height,
    this.width,
    this.color,
  });

  /// Warna latar khusus (mis. merah peringatan); default kaca terang/gelap.
  final Color? color;
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool dark;
  final double? height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: ClipRRect(
        borderRadius: r,
        // .grouped: semua Glass di satu BackdropGroup berbagi satu tangkapan latar, jadi peta di
        // belakangnya cukup di-blur sekali per frame (bukan sekali per tombol/kartu).
        child: BackdropFilter.grouped(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            height: height,
            width: width,
            padding: padding,
            decoration: BoxDecoration(
              color: color ?? (dark ? const Color(0xD1111111) : const Color(0xB8FFFFFF)),
              borderRadius: r,
              border: dark ? null : Border.all(color: const Color(0xB3FFFFFF)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Tombol bulat kaca (menu, kompas, tutup).
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.size = 48,
  });
  final Widget icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Glass(
        width: size,
        height: size,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: Center(child: icon),
          ),
        ),
      ),
    );
  }
}

/// Kartu putih besar di atas peta.
class MapCard extends StatelessWidget {
  const MapCard({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(22, 22, 22, 18)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(34),
        boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 40, offset: Offset(0, 20))],
      ),
      child: child,
    );
  }
}

/// Lingkaran inisial/foto dengan ring putih.
class Avatar2 extends StatelessWidget {
  const Avatar2({
    super.key,
    required this.name,
    this.photoUrl,
    this.color = Ink2.ink,
    this.size = 32,
    this.ring = Colors.white,
  });
  final String name;
  final String? photoUrl;
  final Color color;
  final double size;
  final Color ring;

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.take(2).toString().toUpperCase();
    return (parts[0].characters.first + parts[1].characters.first).toUpperCase();
  }

  /// Foto Google datang kecil (s96); minta versi lebih besar agar tidak pecah.
  static String? sharpUrl(String? url, double size) {
    if (url == null || url.isEmpty) return null;
    final px = (size * 3).round().clamp(64, 400);
    if (url.contains('googleusercontent.com')) {
      return "${url.replaceFirst(RegExp(r'=s\d+(-c)?$'), '')}=s$px-c";
    }
    return url;
  }

  @override
  Widget build(BuildContext context) {
    final url = sharpUrl(photoUrl, size);
    final ringW = ring.a == 0 ? 0.0 : (size >= 40 ? 3.0 : 2.0);
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
        child: Padding(
          padding: EdgeInsets.all(ringW),
          child: ClipOval(
            child: ColoredBox(
              color: color,
              child: url == null
                  ? Center(child: _text(size - ringW * 2))
                  : Image.network(
                      url,
                      fit: BoxFit.cover,
                      width: size,
                      height: size,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => Center(child: _text(size - ringW * 2)),
                      frameBuilder: (_, child, frame, sync) => sync
                          ? child
                          : AnimatedOpacity(
                              opacity: frame == null ? 0 : 1,
                              duration: const Duration(milliseconds: 220),
                              child: child,
                            ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _text(double inner) => Text(
    initials(name),
    style: ui2(size: inner * 0.36, weight: FontWeight.w800, color: Colors.white, height: 1),
  );
}

/// Mengecil sedikit saat ditekan — umpan balik sentuh untuk tombol besar.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.96});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap != null && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 90 : 220),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Muncul dengan geser + pudar, bisa diberi jeda untuk efek berurutan.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, 24),
    this.duration = const Duration(milliseconds: 520),
  });
  final Widget child;
  final Duration delay;
  final Offset offset;
  final Duration duration;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration);
  late final _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      builder: (_, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(offset: widget.offset * (1 - _t.value), child: child),
      ),
      child: widget.child,
    );
  }
}

/// Ilustrasi keadaan kosong: ikon di lingkaran hitam, cincin berdenyut, titik mengorbit.
class EmptyIllustration extends StatefulWidget {
  const EmptyIllustration({super.key, required this.icon, this.size = 168, this.accent = Ink2.accent});
  final IconData icon;
  final double size;
  final Color accent;

  @override
  State<EmptyIllustration> createState() => _EmptyIllustrationState();
}

class _EmptyIllustrationState extends State<EmptyIllustration> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final t = _c.value;
          final pulse = (math.sin(t * math.pi * 4) + 1) / 2; // 0..1
          final float = math.sin(t * math.pi * 2) * 4;
          Offset orbit(double r, double phase) =>
              Offset(math.cos((t + phase) * math.pi * 2) * r, math.sin((t + phase) * math.pi * 2) * r);
          final o1 = orbit(s * 0.40, 0);
          final o2 = orbit(s * 0.30, 0.55);
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: s,
                height: s,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Ink2.soft.withValues(alpha: 0.9)),
              ),
              Container(
                width: s * (0.70 + 0.04 * pulse),
                height: s * (0.70 + 0.04 * pulse),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFDADAD5), width: 1.5),
                ),
              ),
              Transform.translate(offset: o1, child: _dot(10, widget.accent)),
              Transform.translate(offset: o2, child: _dot(7, Ink2.ink)),
              Transform.translate(
                offset: Offset(0, float),
                child: Container(
                  width: s * 0.42,
                  height: s * 0.42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Ink2.ink,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Icon(widget.icon, color: Colors.white, size: s * 0.2),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _dot(double d, Color c) => Container(
    width: d,
    height: d,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: c,
      border: Border.all(color: Colors.white, width: 2),
    ),
  );
}

/// Tumpukan avatar + sisa (+n).
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.items, this.max = 3, this.size = 32});
  final List<({String name, String? photoUrl, Color color})> items;
  final int max;
  final double size;

  @override
  Widget build(BuildContext context) {
    final shown = items.take(max).toList();
    final rest = items.length - shown.length;
    final overlap = size * 0.28;
    final count = shown.length + (rest > 0 ? 1 : 0);
    return SizedBox(
      height: size,
      width: count == 0 ? 0 : size + (count - 1) * (size - overlap),
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * (size - overlap),
              child: Avatar2(name: shown[i].name, photoUrl: shown[i].photoUrl, color: shown[i].color, size: size),
            ),
          if (rest > 0)
            Positioned(
              left: shown.length * (size - overlap),
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Ink2.ink,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Text(
                  '+$rest',
                  style: ui2(size: size * 0.34, weight: FontWeight.w800, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Warna per peran (konsisten di peta, kartu, dan daftar rombongan).
Color roleColor(RiderRole role) => switch (role) {
  RiderRole.roadCaptain => Ink2.accent,
  RiderRole.sweeper => const Color(0xFF0F766E),
  RiderRole.marshal => const Color(0xFF2F6BFF),
  RiderRole.member => const Color(0xFF8B5CF6),
};

const meColor = Ink2.ink;

String metersLabel(double m, {bool signed = false}) {
  final sign = !signed ? '' : (m > 0 ? '+' : (m < 0 ? '−' : ''));
  final a = m.abs();
  if (a < 1000) return '$sign${a.round()} m';
  return '$sign${(a / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

/// Logo Touring Tracker: jalan membentang ke pegunungan.
/// Bentuk yang sama dipakai untuk ikon launcher (tool/make_icon.py).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _LogoPainter()));
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    Offset p(double x, double y) => Offset(x * w, y * s.height);
    Path poly(List<Offset> pts) => Path()..addPolygon(pts, true);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(w * 0.23)), Paint()..color = Ink2.accent);
    // Pegunungan + salju.
    canvas.drawPath(
      poly([p(0.10, 0.56), p(0.30, 0.30), p(0.43, 0.44), p(0.60, 0.20), p(0.90, 0.56)]),
      Paint()..color = Ink2.ink,
    );
    canvas.drawPath(
      poly([p(0.60, 0.20), p(0.675, 0.29), p(0.635, 0.27), p(0.60, 0.30), p(0.565, 0.27), p(0.536, 0.29)]),
      Paint()..color = Colors.white,
    );
    // Jalan melebar ke depan + marka tengah.
    canvas.drawPath(poly([p(0.47, 0.56), p(0.53, 0.56), p(0.80, 0.92), p(0.20, 0.92)]), Paint()..color = Colors.white);
    for (final (y0, y1) in [(0.575, 0.625), (0.68, 0.75), (0.80, 0.88)]) {
      final w0 = 0.006 + 0.022 * (y0 - 0.56) / 0.36, w1 = 0.006 + 0.022 * (y1 - 0.56) / 0.36;
      canvas.drawPath(
        poly([p(0.5 - w0, y0), p(0.5 + w0, y0), p(0.5 + w1, y1), p(0.5 - w1, y1)]),
        Paint()..color = Ink2.accent,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
