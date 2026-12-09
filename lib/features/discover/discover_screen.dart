import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../shared/widgets/async_value_view.dart';
import '../tourings/touring_tile.dart';

/// Touring publik berdasarkan wilayah administratif (tanpa GPS pribadi).
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _province = TextEditingController();
  final _city = TextEditingController();
  DiscoverFilter _filter = (province: null, city: null);

  @override
  void dispose() {
    _province.dispose();
    _city.dispose();
    super.dispose();
  }

  void _apply() {
    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    setState(() => _filter = (province: v(_province), city: v(_city)));
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(discoverProvider(_filter));
    return Scaffold(
      appBar: AppBar(title: const Text('Jelajah touring')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _province,
                    decoration: const InputDecoration(hintText: 'Provinsi', isDense: true),
                    onSubmitted: (_) => _apply(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _city,
                    decoration: const InputDecoration(hintText: 'Kota/Kab.', isDense: true),
                    onSubmitted: (_) => _apply(),
                  ),
                ),
                IconButton.filled(onPressed: _apply, icon: const Icon(Icons.search_rounded)),
              ],
            ),
          ),
          Expanded(
            child: AsyncValueView(
              value: results,
              data: (items) => items.isEmpty
                  ? const EmptyState(
                      icon: Icons.travel_explore_rounded,
                      title: 'Belum ada touring publik',
                      message: 'Coba ubah filter wilayah.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => TouringTile(touring: items[i], showGroup: true),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
