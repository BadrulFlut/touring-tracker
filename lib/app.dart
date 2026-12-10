import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/providers.dart';

class TouringTrackerApp extends ConsumerStatefulWidget {
  const TouringTrackerApp({super.key});

  @override
  ConsumerState<TouringTrackerApp> createState() => _TouringTrackerAppState();
}

class _TouringTrackerAppState extends ConsumerState<TouringTrackerApp> {
  StreamSubscription<Map<String, Object?>>? _openedSub;

  @override
  void initState() {
    super.initState();
    final push = ref.read(pushRepositoryProvider);
    _openedSub = push.opened().listen(_openFromNotification);
    // Cold start dari notifikasi: tunggu login/splash selesai dulu.
    push.takeLaunchPayload().then((p) {
      if (p != null) Future.delayed(const Duration(seconds: 2), () => _openFromNotification(p));
    });
  }

  @override
  void dispose() {
    _openedSub?.cancel();
    super.dispose();
  }

  /// Notifikasi SOS -> buka peta rombongan touring terkait.
  void _openFromNotification(Map<String, Object?> payload) {
    final touringId = payload['touringId'] as String?;
    if (touringId == null || touringId.isEmpty) return;
    if (ref.read(currentUidProvider) == null) return;
    ref.read(routerProvider).push(Routes.live(touringId));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Touring Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      builder: (context, child) => BackdropGroup(child: child ?? const SizedBox.shrink()),
      darkTheme: AppTheme.dark(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
