import 'package:flutter/material.dart';

import '../../shared/ui/map_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/models/group.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/widgets/async_value_view.dart';

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(myGroupsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Grup'),
        actions: [
          IconButton(
            tooltip: 'Gabung dengan kode',
            icon: const Icon(Icons.qr_code_2_rounded),
            onPressed: () => _showJoin(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreate(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Grup baru'),
      ),
      body: AsyncValueView(
        value: groups,
        data: (items) => items.isEmpty
            ? EmptyState(
                icon: Icons.groups_2_outlined,
                title: 'Belum ada grup',
                message: 'Buat grup touring baru, atau gabung pakai kode undangan dari teman.',
                action: OutlinedButton.icon(
                  onPressed: () => _showJoin(context, ref),
                  icon: const Icon(Icons.vpn_key_outlined),
                  label: const Text('Masukkan kode undangan'),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _GroupCard(group: items[i]),
              ),
      ),
    );
  }

  Future<void> _showCreate(BuildContext context, WidgetRef ref) async {
    final result = await showModalBottomSheet<_NewGroup>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CreateGroupSheet(),
    );
    if (result == null || !context.mounted) return;
    final id = await runAction(
      context,
      () => ref
          .read(groupRepositoryProvider)
          .create(
            name: result.name,
            description: result.description,
            visibility: result.isPublic ? 'public' : 'private',
          ),
    );
    if (id != null && context.mounted) context.push(Routes.group(id));
  }

  Future<void> _showJoin(BuildContext context, WidgetRef ref) async {
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _JoinGroupSheet(),
    );
    if (code == null || !context.mounted) return;
    final id = await runAction(
      context,
      () => ref.read(groupRepositoryProvider).joinByCode(code),
      success: 'Berhasil bergabung',
    );
    if (id != null && context.mounted) context.push(Routes.group(id));
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});
  final TouringGroup group;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Avatar2(name: group.name.isEmpty ? '?' : group.name, size: 48, ring: Colors.transparent),
        title: Text(group.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${group.memberIds.length} anggota · ${group.isPublic ? 'Publik' : 'Privat'}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(Routes.group(group.id)),
      ),
    );
  }
}

typedef _NewGroup = ({String name, String description, bool isPublic});

class _CreateGroupSheet extends StatefulWidget {
  const _CreateGroupSheet();

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  bool _public = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Grup baru', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama grup'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Deskripsi (opsional)'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _public,
            onChanged: (v) => setState(() => _public = v),
            title: const Text('Grup publik'),
            subtitle: const Text('Bisa ditemukan rider lain'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final name = _name.text.trim();
              if (name.isEmpty) return;
              Navigator.pop<_NewGroup>(context, (name: name, description: _description.text.trim(), isPublic: _public));
            },
            child: const Text('Buat grup'),
          ),
        ],
      ),
    );
  }
}

class _JoinGroupSheet extends StatefulWidget {
  const _JoinGroupSheet();

  @override
  State<_JoinGroupSheet> createState() => _JoinGroupSheetState();
}

class _JoinGroupSheetState extends State<_JoinGroupSheet> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Gabung grup', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            maxLength: 6,
            style: const TextStyle(fontSize: 24, letterSpacing: 6, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(hintText: 'KODE', counterText: ''),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              final code = _code.text.trim();
              if (code.length >= 4) Navigator.pop(context, code);
            },
            child: const Text('Gabung'),
          ),
        ],
      ),
    );
  }
}
