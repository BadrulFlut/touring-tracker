import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/router/app_router.dart';
import '../../data/models/touring.dart';
import '../../shared/widgets/status_chip.dart';

final touringDateFormat = DateFormat('EEE, d MMM yyyy · HH:mm', 'id_ID');

class TouringTile extends StatelessWidget {
  const TouringTile({super.key, required this.touring, this.showGroup = false});

  final Touring touring;
  final bool showGroup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.touring(touring.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      touring.name,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  StatusChip(touring.status),
                ],
              ),
              if (showGroup && touring.groupName.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(touring.groupName, style: muted),
              ],
              const SizedBox(height: 10),
              if (touring.startAt != null)
                _Line(icon: Icons.event_rounded, text: touringDateFormat.format(touring.startAt!)),
              if (touring.meetingPoint != null || touring.destination != null)
                _Line(
                  icon: Icons.route_rounded,
                  text: '${touring.meetingPoint?.name ?? '?'}  →  ${touring.destination?.name ?? '?'}',
                ),
              _Line(
                icon: Icons.people_alt_rounded,
                text: touring.capacity == null
                    ? '${touring.participantIds.length} peserta'
                    : '${touring.participantIds.length}/${touring.capacity} peserta',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
