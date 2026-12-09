import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/models/touring.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/widgets/async_value_view.dart';
import '../../shared/widgets/status_chip.dart';
import '../sos/sos_widgets.dart';
import '../tracking/tracking_controls.dart';
import 'touring_tile.dart';

class TouringDetailScreen extends ConsumerWidget {
  const TouringDetailScreen({super.key, required this.touringId});
  final String touringId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final touring = ref.watch(touringProvider(touringId));
    return Scaffold(
      appBar: AppBar(title: const Text('Detail touring')),
      body: AsyncValueView(
        value: touring,
        data: (t) => t == null
            ? const EmptyState(icon: Icons.search_off_rounded, title: 'Touring tidak ditemukan')
            : _TouringBody(touring: t),
      ),
    );
  }
}

class _TouringBody extends ConsumerWidget {
  const _TouringBody({required this.touring});
  final Touring touring;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final uid = ref.watch(currentUidProvider);
    final isAdmin = touring.isAdmin(uid);
    final isParticipant = touring.isParticipant(uid);
    final sharingHere = ref.watch(activeTrackingProvider).value == touring.id;
    final repo = ref.read(touringRepositoryProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                touring.name,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            StatusChip(touring.status),
          ],
        ),
        if (touring.groupName.isNotEmpty)
          Text(touring.groupName, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              if (touring.startAt != null)
                ListTile(leading: const Icon(Icons.event_rounded), title: Text(touringDateFormat.format(touring.startAt!))),
              if (touring.meetingPoint != null)
                ListTile(
                  leading: const Icon(Icons.flag_rounded),
                  title: Text(touring.meetingPoint!.name),
                  subtitle: const Text('Titik kumpul'),
                ),
              if (touring.destination != null)
                ListTile(
                  leading: const Icon(Icons.place_rounded),
                  title: Text(touring.destination!.name),
                  subtitle: const Text('Tujuan'),
                ),
              if (touring.region.isNotEmpty)
                ListTile(leading: const Icon(Icons.map_outlined), title: Text(touring.region)),
              ListTile(
                leading: const Icon(Icons.people_alt_rounded),
                title: Text(
                  touring.capacity == null
                      ? '${touring.participantIds.length} peserta'
                      : '${touring.participantIds.length} / ${touring.capacity} peserta',
                ),
                subtitle: isParticipant ? Text('Peran Anda: ${touring.roleOf(uid!).label}') : null,
              ),
            ],
          ),
        ),
        if (touring.description.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(touring.description, style: theme.textTheme.bodyLarge),
        ],
        const SizedBox(height: 16),
        _RouteCard(touring: touring, isAdmin: isAdmin),
        const SizedBox(height: 8),
        SosTargetsCard(touring: touring, isAdmin: isAdmin),
        const SizedBox(height: 24),

        // Aksi peserta
        if (touring.status == TouringStatus.ongoing && isParticipant) ...[
          FilledButton.icon(
            onPressed: () => context.push(Routes.live(touring.id)),
            icon: const Icon(Icons.map_rounded),
            label: const Text('Buka peta rombongan'),
          ),
          const SizedBox(height: 10),
          sharingHere
              ? OutlinedButton.icon(
                  onPressed: () => runAction(context, () => ref.read(trackingRepositoryProvider).stop()),
                  icon: const Icon(Icons.location_disabled_rounded),
                  label: const Text('Berhenti berbagi lokasi'),
                )
              : OutlinedButton.icon(
                  onPressed: () => startSharing(context, ref, touring.id),
                  icon: const Icon(Icons.my_location_rounded),
                  label: const Text('Bagikan lokasi saya'),
                ),
        ],
        if (!isParticipant && touring.canJoin)
          FilledButton(
            onPressed: () => runAction(context, () => repo.join(touring.id), success: 'Anda terdaftar'),
            child: const Text('Ikut touring'),
          ),
        if (isParticipant && !isAdmin && touring.canJoin)
          OutlinedButton(
            onPressed: () => runAction(context, () => repo.leave(touring.id)),
            child: const Text('Batal ikut'),
          ),

        // Aksi admin
        if (isAdmin && touring.status.nextOptions.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Kelola status', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final next in touring.status.nextOptions)
                ActionChip(
                  avatar: Icon(_statusIcon(next), size: 18),
                  label: Text(_statusAction(next)),
                  onPressed: () => _changeStatus(context, ref, next),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref, TouringStatus next) async {
    if (next == TouringStatus.ongoing && (!touring.hasRoute || touring.routeStale)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(touring.hasRoute ? 'Rute belum diperbarui' : 'Rute belum ditentukan'),
          content: Text(
            touring.hasRoute
                ? 'Titik sudah berubah sejak rute dihitung. Tetap mulai dengan rute lama?'
                : 'Anggota tidak akan melihat jalur di peta. Tetap mulai touring?',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Atur rute dulu')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tetap mulai')),
          ],
        ),
      );
      if (!context.mounted) return;
      if (ok != true) {
        context.push(Routes.route(touring.id));
        return;
      }
    }
    final needsConfirm = next == TouringStatus.completed || next == TouringStatus.cancelled;
    if (needsConfirm) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${_statusAction(next)}?'),
          content: const Text('Tracking semua anggota akan dihentikan dan lokasi live dihapus.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ya')),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    await runAction(context, () => ref.read(touringRepositoryProvider).setStatus(touring.id, next));
  }

  static String _statusAction(TouringStatus s) => switch (s) {
        TouringStatus.open => 'Buka pendaftaran',
        TouringStatus.full => 'Tandai penuh',
        TouringStatus.ready => 'Siap berangkat',
        TouringStatus.ongoing => 'Mulai touring',
        TouringStatus.completed => 'Selesaikan touring',
        TouringStatus.cancelled => 'Batalkan',
        TouringStatus.draft => 'Kembali ke draft',
      };

  static IconData _statusIcon(TouringStatus s) => switch (s) {
        TouringStatus.ongoing => Icons.play_arrow_rounded,
        TouringStatus.completed => Icons.flag_rounded,
        TouringStatus.cancelled => Icons.close_rounded,
        TouringStatus.ready => Icons.check_rounded,
        _ => Icons.edit_note_rounded,
      };
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.touring, required this.isAdmin});
  final Touring touring;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = touring.routeSummary;
    final String subtitle;
    if (summary != null) {
      subtitle = '${summary.distanceLabel} · ${summary.durationLabel}'
          '${touring.waypoints.isEmpty ? '' : ' · ${touring.waypoints.length} singgah'}'
          '${touring.routeStale ? ' · perlu dihitung ulang' : ''}';
    } else {
      subtitle = isAdmin ? 'Belum ada rute — ketuk untuk menentukan' : 'Rute belum ditentukan penyelenggara';
    }
    return Card(
      child: ListTile(
        leading: Icon(Icons.alt_route_rounded, color: theme.colorScheme.primary),
        title: const Text('Rute', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: (summary?.warnings.isNotEmpty ?? false) || touring.routeStale
            ? Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error)
            : const Icon(Icons.chevron_right),
        onTap: () => context.push(Routes.route(touring.id)),
      ),
    );
  }
}
