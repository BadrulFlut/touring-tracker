import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../../shared/feedback.dart';
import '../../shared/widgets/user_avatar.dart';

final _permissionProvider = FutureProvider.autoDispose<TrackingPermissionStatus>(
  (ref) => ref.watch(trackingRepositoryProvider).permissionStatus(),
);

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final permissions = ref.watch(_permissionProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (user != null)
            Row(
              children: [
                UserAvatar(name: user.name, photoUrl: user.photoUrl, radius: 32),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.name, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      if (user.email != null)
                        Text(user.email!, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 28),
          Text('Kesiapan tracking', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: permissions.when(
              loading: () => const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
              error: (e, _) => ListTile(title: Text('$e')),
              data: (p) => Column(
                children: [
                  _Check(label: 'Izin lokasi', ok: p.location),
                  _Check(label: 'Izin notifikasi', ok: p.notification),
                  _Check(
                    label: 'Optimasi baterai dimatikan',
                    ok: p.batteryOptimizationIgnored,
                    onFix: () async {
                      await ref.read(trackingRepositoryProvider).openBatterySettings();
                      ref.invalidate(_permissionProvider);
                    },
                  ),
                  if (!p.location || !p.notification)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: OutlinedButton(
                        onPressed: () async {
                          await ref.read(trackingRepositoryProvider).requestPermissions();
                          ref.invalidate(_permissionProvider);
                        },
                        child: const Text('Berikan izin'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            onPressed: () => runAction(context, () => ref.read(authRepositoryProvider).signOut()),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Keluar'),
          ),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.label, required this.ok, this.onFix});
  final String label;
  final bool ok;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(
          ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
          color: ok ? Colors.green : Theme.of(context).colorScheme.error,
        ),
        title: Text(label),
        trailing: !ok && onFix != null ? TextButton(onPressed: onFix, child: const Text('Atur')) : null,
      );
}
