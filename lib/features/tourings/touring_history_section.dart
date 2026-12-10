import 'package:flutter/material.dart';

import '../../shared/widgets/async_value_view.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/native/app_failure.dart';
import '../../data/models/touring.dart';
import '../../data/providers.dart';
import 'touring_tile.dart';

/// Riwayat touring selesai/batal. Tidak didengarkan realtime: baru diambil saat dibuka,
/// 20 per halaman, supaya touring lama tidak terus menghabiskan kuota baca Firestore.
class TouringHistorySection extends ConsumerStatefulWidget {
  const TouringHistorySection({super.key, this.groupId, this.showGroup = false});

  /// Null = touring yang diikuti pengguna.
  final String? groupId;
  final bool showGroup;

  @override
  ConsumerState<TouringHistorySection> createState() => _TouringHistorySectionState();
}

class _TouringHistorySectionState extends ConsumerState<TouringHistorySection> {
  static const _page = 20;
  final _items = <Touring>[];
  bool _open = false;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;

  Future<void> _load() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(touringRepositoryProvider)
          .history(groupId: widget.groupId, before: _items.isEmpty ? null : _items.last.startAt);
      setState(() {
        _items.addAll(page);
        _hasMore = page.length >= _page && page.last.startAt != null;
      });
    } catch (e) {
      setState(() => _error = AppFailure.from(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.history_rounded),
          title: Text('Riwayat touring', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          subtitle: const Text('Touring yang sudah selesai atau dibatalkan'),
          trailing: Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
          onTap: () {
            setState(() => _open = !_open);
            if (_open && _items.isEmpty) _load();
          },
        ),
        if (_open) ...[
          for (final t in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Opacity(
                opacity: 0.75,
                child: TouringTile(touring: t, showGroup: widget.showGroup),
              ),
            ),
          if (_error != null) Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: DotsLoader()),
            )
          else if (_items.isEmpty && _error == null)
            const EmptyState(
              compact: true,
              icon: Icons.history_rounded,
              title: 'Belum ada riwayat',
              message: 'Touring yang sudah selesai akan tersimpan di sini.',
            )
          else if (_hasMore)
            TextButton(onPressed: _load, child: const Text('Muat lebih banyak')),
        ],
      ],
    );
  }
}
