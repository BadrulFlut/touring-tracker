import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/intercom.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/ui/map_ui.dart';

/// Pastikan izin ada lalu nyalakan interkom untuk touring ini. True kalau siap dipakai.
Future<bool> ensureIntercom(BuildContext context, WidgetRef ref, String touringId) async {
  final repo = ref.read(intercomRepositoryProvider);
  var ok = await repo.granted();
  if (!ok) ok = await repo.requestPermissions();
  if (!ok) {
    if (context.mounted) showError(context, 'Interkom butuh izin mikrofon dan perangkat terdekat.');
    return false;
  }
  await repo.start(touringId);
  return true;
}

/// Tombol tahan-untuk-bicara (walkie-talkie). Lepas = terkirim ke rider terdekat.
class PushToTalkButton extends ConsumerStatefulWidget {
  const PushToTalkButton({super.key, required this.touringId, this.size = 84});
  final String touringId;
  final double size;

  @override
  ConsumerState<PushToTalkButton> createState() => _PushToTalkButtonState();
}

class _PushToTalkButtonState extends ConsumerState<PushToTalkButton> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _down = false;
  bool _preparing = false;
  bool _recording = false;
  Timer? _ticker;
  int _seconds = 0;

  @override
  void dispose() {
    _ticker?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _press() async {
    _down = true;
    final state = ref.read(intercomStateProvider).value;
    if (state == null || !state.active || state.touringId != widget.touringId) {
      // Pertama kali: minta izin & nyalakan; rekam di tekanan berikutnya.
      _down = false;
      await ensureIntercom(context, ref, widget.touringId);
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _preparing = true); // mik earbuds butuh sebentar untuk siap
    await ref.read(intercomRepositoryProvider).startTalk();
    if (!mounted) return;
    setState(() => _preparing = false);
    if (!_down) {
      // Dilepas sebelum perekam siap.
      await ref.read(intercomRepositoryProvider).cancelTalk();
      return;
    }
    setState(() {
      _recording = true;
      _seconds = 0;
    });
    _pulse.repeat(reverse: true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _seconds++);
      if (_seconds >= 15) _release(); // batas voice note
    });
  }

  Future<void> _release() async {
    _down = false;
    if (!_recording) return;
    _ticker?.cancel();
    _pulse.stop();
    setState(() => _recording = false);
    HapticFeedback.lightImpact();
    final sent = await ref.read(intercomRepositoryProvider).stopTalk();
    if (!mounted) return;
    if (_seconds < 1 && sent == 0) return; // terlalu pendek, dibatalkan diam-diam
    showMessage(context, sent == 0 ? 'Belum ada rider terdekat yang tersambung' : 'Terkirim ke $sent rider terdekat');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final mic = ref.watch(intercomStateProvider).value?.mic;
    final IconData icon = _recording ? (mic != null ? Icons.headset_mic_rounded : Icons.graphic_eq_rounded) : Icons.mic_rounded;
    final String label = _preparing
        ? 'Siap…'
        : _recording
            ? '0:${_seconds.toString().padLeft(2, '0')}'
            : 'Tahan';
    return Listener(
      onPointerDown: (_) => _press(),
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) => Container(
          width: s,
          height: s,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _recording ? Ink2.sos : (_preparing ? Ink2.accent : Ink2.ink),
            boxShadow: [
              BoxShadow(
                color: (_recording ? Ink2.sos : Colors.black).withValues(alpha: _recording ? 0.25 + 0.2 * _pulse.value : 0.25),
                blurRadius: _recording ? 18 + 16 * _pulse.value : 16,
                spreadRadius: _recording ? 4 + 8 * _pulse.value : 0,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: s * 0.36),
            Text(label, style: ui2(size: 12, weight: FontWeight.w800, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

/// Chip kecil status interkom; ketuk untuk melihat rider tersambung & riwayat.
class IntercomChip extends ConsumerWidget {
  const IntercomChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(intercomStateProvider).value ?? const IntercomState();
    final String label;
    final Color dot;
    if (st.playing != null) {
      label = '${st.playing} bicara…';
      dot = Ink2.accent;
    } else if (!st.active) {
      label = 'Interkom mati';
      dot = const Color(0xFF9A9A96);
    } else if (st.peers.isEmpty) {
      label = st.nearby > 0 ? 'Menyambung ${st.nearby}…' : 'Mencari rider…';
      dot = Ink2.warn;
    } else {
      label = '${st.peers.length} rider tersambung';
      dot = Ink2.ok;
    }
    return GestureDetector(
      onTap: () => showModalBottomSheet<void>(context: context, useRootNavigator: true, builder: (_) => const _IntercomSheet()),
      child: Glass(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(st.playing != null ? Icons.volume_up_rounded : Icons.settings_input_antenna_rounded, size: 18, color: dot),
            const SizedBox(width: 8),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ui2(size: 14, weight: FontWeight.w800))),
          ],
        ),
      ),
    );
  }
}

class _IntercomSheet extends ConsumerWidget {
  const _IntercomSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(intercomStateProvider).value ?? const IntercomState();
    String time(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text('Interkom offline', style: num2(size: 28, weight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              'Uji coba: voice note dikirim langsung antar-HP lewat Bluetooth/Wi-Fi tanpa internet, '
              'lalu diteruskan HP lain hingga ${3} lompatan. Jangkauan per HP ±10–50 m.',
              style: ui2(size: 14, weight: FontWeight.w500, color: Ink2.muted, height: 1.4),
            ),
            if (st.error != null) ...[
              const SizedBox(height: 10),
              Text(st.error!, style: ui2(size: 13, weight: FontWeight.w700, color: Ink2.sos)),
            ],
            const SizedBox(height: 18),
            Text('TERSAMBUNG (${st.peers.length})', style: ui2(size: 12, weight: FontWeight.w800, color: Ink2.muted)),
            const SizedBox(height: 8),
            if (st.peers.isEmpty)
              Text(st.active ? 'Belum ada. Pastikan rider lain membuka mode riding touring yang sama.' : 'Interkom belum menyala.',
                  style: ui2(size: 14, color: Ink2.muted))
            else
              for (final p in st.peers)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Avatar2(name: p.name, size: 36, ring: Colors.transparent),
                  title: Text(p.name, style: ui2(size: 15, weight: FontWeight.w700)),
                ),
            const SizedBox(height: 14),
            Text('DIAGNOSA', style: ui2(size: 12, weight: FontWeight.w800, color: Ink2.muted)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Ink2.soft, borderRadius: BorderRadius.circular(16)),
              child: Text(
                st.diag.isEmpty ? 'Belum ada catatan.' : st.diag.join('\n'),
                style: ui2(size: 12.5, weight: FontWeight.w600, height: 1.5),
              ),
            ),
            const SizedBox(height: 14),
            Text('RIWAYAT', style: ui2(size: 12, weight: FontWeight.w800, color: Ink2.muted)),
            const SizedBox(height: 8),
            if (st.events.isEmpty)
              Text('Belum ada voice note.', style: ui2(size: 14, color: Ink2.muted))
            else
              for (final e in st.events)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(e.mine ? Icons.north_east_rounded : Icons.south_west_rounded, color: e.mine ? Ink2.ink : Ink2.accent),
                  title: Text(e.mine ? 'Kamu' : e.name, style: ui2(size: 15, weight: FontWeight.w700)),
                  subtitle: Text(
                    '${time(e.at)} · ${(e.duration.inMilliseconds / 1000).toStringAsFixed(1)} dtk'
                    '${e.mine ? '' : e.hops == 0 ? ' · langsung' : ' · diteruskan ${e.hops}×'}',
                    style: ui2(size: 13, color: Ink2.muted),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
