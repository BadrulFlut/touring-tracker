import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/native/app_failure.dart';
import '../ui/map_ui.dart';

/// Loading / error / data untuk AsyncValue.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({super.key, required this.value, required this.data});

  final AsyncValue<T> value;
  final Widget Function(T data) data;

  @override
  Widget build(BuildContext context) => value.when(
    data: data,
    loading: () => const Center(child: DotsLoader()),
    error: (e, _) => ErrorState(failure: AppFailure.from(e)),
  );
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.failure});
  final AppFailure failure;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: failure.isFirebaseMissing ? Icons.cloud_off_rounded : Icons.error_outline_rounded,
    title: failure.isFirebaseMissing ? 'Firebase belum dikonfigurasi' : 'Terjadi kesalahan',
    message: failure.message,
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  /// Versi kecil untuk di dalam daftar/kartu.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 32, vertical: compact ? 16 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeSlideIn(
              child: EmptyIllustration(icon: icon, size: compact ? 112 : 168),
            ),
            SizedBox(height: compact ? 16 : 28),
            FadeSlideIn(
              delay: const Duration(milliseconds: 90),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: num2(size: compact ? 22 : 28, weight: FontWeight.w600, height: 1.15),
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 10),
              FadeSlideIn(
                delay: const Duration(milliseconds: 160),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: ui2(size: 15, weight: FontWeight.w500, color: Ink2.muted, height: 1.45),
                  ),
                ),
              ),
            ],
            if (action != null) ...[
              SizedBox(height: compact ? 18 : 28),
              FadeSlideIn(delay: const Duration(milliseconds: 230), child: action!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Indikator memuat: tiga titik bergantian.
class DotsLoader extends StatefulWidget {
  const DotsLoader({super.key, this.color = Ink2.ink});
  final Color color;

  @override
  State<DotsLoader> createState() => _DotsLoaderState();
}

class _DotsLoaderState extends State<DotsLoader> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Builder(
              builder: (_) {
                final v = ((_c.value - i * 0.18) % 1.0);
                final k = v < 0.5 ? v * 2 : (1 - v) * 2;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 10,
                  height: 10,
                  transform: Matrix4.translationValues(0, -6 * k, 0),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: 0.35 + 0.65 * k),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
