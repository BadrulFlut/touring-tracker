/// Status interkom offline (POC voice note lewat Nearby Connections).
class IntercomPeer {
  const IntercomPeer({required this.uid, required this.name});
  final String uid;
  final String name;
}

class IntercomEvent {
  const IntercomEvent({
    required this.id,
    required this.name,
    required this.duration,
    required this.at,
    required this.hops,
    required this.mine,
  });
  final String id;
  final String name;
  final Duration duration;
  final DateTime at;

  /// 0 = langsung dari pengirim, 1+ = diteruskan HP lain.
  final int hops;
  final bool mine;
}

class IntercomState {
  const IntercomState({
    this.active = false,
    this.touringId,
    this.peers = const [],
    this.nearby = 0,
    this.talking = false,
    this.mic,
    this.playing,
    this.events = const [],
    this.error,
    this.diag = const [],
  });

  final bool active;
  final String? touringId;
  final List<IntercomPeer> peers;

  /// HP dengan touring sama yang terlihat (belum tentu tersambung).
  final int nearby;
  final bool talking;

  /// Mik yang dipakai saat bicara: nama earbuds/headset, null = mik HP.
  final String? mic;

  /// Nama rider yang voice note-nya sedang diputar.
  final String? playing;
  final List<IntercomEvent> events;
  final String? error;

  /// Catatan diagnosa koneksi (terbaru di atas).
  final List<String> diag;

  static IntercomState fromRaw(Object? raw) {
    if (raw is! Map) return const IntercomState();
    final peers = (raw['peers'] as List? ?? const [])
        .whereType<Map>()
        .map((p) => IntercomPeer(uid: '${p['uid']}', name: '${p['name']}'))
        .toList();
    final events = (raw['events'] as List? ?? const []).whereType<Map>().map((e) {
      return IntercomEvent(
        id: '${e['id']}',
        name: '${e['name']}',
        duration: Duration(milliseconds: (e['durationMs'] as num?)?.toInt() ?? 0),
        at: DateTime.fromMillisecondsSinceEpoch((e['at'] as num?)?.toInt() ?? 0),
        hops: (e['hops'] as num?)?.toInt() ?? 0,
        mine: e['mine'] == true,
      );
    }).toList();
    return IntercomState(
      active: raw['active'] == true,
      touringId: raw['touringId'] as String?,
      peers: peers,
      nearby: (raw['nearby'] as num?)?.toInt() ?? 0,
      talking: raw['talking'] == true,
      mic: raw['mic'] as String?,
      playing: raw['playing'] as String?,
      events: events,
      error: raw['error'] as String?,
      diag: (raw['diag'] as List? ?? const []).map((e) => '$e').toList(),
    );
  }
}
