import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/models/touring.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../route/location_picker_screen.dart';
import 'touring_tile.dart';

class CreateTouringScreen extends ConsumerStatefulWidget {
  const CreateTouringScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<CreateTouringScreen> createState() => _CreateTouringScreenState();
}

class _CreateTouringScreenState extends ConsumerState<CreateTouringScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _province = TextEditingController();
  final _city = TextEditingController();
  final _capacity = TextEditingController();
  DateTime? _startAt;
  Place? _meeting;
  Place? _destination;
  bool _public = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _description, _province, _city, _capacity]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _startAt ?? now.add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 6, minute: 0));
    if (time == null) return;
    setState(() => _startAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _pick({required bool start}) async {
    final picked = await LocationPickerScreen.open(
      context,
      title: start ? 'Titik kumpul' : 'Tujuan',
      initial: start ? _meeting : (_destination ?? _meeting),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _meeting = picked.place;
      } else {
        _destination = picked.place;
        // Wilayah touring diisi otomatis dari tujuan kalau masih kosong.
        if (_province.text.isEmpty && picked.province != null) _province.text = picked.province!;
        if (_city.text.isEmpty && picked.city != null) _city.text = picked.city!;
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final id = await runAction(
      context,
      () => ref
          .read(touringRepositoryProvider)
          .create(
            groupId: widget.groupId,
            name: _name.text.trim(),
            description: _description.text.trim(),
            startAt: _startAt,
            meetingPoint: _meeting,
            destination: _destination,
            province: text(_province),
            city: text(_city),
            capacity: int.tryParse(_capacity.text.trim()),
            visibility: _public ? 'public' : 'group',
          ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (id != null) context.pushReplacement(Routes.touring(id));
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: const Text('Touring baru')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nama touring'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
            ),
            gap,
            TextFormField(
              controller: _description,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Deskripsi'),
            ),
            gap,
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              tileColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              leading: const Icon(Icons.event_rounded),
              title: Text(_startAt == null ? 'Tanggal & jam berangkat' : touringDateFormat.format(_startAt!)),
              onTap: _pickDate,
            ),
            gap,
            _PlaceField(
              icon: Icons.flag_outlined,
              label: 'Titik kumpul',
              place: _meeting,
              onTap: () => _pick(start: true),
            ),
            gap,
            _PlaceField(
              icon: Icons.place_outlined,
              label: 'Tujuan',
              place: _destination,
              onTap: () => _pick(start: false),
            ),
            gap,
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _province,
                    decoration: const InputDecoration(labelText: 'Provinsi'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    decoration: const InputDecoration(labelText: 'Kota/Kab.'),
                  ),
                ),
              ],
            ),
            gap,
            TextFormField(
              controller: _capacity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Kapasitas peserta (opsional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _public,
              onChanged: (v) => setState(() => _public = v),
              title: const Text('Tampilkan di Jelajah'),
              subtitle: const Text('Rider di luar grup bisa melihat dan ikut'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Menyimpan…' : 'Simpan sebagai draft'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceField extends StatelessWidget {
  const _PlaceField({required this.icon, required this.label, required this.place, required this.onTap});

  final IconData icon;
  final String label;
  final Place? place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      tileColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      leading: Icon(icon),
      title: Text(place?.name ?? label),
      subtitle: place == null ? const Text('Pilih di peta') : Text(label),
      trailing: const Icon(Icons.map_outlined),
      onTap: onTap,
    );
  }
}
