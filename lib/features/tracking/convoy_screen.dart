import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../shared/widgets/async_value_view.dart';

import '../../data/models/touring.dart';
import '../../shared/ui/map_ui.dart';
import 'convoy.dart';

/// Daftar rombongan bergaya monokrom: jarak tiap rider jadi angka utama.
/// Mengembalikan uid rider yang di-tap (untuk difokuskan di peta).
class ConvoyScreen extends StatelessWidget {
  const ConvoyScreen({super.key, required this.convoy});
  final ValueListenable<Convoy> convoy;

  static Future<String?> open(BuildContext context, ValueListenable<Convoy> convoy) => Navigator.of(
    context,
    rootNavigator: true,
  ).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ConvoyScreen(convoy: convoy)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Ink2.page,
      body: SafeArea(
        child: ValueListenableBuilder<Convoy>(
          valueListenable: convoy,
          builder: (context, c, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 20, 0),
                child: Row(
                  children: [
                    AvatarStack(
                      size: 40,
                      max: 5,
                      items: [
                        for (final e in c.entries)
                          (name: e.name, photoUrl: e.photoUrl, color: e.isMe ? meColor : roleColor(e.role)),
                      ],
                    ),
                    const Spacer(),
                    _RoundButton(
                      tooltip: 'Tutup',
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.close_rounded, color: Ink2.ink),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 4),
                child: Text('Rombongan', style: num2(size: 40, weight: FontWeight.w500)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                child: Text(
                  c.allTogether ? 'Semua ${c.total} rider bersama' : '${c.together} dari ${c.total} rider bersama',
                  style: ui2(size: 15, color: Ink2.muted),
                ),
              ),
              Expanded(
                child: c.entries.isEmpty
                    ? const EmptyState(
                        icon: Icons.groups_rounded,
                        title: 'Belum ada rider',
                        message: 'Rider akan muncul di sini begitu mereka mulai berbagi lokasi.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        itemCount: c.entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => _Row(
                          entry: c.entries[i],
                          rank: i + 1,
                          onTap: () => Navigator.pop(context, c.entries[i].uid),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.rank, required this.onTap});
  final ConvoyEntry entry;
  final int rank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final dark = e.isMe;
    final warn = e.lagging;
    final bg = dark ? Ink2.ink : (warn ? Ink2.warnBg : Colors.white);
    final fg = dark ? Colors.white : (warn ? Ink2.warnInk : Ink2.ink);
    final label = dark
        ? 'KAMU'
        : warn
        ? (e.stale ? 'SINYAL HILANG' : 'TERTINGGAL')
        : e.role == RiderRole.member
        ? 'ANGGOTA'
        : e.role.label.toUpperCase();
    final delta = e.isMe ? 0.0 : e.deltaM;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: warn && !dark ? const BorderSide(color: Ink2.warn, width: 2) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 18, 14),
          child: Row(
            children: [
              Avatar2(
                name: e.name,
                photoUrl: e.photoUrl,
                color: e.isMe ? const Color(0xFF333333) : roleColor(e.role),
                size: 40,
                ring: dark ? const Color(0xFF333333) : Colors.white,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: ui2(
                        size: 12,
                        weight: FontWeight.w800,
                        color: dark ? const Color(0xFFAAAAAA) : (warn ? Ink2.warnInk : const Color(0xFF777777)),
                      ),
                    ),
                    Text(
                      e.isMe ? 'Posisi $rank' : e.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui2(size: 19, weight: FontWeight.w700, color: fg),
                    ),
                  ],
                ),
              ),
              if (delta != null) _Distance(meters: delta, color: fg) else Text('—', style: num2(size: 30, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Distance extends StatelessWidget {
  const _Distance({required this.meters, required this.color});
  final double meters;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final label = metersLabel(meters, signed: true);
    final i = label.lastIndexOf(' ');
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: label.substring(0, i),
            style: num2(size: 34, color: color),
          ),
          TextSpan(
            text: label.substring(i),
            style: num2(size: 16, color: color),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.child, required this.onTap, required this.tooltip});
  final Widget child;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 48, height: 48, child: Center(child: child)),
        ),
      ),
    );
  }
}
