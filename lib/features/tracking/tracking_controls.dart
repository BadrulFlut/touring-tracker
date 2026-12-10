import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/ui/map_ui.dart';

/// Minta izin yang dibutuhkan lalu mulai berbagi lokasi.
Future<void> startSharing(BuildContext context, WidgetRef ref, String touringId) async {
  final repo = ref.read(trackingRepositoryProvider);
  var status = await repo.permissionStatus();
  if (!status.location || !status.notification) status = await repo.requestPermissions();
  if (!context.mounted) return;
  if (!status.location) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Izin lokasi diperlukan untuk berbagi posisi.')));
    return;
  }
  if (!status.batteryOptimizationIgnored) {
    final open = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => _BatterySheet(hint: _vendorHint(status.manufacturer)),
    );
    if (open == true) await repo.openBatterySettings();
    if (!context.mounted) return;
  }
  await runAction(context, () => repo.start(touringId), success: 'Lokasi mulai dibagikan');
}

String _vendorHint(String manufacturer) => switch (manufacturer.toLowerCase()) {
  'xiaomi' ||
  'redmi' ||
  'poco' => 'Di HP Xiaomi, aktifkan juga "Autostart" dan pilih "No restrictions" di Battery saver.',
  'oppo' || 'realme' || 'oneplus' => 'Di HP Oppo/Realme, izinkan "Auto launch" dan "Allow background activity".',
  'vivo' || 'iqoo' => 'Di HP Vivo, izinkan "High background power consumption" dan Autostart.',
  'samsung' => 'Di Samsung, keluarkan aplikasi dari daftar "Sleeping apps".',
  _ => 'Beberapa HP juga punya pengaturan autostart terpisah.',
};

/// Penjelasan optimasi baterai, gaya lembar bawah aplikasi.
class _BatterySheet extends StatelessWidget {
  const _BatterySheet({required this.hint});
  final String hint;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(color: Color(0xFFFFE8DA), shape: BoxShape.circle),
                  child: const Icon(Icons.battery_charging_full_rounded, color: Ink2.accent, size: 30),
                ),
                const Spacer(),
              ],
            ),
            const SizedBox(height: 18),
            Text('Jaga tracking tetap jalan', style: num2(size: 30, weight: FontWeight.w600, height: 1.1)),
            const SizedBox(height: 10),
            Text(
              'HP bisa mematikan aplikasi saat layar mati. Matikan optimasi baterai untuk Touring Tracker supaya posisimu terus terkirim ke rombongan.',
              style: ui2(size: 15, weight: FontWeight.w500, color: Ink2.muted, height: 1.45),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Ink2.soft, borderRadius: BorderRadius.circular(18)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 20, color: Ink2.ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(hint, style: ui2(size: 14, weight: FontWeight.w600, height: 1.4)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              height: 60,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: Ink2.ink,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                child: Text(
                  'Buka pengaturan baterai',
                  style: ui2(size: 17, weight: FontWeight.w800, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 56,
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text('Nanti saja', style: ui2(size: 16, weight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
