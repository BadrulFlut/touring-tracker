import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_user.dart';
import '../../data/models/sos.dart';
import '../../data/models/touring.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../shared/ui/map_ui.dart';

const sosRed = Ink2.sos;

/// Tombol SOS bulat merah (dipakai di peta rombongan).
class SosButton extends StatelessWidget {
  const SosButton({super.key, required this.onPressed, this.compact = false});
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      heroTag: 'sos',
      tooltip: 'Kirim SOS',
      backgroundColor: sosRed,
      foregroundColor: Colors.white,
      shape: const CircleBorder(),
      onPressed: onPressed,
      child: const Text(
        'SOS',
        style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
      ),
    );
  }
}

/// Lembar pilih jenis SOS lalu tahan tombol untuk mengirim.
Future<void> showSendSosSheet(
  BuildContext context,
  WidgetRef ref,
  Touring touring,
) async {
  final targetsLabel = touring.sosTargets.mode.label.toLowerCase();
  final sent = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        _SendSosSheet(touring: touring, targetsLabel: targetsLabel),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: sosRed,
        content: Text('SOS terkirim ke $targetsLabel. Tetap di tempat aman.'),
      ),
    );
  }
}

class _SendSosSheet extends ConsumerStatefulWidget {
  const _SendSosSheet({required this.touring, required this.targetsLabel});
  final Touring touring;
  final String targetsLabel;

  @override
  ConsumerState<_SendSosSheet> createState() => _SendSosSheetState();
}

class _SendSosSheetState extends ConsumerState<_SendSosSheet> {
  SosType _type = SosType.breakdown;
  final _note = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    final id = await runAction(
      context,
      () => ref
          .read(sosRepositoryProvider)
          .send(widget.touring.id, _type, note: _note.text),
    );
    if (!mounted) return;
    if (id != null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFFFFE5E3), borderRadius: BorderRadius.circular(99)),
                child: Text('SOS', style: num2(size: 14, weight: FontWeight.w700, color: Ink2.sos)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Minta bantuan', style: num2(size: 32, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text('Lokasimu ikut terkirim ke ${widget.targetsLabel}.',
              style: ui2(size: 15, weight: FontWeight.w500, color: Ink2.muted)),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.3,
            children: [
              for (final t in SosType.values)
                _TypeTile(
                  type: t,
                  selected: _type == t,
                  onTap: _sending ? null : () => setState(() => _type = t),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            maxLength: 140,
            enabled: !_sending,
            style: ui2(size: 16, weight: FontWeight.w600),
            decoration: const InputDecoration(hintText: 'Keterangan (opsional), mis. depan Alfamart KM 12', counterText: ''),
          ),
          const SizedBox(height: 14),
          _HoldToConfirm(enabled: !_sending, busy: _sending, onConfirmed: _send),
        ],
      ),
    );
  }
}

class _TypeTile extends StatelessWidget {
  const _TypeTile({required this.type, required this.selected, required this.onTap});
  final SosType type;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : Ink2.ink;
    return Material(
      color: selected ? Ink2.sos : Ink2.soft,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(type.icon, size: 24, color: selected ? Colors.white : Ink2.sos),
              const SizedBox(width: 10),
              Expanded(
                child: Text(type.label, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: ui2(size: 14, weight: FontWeight.w800, color: fg, height: 1.2)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol yang harus ditahan ~1 detik agar SOS tidak terkirim tak sengaja.
class _HoldToConfirm extends StatefulWidget {
  const _HoldToConfirm({
    required this.onConfirmed,
    required this.enabled,
    required this.busy,
  });
  final VoidCallback onConfirmed;
  final bool enabled;
  final bool busy;

  @override
  State<_HoldToConfirm> createState() => _HoldToConfirmState();
}

class _HoldToConfirmState extends State<_HoldToConfirm>
    with SingleTickerProviderStateMixin {
  late final _ctrl =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1000),
      )..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onConfirmed();
      });

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => _ctrl.forward(from: 0) : null,
      onTapUp: (_) {
        if (!_ctrl.isCompleted) _ctrl.reverse();
      },
      onTapCancel: () {
        if (!_ctrl.isCompleted) _ctrl.reverse();
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 76,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) => Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFFFFE5E3)),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: widget.busy ? 1 : _ctrl.value,
                  child: const ColoredBox(color: Ink2.sos),
                ),
                Center(
                  child: widget.busy
                      ? const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 3,
                          ),
                        )
                      : Text(
                          _ctrl.value > 0
                              ? 'Terus tahan…'
                              : 'Tahan untuk kirim SOS',
                          style: ui2(
                            size: 19,
                            weight: FontWeight.w800,
                            color: _ctrl.value > 0.5 ? Colors.white : Ink2.sosDeep,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Daftar SOS aktif di atas peta.
class ActiveSosBanner extends ConsumerWidget {
  const ActiveSosBanner({
    super.key,
    required this.touring,
    required this.onFocus,
  });
  final Touring touring;
  final void Function(SosAlert alert) onFocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts =
        ref.watch(activeSosProvider(touring.id)).value ?? const <SosAlert>[];
    if (alerts.isEmpty) return const SizedBox.shrink();
    final uid = ref.watch(currentUidProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final a in alerts.reversed.take(3))
          _SosTile(alert: a, touring: touring, uid: uid, onFocus: onFocus),
      ],
    );
  }
}

class _SosTile extends ConsumerWidget {
  const _SosTile({
    required this.alert,
    required this.touring,
    required this.uid,
    required this.onFocus,
  });
  final SosAlert alert;
  final Touring touring;
  final String? uid;
  final void Function(SosAlert alert) onFocus;

  String _ago(DateTime? t) {
    if (t == null) return 'baru saja';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} mnt lalu';
    return '${d.inHours} j lalu';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = alert.uid == uid;
    // Tanpa Cloud Functions (paket Spark), alarm dibunyikan oleh HP anggota yang sedang berbagi lokasi.
    final delivery = alert.notifiedCount == null
        ? 'alarm ke anggota yang sedang berbagi lokasi'
        : 'notifikasi ke ${alert.recipientIds.length} orang';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: sosRed,
        elevation: 6,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: alert.hasLocation ? () => onFocus(alert) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(
              children: [
                Icon(alert.type.icon, color: Colors.white, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mine
                            ? 'SOS Anda: ${alert.type.label}'
                            : 'SOS ${alert.name}: ${alert.type.label}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        [
                          if (alert.note != null) alert.note!,
                          _ago(alert.createdAt),
                          if (mine) delivery,
                        ].join(' · '),
                        style: const TextStyle(color: Colors.white70),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () => runAction(
                    context,
                    () => ref
                        .read(sosRepositoryProvider)
                        .resolve(touring.id, alert.id),
                    success: mine
                        ? 'SOS dibatalkan'
                        : 'Ditandai sedang ditangani',
                  ),
                  child: Text(
                    mine ? 'Batalkan' : 'Tangani',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu "Penerima SOS" di detail touring.
class SosTargetsCard extends ConsumerWidget {
  const SosTargetsCard({
    super.key,
    required this.touring,
    required this.isAdmin,
  });
  final Touring touring;
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targets = touring.sosTargets;
    final subtitle = targets.mode == SosTargetMode.custom
        ? '${targets.uids.length} orang dipilih'
        : targets.mode.label;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.sos_rounded, color: sosRed),
        title: const Text(
          'Penerima SOS',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(subtitle),
        trailing: isAdmin ? const Icon(Icons.chevron_right) : null,
        onTap: isAdmin
            ? () => showModalBottomSheet<void>(
                context: context,
                useRootNavigator: true,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => _SosTargetsSheet(touring: touring),
              )
            : null,
      ),
    );
  }
}

class _SosTargetsSheet extends ConsumerStatefulWidget {
  const _SosTargetsSheet({required this.touring});
  final Touring touring;

  @override
  ConsumerState<_SosTargetsSheet> createState() => _SosTargetsSheetState();
}

class _SosTargetsSheetState extends ConsumerState<_SosTargetsSheet> {
  late SosTargetMode _mode = widget.touring.sosTargets.mode;
  late final Set<String> _uids = {...widget.touring.sosTargets.uids};
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    await runAction(
      context,
      () => ref
          .read(sosRepositoryProvider)
          .setTargets(widget.touring.id, _mode, uids: _uids.toList()),
      success: 'Penerima SOS disimpan',
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final members =
        ref.watch(groupMembersProvider(widget.touring.groupId)).value ??
        const <AppUser>[];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: _mode == SosTargetMode.custom ? 0.85 : 0.62,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Penerima SOS',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Siapa yang mendapat notifikasi saat anggota menekan SOS. Pengirim tidak ikut menerima.',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          RadioGroup<SosTargetMode>(
            groupValue: _mode,
            onChanged: (m) => setState(() => _mode = m ?? _mode),
            child: Column(
              children: [
                for (final m in SosTargetMode.values)
                  RadioListTile<SosTargetMode>(
                    value: m,
                    title: Text(m.label),
                    subtitle: Text(m.description),
                  ),
              ],
            ),
          ),
          if (_mode == SosTargetMode.custom) ...[
            const Divider(),
            for (final u in members)
              CheckboxListTile(
                value: _uids.contains(u.uid),
                secondary: UserAvatar(name: u.name),
                title: Text(u.name),
                onChanged: (v) => setState(
                  () => v == true ? _uids.add(u.uid) : _uids.remove(u.uid),
                ),
              ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton(
              onPressed:
                  _saving || (_mode == SosTargetMode.custom && _uids.isEmpty)
                  ? null
                  : _save,
              child: const Text('Simpan'),
            ),
          ),
        ],
      ),
    );
  }
}
