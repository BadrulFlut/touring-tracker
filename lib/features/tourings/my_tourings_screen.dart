import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../shared/widgets/async_value_view.dart';
import 'touring_history_section.dart';
import 'touring_tile.dart';

class MyTouringsScreen extends ConsumerWidget {
  const MyTouringsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Realtime hanya touring aktif; riwayat diambil saat dibuka.
    final tourings = ref.watch(myTouringsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Touring saya')),
      body: AsyncValueView(
        value: tourings,
        data: (active) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (active.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: EmptyState(
                  icon: Icons.route_outlined,
                  title: 'Belum ada touring aktif',
                  message: 'Touring yang Anda ikuti akan muncul di sini.',
                ),
              ),
            for (final t in active)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TouringTile(touring: t, showGroup: true),
              ),
            const SizedBox(height: 8),
            const TouringHistorySection(showGroup: true),
          ],
        ),
      ),
    );
  }
}
