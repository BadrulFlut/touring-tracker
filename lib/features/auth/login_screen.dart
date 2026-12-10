import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/ui/map_ui.dart';

/// Onboarding + login dalam satu layar: foto penuh yang berganti seperti story,
/// zoom pelan (Ken Burns), gradasi gelap-oranye, dan tombol masuk yang selalu terlihat.
/// Foto: Unsplash (lisensi Unsplash, bebas dipakai) — lihat assets/images/onboarding/CREDITS.md.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _Slide {
  const _Slide(this.image, this.kicker, this.title, this.body, this.focus);
  final String image;
  final String kicker;
  final String title;
  final String body;

  /// Titik fokus foto saat di-crop.
  final Alignment focus;
}

const _slides = [
  _Slide(
    'assets/images/onboarding/ob2.webp',
    'Rombongan live',
    'Touring bareng,\nsatu peta.',
    'Lihat seluruh rombongan bergerak langsung — dari road captain sampai sweeper.',
    Alignment(0, 0.2),
  ),
  _Slide(
    'assets/images/onboarding/ob4.webp',
    'Posisi di rute',
    'Tahu siapa yang\ntertinggal.',
    'Jarak tiap rider dihitung di sepanjang rute. Yang tercecer langsung ketahuan.',
    Alignment(0.3, 0.3),
  ),
  _Slide(
    'assets/images/onboarding/ob3.webp',
    'SOS',
    'Minta tolong cukup\nsekali tahan.',
    'Mogok, ban bocor, atau jatuh — lokasimu sampai ke rombongan dalam satu detik.',
    Alignment(0.2, 0),
  ),
  _Slide(
    'assets/images/onboarding/ob1.webp',
    'Siap berangkat',
    'Rombongan utuh\nsampai tujuan.',
    'Masuk untuk membuat grup atau gabung dengan kode undangan teman.',
    Alignment(-0.2, 0.3),
  ),
];

const _slideDuration = Duration(milliseconds: 5200);

class _LoginScreenState extends ConsumerState<LoginScreen> with TickerProviderStateMixin {
  bool _busy = false;
  int _index = 0;
  late final AnimationController _progress = AnimationController(vsync: this, duration: _slideDuration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(_index + 1);
    })
    ..forward();
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..forward();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final s in _slides) {
      precacheImage(AssetImage(s.image), context);
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _intro.dispose();
    super.dispose();
  }

  void _go(int i) {
    setState(() => _index = i % _slides.length);
    _progress.forward(from: 0);
  }

  Future<void> _signIn() async {
    HapticFeedback.lightImpact();
    _progress.stop();
    setState(() => _busy = true);
    // Navigasi ditangani router lewat authStateProvider.
    await runAction(context, () => ref.read(authRepositoryProvider).signInWithGoogle());
    if (!mounted) return;
    setState(() => _busy = false);
    _progress.forward();
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_index];
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Foto bergantian (silang-pudar) dengan zoom pelan.
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 900),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
              child: _KenBurns(key: ValueKey(_index), slide: slide),
            ),
            // Gradasi: atas agak gelap untuk status bar, bawah pekat untuk teks, cahaya oranye di sudut.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x99000000),
                    Color(0x00000000),
                    Color(0x33000000),
                    Color(0xE6000000),
                    Color(0xFF000000),
                  ],
                  stops: [0, 0.22, 0.45, 0.78, 1],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(-1.1, 1.05),
                  radius: 1.1,
                  colors: [Color(0x66FF6A13), Color(0x00FF6A13)],
                ),
              ),
            ),
            // Ketuk kiri/kanan untuk mundur/maju, tahan untuk jeda.
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () => _go(_index - 1 + _slides.length),
                    onLongPressStart: (_) => _progress.stop(),
                    onLongPressEnd: (_) => _progress.forward(),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () => _go(_index + 1),
                    onLongPressStart: (_) => _progress.stop(),
                    onLongPressEnd: (_) => _progress.forward(),
                  ),
                ),
              ],
            ),
            // Atas: indikator story + merek.
            Positioned(
              top: pad.top + 12,
              left: 20,
              right: 20,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedBuilder(
                      animation: _progress,
                      builder: (_, _) => Row(
                        children: [
                          for (var i = 0; i < _slides.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: LinearProgressIndicator(
                                  minHeight: 3,
                                  value: i < _index ? 1 : (i == _index ? _progress.value : 0),
                                  backgroundColor: Colors.white24,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    FadeTransition(
                      opacity: _intro,
                      child: Row(
                        children: [
                          const AppLogo(size: 42),
                          const SizedBox(width: 10),
                          Text(
                            'Touring Tracker',
                            style: num2(size: 20, weight: FontWeight.w600, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Bawah: teks slide + tombol masuk.
            Positioned(
              left: 24,
              right: 24,
              bottom: pad.bottom + 20,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IgnorePointer(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 520),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      // Teks lama hilang cepat sebelum teks baru masuk, supaya tidak bertumpuk saat diketuk cepat.
                      transitionBuilder: (child, a) {
                        final incoming = child.key == ValueKey(_index);
                        final fade = CurvedAnimation(
                          parent: a,
                          curve: incoming ? const Interval(0.35, 1) : const Interval(0.75, 1),
                        );
                        return FadeTransition(
                          opacity: fade,
                          child: SlideTransition(
                            position: Tween(begin: Offset(0, incoming ? 0.18 : -0.06), end: Offset.zero).animate(fade),
                            child: child,
                          ),
                        );
                      },
                      layoutBuilder: (current, previous) =>
                          Stack(alignment: Alignment.bottomLeft, children: [...previous, ?current]),
                      child: _SlideText(key: ValueKey(_index), slide: slide, number: _index + 1),
                    ),
                  ),
                  const SizedBox(height: 28),
                  SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.6),
                      end: Offset.zero,
                    ).animate(CurvedAnimation(parent: _intro, curve: Curves.easeOutCubic)),
                    child: FadeTransition(
                      opacity: _intro,
                      child: Pressable(
                        onTap: _busy ? null : () {},
                        child: _GoogleButton(busy: _busy, onPressed: _busy ? null : _signIn),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 14, color: Colors.white54),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Lokasi hanya dibagikan ke rombongan selama touring.',
                          textAlign: TextAlign.center,
                          style: ui2(size: 12.5, weight: FontWeight.w600, color: Colors.white60),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KenBurns extends StatefulWidget {
  const _KenBurns({super.key, required this.slide});
  final _Slide slide;

  @override
  State<_KenBurns> createState() => _KenBurnsState();
}

class _KenBurnsState extends State<_KenBurns> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: _slideDuration + const Duration(seconds: 2))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.scale(
        scale: 1.04 + 0.10 * Curves.easeOut.transform(_c.value),
        alignment: widget.slide.focus,
        child: child,
      ),
      child: Image.asset(widget.slide.image, fit: BoxFit.cover, alignment: widget.slide.focus, gaplessPlayback: true),
    );
  }
}

class _SlideText extends StatelessWidget {
  const _SlideText({super.key, required this.slide, required this.number});
  final _Slide slide;
  final int number;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '0$number',
              style: num2(size: 14, weight: FontWeight.w700, color: Ink2.accent),
            ),
            Container(
              width: 22,
              height: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              color: Colors.white38,
            ),
            Text(
              slide.kicker.toUpperCase(),
              style: ui2(size: 12, weight: FontWeight.w800, color: Colors.white70).copyWith(letterSpacing: 1.6),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          slide.title,
          style: num2(size: 42, weight: FontWeight.w600, color: Colors.white, height: 1.02),
        ),
        const SizedBox(height: 12),
        Text(
          slide.body,
          style: ui2(size: 16, weight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.78), height: 1.45),
        ),
      ],
    );
  }
}

class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.busy, required this.onPressed});
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          disabledBackgroundColor: Colors.white.withValues(alpha: 0.85),
          foregroundColor: Ink2.ink,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        ),
        child: busy
            ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.6, color: Ink2.ink))
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _GoogleMark(),
                  const SizedBox(width: 12),
                  Text('Masuk dengan Google', style: ui2(size: 17, weight: FontWeight.w800)),
                ],
              ),
      ),
    );
  }
}

/// Huruf "G" empat warna — logo Google disederhanakan untuk tombol masuk.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => const SweepGradient(
        colors: [Color(0xFFEA4335), Color(0xFFFBBC05), Color(0xFF34A853), Color(0xFF4285F4), Color(0xFFEA4335)],
        stops: [0.0, 0.3, 0.5, 0.78, 1.0],
        startAngle: 3.6,
        endAngle: 3.6 + 6.283,
      ).createShader(r),
      child: Text(
        'G',
        style: ui2(size: 24, weight: FontWeight.w800, color: Colors.white, height: 1),
      ),
    );
  }
}
