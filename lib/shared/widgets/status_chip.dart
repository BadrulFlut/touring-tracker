import 'package:flutter/material.dart';

import '../../data/models/touring.dart';

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final TouringStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (status) {
      TouringStatus.ongoing => (Colors.green.shade600, Colors.white),
      TouringStatus.open || TouringStatus.ready => (scheme.primaryContainer, scheme.onPrimaryContainer),
      TouringStatus.cancelled => (scheme.errorContainer, scheme.onErrorContainer),
      _ => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(
        status.label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}
