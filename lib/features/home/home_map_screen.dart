import 'dart:math' show Point;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../core/router/app_router.dart';
import '../../data/models/app_user.dart';
import '../../data/models/live_position.dart';
import '../../data/models/route.dart';
import '../../data/models/touring.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/map/map_style.dart';
import '../../shared/map/member_markers.dart';
import '../../shared/map/route_layer.dart';
import '../../shared/ui/map_ui.dart';
import '../tracking/tracking_controls.dart';

/// Layar pertama setelah login: peta penuh + touring yang relevan. Tanpa beranda.
class HomeMapScreen extends ConsumerStatefulWidget {
  const HomeMapScreen({super.key});

  @override
  ConsumerState<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends ConsumerState<HomeMapScreen> {
  MapLibreMapController? _map;
  RouteLayer? _routeLayer;
  MemberMarkers? _members;
  bool _styleReady = false;
  String? _selectedId;
  String? _drawnFor;

  @override
  void dispose() {
    _routeLayer?.dispose();
    super.dispose();
  }

  /// Touring yang ditampilkan: pilihan user, lalu yang sedang berlangsung, lalu yang paling dekat jadwalnya.
  Touring? _featured(List<Touring> list, String? uid) {
    if (list.isEmpty) return null;
    final picked = list.where((t) => t.id == _selectedId).firstOrNull;
    if (picked != null) return picked;
    final ongoing = list.where((t) => t.status == TouringStatus.ongoing).toList();
    if (ongoing.isNotEmpty) return ongoing.firstWhere((t) => t.isParticipant(uid), orElse: () => ongoing.first);
    final sorted = [...list]..sort((a, b) => (a.startAt ?? DateTime(2100)).compareTo(b.startAt ?? DateTime(2100)));
    return sorted.first;
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final tourings = ref.watch(myTouringsProvider);
    final list = tourings.value ?? const <Touring>[];
    final featured = _featured(list, uid);
    final live = featured?.status == TouringStatus.ongoing;
    final route = featured == null ? null : ref.watch(touringRouteProvider(featured.id)).value;
    final positions = !live
        ? const <LivePosition>[]
        : ref.watch(livePositionsProvider(featured!.id)).value ?? const <LivePosition>[];
    final members = featured == null
        ? const <AppUser>[]
        : ref.watch(groupMembersProvider(featured.groupId)).value ?? const <AppUser>[];
    final sharingId = ref.watch(activeTrackingProvider).value;

    // Gambar ulang rute & anggota bila data berubah.
    if (featured != null) {
      ref.listen(touringRouteProvider(featured.id), (_, next) => _draw(featured, next.value, force: true));
      if (live) ref.listen(livePositionsProvider(featured.id), (_, _) => _drawMembers(featured));
    }
    if (_styleReady && featured?.id != _drawnFor) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _draw(featured, route, force: true));
    }

    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFFE9E7E2),
      body: Stack(
        children: [
          Positioned.fill(
            child: MapLibreMap(
              styleString: mapStyleUrl,
              androidView: kAndroidMapView,
              initialCameraPosition: const CameraPosition(target: defaultCenter, zoom: 10),
              myLocationEnabled: true,
              compassEnabled: false,
              attributionButtonMargins: const Point(-100, -100),
              onMapCreated: (c) {
                _map = c;
                _routeLayer = RouteLayer(c);
                _members = MemberMarkers(c);
              },
              onStyleLoadedCallback: () {
                _styleReady = true;
                final f = _featured(ref.read(myTouringsProvider).value ?? const [], ref.read(currentUidProvider));
                _draw(f, f == null ? null : ref.read(touringRouteProvider(f.id)).value, force: true);
              },
            ),
          ),
          // Atas: pilihan grup/touring, status live, detail.
          Positioned(
            top: pad.top + 10,
            left: 16,
            right: 16,
            child: FadeSlideIn(
              offset: const Offset(0, -18),
              child: Row(
                children: [
                  Expanded(
                    child: _GroupPill(touring: featured, onTap: () => _pickTouring(list, featured)),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    child: live
                        ? Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: _LivePill(count: positions.where((p) => !p.isStale).length),
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (featured != null) ...[
                    const SizedBox(width: 8),
                    GlassIconButton(
                      tooltip: 'Detail touring',
                      onPressed: () => context.push(Routes.touring(featured.id)),
                      icon: const Icon(Icons.more_horiz_rounded, color: Ink2.ink),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // Bawah: kartu touring + navigasi.
          Positioned(
            left: 12,
            right: 12,
            bottom: pad.bottom + 14,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 420),
                  reverseDuration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(a),
                      child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(a), child: child),
                    ),
                  ),
                  layoutBuilder: (current, previous) =>
                      Stack(alignment: Alignment.bottomCenter, children: [...previous, ?current]),
                  child: tourings.isLoading && !tourings.hasValue
                      ? const _LoadingCard(key: ValueKey('loading'))
                      : featured == null
                      ? const _EmptyCard(key: ValueKey('empty'))
                      : _TouringCard(
                          key: ValueKey('t-${featured.id}'),
                          touring: featured,
                          route: route,
                          members: members,
                          uid: uid,
                          sharing: sharingId == featured.id,
                        ),
                ),
                const SizedBox(height: 12),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 120),
                  child: _BottomNav(onPlus: () => _showCreateSheet(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _draw(Touring? touring, TouringRoute? route, {bool force = false}) async {
    if (!_styleReady || _routeLayer == null || !mounted) return;
    if (!force && touring?.id == _drawnFor) return;
    _drawnFor = touring?.id;
    if (touring == null) {
      await _routeLayer!.clear();
      await _members?.render(const []);
      await _centerOnMe();
      return;
    }
    final points = [?touring.meetingPoint, ...touring.waypoints, ?touring.destination];
    await _routeLayer!.render(route: route, points: points);
    final map = _map;
    if (map != null && mounted) {
      await RouteLayer.fit(
        map,
        route: route,
        points: points,
        topPadding: MediaQuery.paddingOf(context).top + 90,
        bottomPadding: MediaQuery.sizeOf(context).height * 0.48,
      );
    }
    await _drawMembers(touring);
  }

  /// Tanpa touring: peta tetap tampil, berpusat di posisi kita.
  Future<void> _centerOnMe() async {
    final map = _map;
    if (map == null) return;
    try {
      final me = await map.requestMyLocationLatLng();
      if (me != null && mounted) {
        await map.animateCamera(CameraUpdate.newLatLngZoom(me, 13.5), duration: const Duration(milliseconds: 900));
      }
    } catch (_) {
      // Lokasi belum tersedia — biarkan pusat default.
    }
  }

  Future<void> _drawMembers(Touring touring) async {
    if (!_styleReady || _members == null || !mounted) return;
    if (touring.status != TouringStatus.ongoing) {
      await _members!.render(const []);
      return;
    }
    final positions = ref.read(livePositionsProvider(touring.id)).value ?? const <LivePosition>[];
    final users = {
      for (final m in ref.read(groupMembersProvider(touring.groupId)).value ?? const <AppUser>[]) m.uid: m,
    };
    final me = ref.read(currentUidProvider);
    await _members!.render([
      for (final p in positions)
        if (p.uid != me)
          MemberMarker(
            uid: p.uid,
            lat: p.lat,
            lng: p.lng,
            name: users[p.uid]?.name ?? 'Rider',
            photoUrl: users[p.uid]?.photoUrl,
            color: roleColor(touring.roleOf(p.uid)),
            heading: p.moving ? p.heading : null,
            stale: p.isStale,
          ),
    ]);
  }

  Future<void> _pickTouring(List<Touring> list, Touring? current) async {
    if (list.length <= 1) {
      context.push(current == null ? Routes.groups : Routes.group(current.groupId));
      return;
    }
    final id = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text('Pilih touring', style: num2(size: 26, weight: FontWeight.w500)),
            ),
            for (final t in list)
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                tileColor: t.id == current?.id ? Ink2.soft : null,
                leading: Avatar2(
                  name: t.groupName,
                  color: t.status == TouringStatus.ongoing ? Ink2.accent : Ink2.ink,
                  size: 40,
                ),
                title: Text(t.name, style: ui2(size: 16, weight: FontWeight.w700)),
                subtitle: Text('${t.groupName} · ${_when(t)}', style: ui2(size: 13, color: Ink2.muted)),
                onTap: () => Navigator.pop(ctx, t.id),
              ),
          ],
        ),
      ),
    );
    if (id != null && mounted) setState(() => _selectedId = id);
  }

  void _showCreateSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) {
        Widget item(IconData icon, String title, String sub, String location) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          leading: Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(color: Ink2.soft, shape: BoxShape.circle),
            child: Icon(icon, color: Ink2.ink),
          ),
          title: Text(title, style: ui2(size: 17, weight: FontWeight.w700)),
          subtitle: Text(sub, style: ui2(size: 13, color: Ink2.muted)),
          onTap: () {
            Navigator.pop(ctx);
            context.push(location);
          },
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              item(Icons.add_road_rounded, 'Buat touring', 'Pilih grup, lalu atur jadwal dan rute', Routes.groups),
              item(Icons.group_add_rounded, 'Buat atau gabung grup', 'Pakai kode undangan dari admin', Routes.groups),
              item(
                Icons.travel_explore_rounded,
                'Jelajah touring publik',
                'Cari touring terbuka di sekitarmu',
                Routes.discover,
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }
}

String _when(Touring t) {
  final s = t.startAt;
  if (t.status == TouringStatus.ongoing) return 'sedang berlangsung';
  if (s == null) return t.status.label;
  final now = DateTime.now();
  final day = DateTime(s.year, s.month, s.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  final time = DateFormat('HH:mm').format(s);
  if (diff == 0) return 'hari ini · $time';
  if (diff == 1) return 'besok · $time';
  return '${DateFormat('EEE d MMM', 'id_ID').format(s)} · $time';
}

class _GroupPill extends StatelessWidget {
  const _GroupPill({required this.touring, required this.onTap});
  final Touring? touring;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = touring?.groupName.isNotEmpty == true ? touring!.groupName : 'Touring Tracker';
    return Glass(
      height: 48,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Avatar2(name: name, size: 36, ring: Colors.transparent),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui2(size: 15, weight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded, color: Ink2.ink, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Glass(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: Ink2.ok,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Ink2.ok.withValues(alpha: 0.3), spreadRadius: 4)],
            ),
          ),
          const SizedBox(width: 10),
          Text('Live', style: ui2(size: 15, weight: FontWeight.w800)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(color: Ink2.ink, borderRadius: BorderRadius.circular(99)),
            child: Text('$count', style: num2(size: 13, color: Colors.white, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _TouringCard extends ConsumerWidget {
  const _TouringCard({
    super.key,
    required this.touring,
    required this.route,
    required this.members,
    required this.uid,
    required this.sharing,
  });
  final Touring touring;
  final TouringRoute? route;
  final List<AppUser> members;
  final String? uid;
  final bool sharing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = touring;
    final ongoing = t.status == TouringStatus.ongoing;
    final participant = t.isParticipant(uid);
    final admin = t.isAdmin(uid);
    final from = t.meetingPoint?.name;
    final to = t.destination?.name;
    final title = (from != null && to != null) ? '$from → $to' : t.name;
    final summary = route?.summary ?? t.routeSummary;
    final riders = [
      for (final id in t.participantIds)
        if (members.where((m) => m.uid == id).firstOrNull case final m?)
          (name: m.name, photoUrl: m.photoUrl, color: roleColor(t.roleOf(id))),
    ];

    final ({String label, IconData icon, Future<void> Function()? run}) action;
    if (ongoing && participant) {
      action = (
        label: sharing ? 'Lanjut riding' : 'Mulai riding',
        icon: Icons.play_arrow_rounded,
        run: () => _ride(context, ref),
      );
    } else if (!ongoing && admin && t.status.nextOptions.contains(TouringStatus.ongoing)) {
      action = (label: 'Mulai touring', icon: Icons.flag_rounded, run: () => _startTouring(context, ref));
    } else if (!participant && t.canJoin) {
      action = (
        label: 'Gabung touring',
        icon: Icons.person_add_alt_1_rounded,
        run: () =>
            runAction(context, () => ref.read(touringRepositoryProvider).join(t.id), success: 'Kamu ikut touring ini'),
      );
    } else if (ongoing) {
      action = (label: 'Lihat rombongan', icon: Icons.map_rounded, run: () async => context.push(Routes.live(t.id)));
    } else {
      action = (label: 'Menunggu dimulai', icon: Icons.schedule_rounded, run: null);
    }

    return GestureDetector(
      onTap: () => context.push(Routes.touring(t.id)),
      child: MapCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(ongoing ? Icons.sensors_rounded : Icons.trending_up_rounded, size: 20, color: Ink2.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ongoing ? 'Sedang berlangsung · ${t.name}' : 'Touring ${_when(t)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui2(size: 14, weight: FontWeight.w800, color: Ink2.muted),
                  ),
                ),
                const SizedBox(width: 8),
                AvatarStack(items: riders, size: 32),
              ],
            ),
            const SizedBox(height: 12),
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: num2(size: 28, height: 1.1)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 18,
              runSpacing: 4,
              children: [
                if (summary != null) _Stat(value: (summary.distanceM / 1000).toStringAsFixed(0), unit: 'km'),
                if (summary != null)
                  summary.durationS >= 3600
                      ? _Stat(value: (summary.durationS / 3600).toStringAsFixed(1).replaceAll('.', ','), unit: 'jam')
                      : _Stat(value: (summary.durationS / 60).round().toString(), unit: 'menit'),
                _Stat(value: '${t.participantIds.length}', unit: 'rider'),
                if (summary == null)
                  Text(
                    'Rute belum diatur',
                    style: ui2(size: 15, weight: FontWeight.w700, color: Ink2.muted),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Pressable(
              onTap: action.run,
              child: SizedBox(
                width: double.infinity,
                height: 64,
                child: FilledButton(
                  onPressed: action.run,
                  style: FilledButton.styleFrom(
                    backgroundColor: Ink2.accent,
                    disabledBackgroundColor: Ink2.soft,
                    disabledForegroundColor: Ink2.muted,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(action.icon, size: 26),
                      const SizedBox(width: 10),
                      Text(
                        action.label,
                        style: ui2(
                          size: 19,
                          weight: FontWeight.w800,
                          color: action.run == null ? Ink2.muted : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _ride(BuildContext context, WidgetRef ref) async {
    if (!sharing) await startSharing(context, ref, touring.id);
    if (context.mounted) context.push(Routes.ride(touring.id));
  }

  Future<void> _startTouring(BuildContext context, WidgetRef ref) async {
    await runAction(
      context,
      () => ref.read(touringRepositoryProvider).setStatus(touring.id, TouringStatus.ongoing),
      success: 'Touring dimulai',
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.unit});
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: value, style: num2(size: 18)),
        TextSpan(
          text: ' $unit',
          style: ui2(size: 15, weight: FontWeight.w700, color: const Color(0xFF444444)),
        ),
      ],
    ),
  );
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({super.key});

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: Ink2.soft, borderRadius: BorderRadius.circular(10)),
    );
    return MapCard(
      child: _Shimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(180, 14),
            const SizedBox(height: 16),
            bar(260, 26),
            const SizedBox(height: 8),
            bar(200, 26),
            const SizedBox(height: 14),
            bar(150, 16),
            const SizedBox(height: 18),
            Container(
              height: 64,
              decoration: BoxDecoration(color: Ink2.soft, borderRadius: BorderRadius.circular(22)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kilau bergerak di atas kerangka saat memuat.
class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.child});
  final Widget child;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          colors: const [Ink2.soft, Colors.white, Ink2.soft],
          stops: const [0.35, 0.5, 0.65],
          begin: Alignment(-1.6 + _c.value * 3.2, 0),
          end: Alignment(-0.6 + _c.value * 3.2, 0),
        ).createShader(r),
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({super.key});

  @override
  Widget build(BuildContext context) {
    return MapCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const EmptyIllustration(icon: Icons.two_wheeler_rounded, size: 92),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Belum ada touring', style: num2(size: 26, height: 1.1)),
                    const SizedBox(height: 6),
                    Text(
                      'Gabung grup lewat kode undangan atau buat grup sendiri.',
                      style: ui2(size: 14, weight: FontWeight.w500, color: Ink2.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Pressable(
                  onTap: () {},
                  child: SizedBox(
                    height: 60,
                    child: FilledButton(
                      onPressed: () => context.push(Routes.groups),
                      style: FilledButton.styleFrom(
                        backgroundColor: Ink2.ink,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                      ),
                      child: Text(
                        'Buka grup',
                        style: ui2(size: 17, weight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Pressable(
                  onTap: () {},
                  child: SizedBox(
                    height: 60,
                    child: FilledButton(
                      onPressed: () => context.push(Routes.discover),
                      style: FilledButton.styleFrom(
                        backgroundColor: Ink2.soft,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                      ),
                      child: Text('Jelajah', style: ui2(size: 17, weight: FontWeight.w800)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Navigasi pill mengambang + tombol tambah.
class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.onPlus});
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String label, {bool on = false, String? to}) => Expanded(
      child: Pressable(
        onTap: to == null ? null : () {},
        scale: 0.92,
        child: Material(
          color: on ? Ink2.ink : Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: to == null ? null : () => context.push(to),
            child: SizedBox(
              height: 56,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: on ? Colors.white : const Color(0xFF333333)),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: ui2(size: 11, weight: FontWeight.w700, color: on ? Colors.white : const Color(0xFF333333)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Glass(
            height: 68,
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                item(Icons.explore_rounded, 'Peta', on: true),
                item(Icons.groups_rounded, 'Grup', to: Routes.groups),
                item(Icons.history_rounded, 'Riwayat', to: Routes.tourings),
                item(Icons.person_rounded, 'Profil', to: Routes.profile),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Pressable(
          onTap: onPlus,
          scale: 0.9,
          child: GlassIconButton(
            size: 68,
            tooltip: 'Buat atau gabung',
            onPressed: onPlus,
            icon: const Icon(Icons.add_rounded, size: 28, color: Ink2.ink),
          ),
        ),
      ],
    );
  }
}
