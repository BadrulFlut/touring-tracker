import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/models/group.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/widgets/async_value_view.dart';
import '../../shared/widgets/user_avatar.dart';
import '../tourings/touring_history_section.dart';
import '../tourings/touring_tile.dart';

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(groupProvider(groupId));
    final uid = ref.watch(currentUidProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(group.value?.name ?? 'Grup'),
        actions: [
          if (group.value != null && group.value!.ownerId != uid)
            IconButton(
              tooltip: 'Keluar grup',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () async {
                await runAction(context, () => ref.read(groupRepositoryProvider).leave(groupId));
                if (context.mounted) context.pop();
              },
            ),
        ],
      ),
      floatingActionButton: group.value?.isAdmin(uid) == true
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.newTouring(groupId)),
              icon: const Icon(Icons.add_road_rounded),
              label: const Text('Touring baru'),
            )
          : null,
      body: AsyncValueView(
        value: group,
        data: (g) => g == null
            ? const EmptyState(icon: Icons.search_off_rounded, title: 'Grup tidak ditemukan')
            : _GroupBody(group: g, isAdmin: g.isAdmin(uid)),
      ),
    );
  }
}

class _GroupBody extends ConsumerWidget {
  const _GroupBody({required this.group, required this.isAdmin});
  final TouringGroup group;
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tourings = ref.watch(groupTouringsProvider(group.id));
    final members = ref.watch(groupMembersProvider(group.id));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        if (group.description.isNotEmpty) ...[
          Text(group.description, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
        ],
        Card(
          child: ListTile(
            leading: const Icon(Icons.vpn_key_rounded),
            title: const Text('Kode undangan'),
            subtitle: Text(
              group.inviteCode,
              style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 4, fontWeight: FontWeight.w800),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.copy_rounded),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: group.inviteCode));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kode disalin')));
              },
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Touring', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        tourings.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: DotsLoader()),
          ),
          error: (e, _) => Text('$e'),
          data: (items) => items.isEmpty
              ? EmptyState(
                  compact: true,
                  icon: Icons.route_rounded,
                  title: 'Belum ada touring',
                  message: isAdmin ? 'Buat touring pertama untuk grup ini.' : 'Admin grup belum membuat touring.',
                )
              : Column(
                  children: [
                    for (final t in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TouringTile(touring: t),
                      ),
                  ],
                ),
        ),
        TouringHistorySection(groupId: group.id),
        const SizedBox(height: 16),
        Text(
          'Anggota (${group.memberIds.length})',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        members.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: DotsLoader()),
          ),
          error: (e, _) => Text('$e'),
          data: (users) => Column(
            children: [
              for (final u in users)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: UserAvatar(name: u.name, photoUrl: u.photoUrl),
                  title: Text(u.name),
                  subtitle: Text(
                    u.uid == group.ownerId
                        ? 'Pemilik'
                        : group.adminIds.contains(u.uid)
                        ? 'Admin'
                        : 'Anggota',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
