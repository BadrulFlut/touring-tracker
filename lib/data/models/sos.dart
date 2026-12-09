import 'package:flutter/material.dart';

import 'parse.dart';

enum SosType {
  breakdown('breakdown', 'Mogok / ban bocor', Icons.build_rounded),
  accident('accident', 'Kecelakaan', Icons.car_crash_rounded),
  medical('medical', 'Butuh bantuan medis', Icons.medical_services_rounded),
  lost('lost', 'Tertinggal / terpisah', Icons.wrong_location_rounded),
  other('other', 'Butuh bantuan', Icons.sos_rounded);

  const SosType(this.value, this.label, this.icon);
  final String value;
  final String label;
  final IconData icon;

  static SosType parse(Object? v) => values.firstWhere((t) => t.value == v, orElse: () => other);
}

class SosAlert {
  const SosAlert({
    required this.id,
    required this.uid,
    required this.name,
    required this.type,
    this.note,
    this.lat,
    this.lng,
    this.createdAt,
    this.notifiedCount,
    this.recipientIds = const [],
  });

  final String id;
  final String uid;
  final String name;
  final SosType type;
  final String? note;
  final double? lat;
  final double? lng;
  final DateTime? createdAt;

  /// Diisi Cloud Function setelah notifikasi terkirim; null = belum diproses.
  final int? notifiedCount;
  final List<String> recipientIds;

  bool get hasLocation => lat != null && lng != null;

  static SosAlert fromMap(Map<String, Object?> m) => SosAlert(
        id: m['id'] as String,
        uid: (m['uid'] as String?) ?? '',
        name: (m['name'] as String?) ?? 'Anggota',
        type: SosType.parse(m['type']),
        note: m['note'] as String?,
        lat: asDouble(m['lat']),
        lng: asDouble(m['lng']),
        createdAt: asDate(m['createdAt']),
        notifiedCount: asInt(m['notifiedCount']),
        recipientIds: asStringList(m['recipientIds']),
      );
}

enum SosTargetMode {
  groupAdmins('group_admins', 'Admin grup', 'Pemilik & admin grup (bawaan)'),
  touringAdmins('touring_admins', 'Admin touring', 'Pembuat & admin touring ini'),
  participants('participants', 'Semua peserta touring', 'Setiap rider yang ikut touring ini'),
  groupMembers('group_members', 'Semua anggota grup', 'Termasuk yang tidak ikut touring'),
  custom('custom', 'Pilih orang tertentu', 'Hanya anggota yang Anda pilih');

  const SosTargetMode(this.value, this.label, this.description);
  final String value;
  final String label;
  final String description;

  static SosTargetMode parse(Object? v) => values.firstWhere((t) => t.value == v, orElse: () => groupAdmins);
}

class SosTargets {
  const SosTargets({this.mode = SosTargetMode.groupAdmins, this.uids = const []});
  final SosTargetMode mode;
  final List<String> uids;

  static SosTargets fromRaw(Object? raw) {
    final m = asMap(raw);
    return SosTargets(mode: SosTargetMode.parse(m['mode']), uids: asStringList(m['uids']));
  }
}
