import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../core/native/app_failure.dart';
import '../../data/models/app_user.dart';
import '../../data/models/live_position.dart';
import '../../data/models/route.dart';
import '../../data/models/touring.dart';
import '../../data/providers.dart';
import '../intercom/intercom_widgets.dart';
import '../../shared/map/map_style.dart';
import '../../shared/map/member_markers.dart';
import '../../shared/map/nav_puck.dart';
import '../../shared/map/route_layer.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../data/models/sos.dart';
import '../sos/sos_widgets.dart';
import 'mock_convoy.dart';
import 'route_progress.dart';
import 'tracking_controls.dart';
import 'convoy.dart';
import 'convoy_screen.dart';
import '../../shared/ui/map_ui.dart';
import '../../shared/feedback.dart';

/// Kamera mode navigasi: dekat (~skala jalan) dan miring.
const _navZoom = 17.5;
const _navTilt = 55.0;

class LiveMapScreen extends ConsumerStatefulWidget {
  const LiveMapScreen({super.key, required this.touringId, this.ride = false});
  final String touringId;

  /// Langsung masuk mode riding; keluar riding = kembali ke layar sebelumnya.
  final bool ride;

  @override
  ConsumerState<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends ConsumerState<LiveMapScreen> {
  MapLibreMapController? _map;
  RouteLayer? _routeLayer;
  NavPuck? _puck;
  bool _styleReady = false;
  bool _fittedOnce = false;
  MemberMarkers? _members;

  // Simulasi rombongan (debug): rider palsu + posisi saya bergerak di sepanjang rute.
  MockConvoy? _mock;
  StreamSubscription<MockFrame>? _mockSub;

  // Navigasi: posisi & arah dari native, kamera digerakkan manual.
  StreamSubscription<DeviceHeading>? _headingSub;
  DeviceHeading? _me;
  bool get _navigating => _headingSub != null;
  bool _following = false;
  RouteProgress? _progress;

  final _convoy = ValueNotifier(const Convoy(entries: [], total: 0));
  final _sheetExtent = ValueNotifier<double?>(null);

  late final _intercom = ref.read(intercomRepositoryProvider);

  /// Interkom menyala otomatis di mode riding; izinnya diminta di sini (setelah izin lokasi)
  /// supaya HP ini langsung terlihat oleh rider lain tanpa harus menekan tombol mik dulu.
  Future<void> _startIntercom() async {
    try {
      var ok = await _intercom.granted();
      if (!ok && mounted) ok = await _intercom.requestPermissions();
      if (ok && mounted) await _intercom.start(widget.touringId);
    } catch (_) {
      // POC: kegagalan interkom tidak boleh mengganggu navigasi.
    }
  }

  @override
  void initState() {
    super.initState();
    _intercom; // ambil repo sekarang supaya aman dipakai di dispose
    if (widget.ride) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startNavigation());
    }
  }

  @override
  void dispose() {
    unawaited(_intercom.stop());
    _routeLayer?.dispose();
    _convoy.dispose();
    _sheetExtent.dispose();
    _headingSub?.cancel();
    _mockSub?.cancel();
    _mock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final touring = ref.watch(touringProvider(widget.touringId)).value;
    final uid = ref.watch(currentUidProvider);
    final positions = _withMock(
      ref.watch(livePositionsProvider(widget.touringId)).value ?? const <LivePosition>[],
      uid,
    );
    final route = ref.watch(touringRouteProvider(widget.touringId)).value;
    final members = touring == null
        ? const []
        : ref.watch(groupMembersProvider(touring.groupId)).value ?? const <AppUser>[];
    final names = <String, String>{
      for (final m in members) m.uid: m.name,
      for (final r in MockConvoy.riders) r.uid: r.name,
    };
    final sharing = ref.watch(activeTrackingProvider).value == widget.touringId;
    // Tinggi minimum sheet cukup untuk judul (+ tombol bagikan) di atas navigasi sistem.
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetMin = ((sharing ? 76.0 : 148.0) + MediaQuery.paddingOf(context).bottom) / screenH;
    final convoy = Convoy.build(
      touring: touring,
      route: route,
      positions: positions,
      users: {for (final m in members) m.uid: m},
      myUid: uid,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _convoy.value = convoy;
    });
    final sos = ref.watch(activeSosProvider(widget.touringId)).value ?? const <SosAlert>[];

    ref.listen(touringRouteProvider(widget.touringId), (_, next) => _drawRoute(next.value, touring));
    ref.listen(livePositionsProvider(widget.touringId), (_, _) => _refreshMarkers());
    ref.listen(activeSosProvider(widget.touringId), (_, _) => _refreshMarkers());
    final canSos = touring != null && (touring.isParticipant(uid) || touring.isAdmin(uid));
    ref.listen(groupMembersProvider(touring?.groupId ?? ''), (_, _) => _refreshMarkers());

    return PopScope(
      canPop: widget.ride || !_navigating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !widget.ride) _stopNavigation();
      },
      child: Scaffold(
        appBar: _navigating
            ? null
            : AppBar(
                title: Text(touring?.name ?? 'Peta rombongan'),
                actions: [
                  if (kDebugMode)
                    IconButton(
                      tooltip: _mock == null ? 'Simulasi rombongan' : 'Hentikan simulasi',
                      icon: Icon(_mock == null ? Icons.science_outlined : Icons.science_rounded),
                      color: _mock == null ? null : Theme.of(context).colorScheme.primary,
                      onPressed: _toggleMock,
                    ),
                  IconButton(
                    tooltip: 'Lihat semua',
                    icon: const Icon(Icons.fit_screen_rounded),
                    onPressed: () => _fitAll(positions, route: route, touring: touring),
                  ),
                ],
              ),
        body: Stack(
          children: [
            // Sentuhan jari di peta menghentikan mode ikuti (seperti Google Maps).
            Listener(
              onPointerDown: (_) {
                if (_navigating && _following) {
                  setState(() => _following = false);
                }
              },
              child: MapLibreMap(
                styleString: mapStyleUrl,
                androidView: kAndroidMapView,
                initialCameraPosition: const CameraPosition(target: defaultCenter, zoom: 11),
                myLocationEnabled: sharing && !_navigating,
                compassEnabled: !_navigating,
                onMapCreated: (c) {
                  _map = c;
                  _routeLayer = RouteLayer(c);
                  _puck = NavPuck(c);
                  _members = MemberMarkers(c);
                },
                onStyleLoadedCallback: () async {
                  _styleReady = true;
                  await _drawRoute(ref.read(touringRouteProvider(widget.touringId)).value, touring);
                  _refreshMarkers();
                },
              ),
            ),
            if (_navigating) ...[
              // Gradasi merah tipis saat ada SOS.
              if (sos.isNotEmpty)
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment(0, -0.2),
                          colors: [Color(0x2EFF3B30), Color(0x00FF3B30)],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 10,
                left: 16,
                right: 16,
                child: _RideHud(
                  progress: _progress,
                  heading: _me,
                  hasRoute: route != null,
                  destination: touring?.destination?.name,
                ),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 94,
                left: 16,
                right: 80,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _ConvoyChip(convoy: convoy, sosCount: sos.length),
                ),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 94,
                right: 16,
                child: Column(
                  children: [
                    GlassIconButton(
                      tooltip: 'Selesai riding',
                      onPressed: _finishRide,
                      icon: const Icon(Icons.close_rounded, color: Ink2.ink),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 10),
                      GlassIconButton(
                        tooltip: _mock == null ? 'Simulasi rombongan' : 'Hentikan simulasi',
                        onPressed: _toggleMock,
                        icon: Icon(
                          _mock == null ? Icons.science_outlined : Icons.science_rounded,
                          color: _mock == null ? Ink2.ink : Ink2.accent,
                        ),
                      ),
                    ],
                    if (!_following) ...[
                      const SizedBox(height: 10),
                      GlassIconButton(
                        tooltip: 'Ikuti posisi saya',
                        onPressed: () {
                          setState(() => _following = true);
                          _followCamera(animate: true);
                        },
                        icon: const Icon(Icons.navigation_rounded, color: Ink2.ink),
                      ),
                    ],
                  ],
                ),
              ),
              // Interkom offline (POC): status + tahan-untuk-bicara, di atas bar bawah.
              if (sos.isEmpty && touring != null)
                Positioned(
                  left: 12,
                  right: 16,
                  bottom: MediaQuery.paddingOf(context).bottom + 14 + 92 + 14,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Flexible(child: IntercomChip()),
                      const Spacer(),
                      PushToTalkButton(touringId: widget.touringId),
                    ],
                  ),
                ),
              Positioned(
                left: 12,
                right: 12,
                bottom: MediaQuery.paddingOf(context).bottom + 14,
                child: sos.isNotEmpty && touring != null
                    ? _SosCard(alert: sos.last, touring: touring, uid: uid, convoy: convoy, onFocus: _focusSos)
                    : _RideBar(
                        progress: _progress,
                        summary: route?.summary,
                        onConvoy: _openConvoy,
                        onSos: canSos ? () => showSendSosSheet(context, ref, touring) : null,
                      ),
              ),
            ] else ...[
              if (touring != null)
                Positioned(
                  top: 8,
                  left: 12,
                  right: 12,
                  child: ActiveSosBanner(touring: touring, onFocus: _focusSos),
                ),
              // Tombol mengambang menempel di atas tepi sheet, ikut naik-turun, dan memudar saat sheet dibuka lebar.
              ValueListenableBuilder<double?>(
                valueListenable: _sheetExtent,
                builder: (context, extent, _) {
                  final h = MediaQuery.sizeOf(context).height;
                  final e = extent ?? sheetMin;
                  final bottom = e * h + 16;
                  final hide = e > 0.5;
                  return Positioned.fill(
                    child: IgnorePointer(
                      ignoring: hide,
                      child: AnimatedOpacity(
                        opacity: hide ? 0 : 1,
                        duration: const Duration(milliseconds: 180),
                        child: Stack(
                          children: [
                            if (canSos)
                              Positioned(
                                left: 16,
                                bottom: bottom,
                                child: SosButton(onPressed: () => showSendSosSheet(context, ref, touring)),
                              ),
                            Positioned(
                              right: 16,
                              bottom: bottom,
                              child: FloatingActionButton.extended(
                                heroTag: 'nav',
                                onPressed: _startNavigation,
                                icon: const Icon(Icons.navigation_rounded),
                                label: const Text('Navigasi'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (n) {
                  _sheetExtent.value = n.extent;
                  return false;
                },
                child: DraggableScrollableSheet(
                  initialChildSize: sheetMin,
                  minChildSize: sheetMin,
                  maxChildSize: 0.7,
                  snap: true,
                  snapSizes: [if (0.4 > sheetMin) 0.4],
                  builder: (context, controller) => _MemberSheet(
                    controller: controller,
                    positions: positions,
                    names: names,
                    touring: touring,
                    me: positions.where((p) => p.uid == uid).firstOrNull,
                    sharing: sharing,
                    onStartSharing: () => startSharing(context, ref, widget.touringId),
                    onFocus: (p) => _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(p.lat, p.lng), 15)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Tutup mode riding; tawarkan berhenti berbagi lokasi bila masih aktif.
  Future<void> _finishRide() async {
    final sharing = ref.read(activeTrackingProvider).value == widget.touringId;
    if (!sharing) return _stopNavigation();
    final stop = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Selesai riding?', style: num2(size: 30, weight: FontWeight.w500)),
              const SizedBox(height: 8),
              Text(
                'Lokasimu masih dibagikan ke rombongan. Hentikan kalau kamu sudah sampai atau berpisah.',
                style: ui2(size: 15, color: Ink2.muted, height: 1.4),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 60,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: Ink2.ink,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: Text(
                    'Berhenti bagikan lokasi',
                    style: ui2(size: 17, weight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 60,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: FilledButton.styleFrom(
                    backgroundColor: Ink2.soft,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: Text('Tutup peta, tetap bagikan', style: ui2(size: 17, weight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (stop == null || !mounted) return;
    if (stop) await ref.read(trackingRepositoryProvider).stop();
    await _stopNavigation();
  }

  Future<void> _openConvoy() async {
    final picked = await ConvoyScreen.open(context, _convoy);
    if (picked == null || !mounted) return;
    final p = _convoy.value.entries.where((e) => e.uid == picked).firstOrNull?.position;
    if (p == null) return;
    setState(() => _following = false);
    _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(p.lat, p.lng), 16.5));
  }

  void _focusSos(SosAlert alert) {
    if (!alert.hasLocation) return;
    if (_navigating) setState(() => _following = false);
    _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(alert.lat!, alert.lng!), 16.5));
  }

  /// Posisi asli + rider simulasi; posisi saya diganti posisi simulasi.
  List<LivePosition> _withMock(List<LivePosition> real, String? uid) {
    final frame = _mock?.last;
    if (frame == null) return real;
    final me = frame.me;
    return [
      for (final p in real)
        if (p.uid != uid) p,
      if (uid != null)
        LivePosition(
          uid: uid,
          lat: me.lat,
          lng: me.lng,
          updatedAt: DateTime.now(),
          heading: me.bearing,
          speed: me.speed,
          moving: true,
        ),
      ...frame.riders,
    ];
  }

  Future<void> _toggleMock() async {
    if (_mock != null) {
      if (_navigating) await _stopNavigation(exit: false);
      await _mockSub?.cancel();
      _mock!.dispose();
      setState(() {
        _mock = null;
        _mockSub = null;
      });
      _refreshMarkers();
      return;
    }
    final route = ref.read(touringRouteProvider(widget.touringId)).value;
    if (route == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Simulasi butuh rute touring.')));
      return;
    }
    final wasRiding = _navigating;
    if (_navigating) await _stopNavigation(exit: false);
    final mock = MockConvoy(route);
    setState(() {
      _mock = mock;
      _mockSub = mock.frames.listen((_) {
        if (!mounted) return;
        setState(() {});
        _refreshMarkers();
      });
    });
    mock.start();
    if (wasRiding) {
      await _startNavigation();
    } else if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Simulasi rombongan berjalan. Tekan Navigasi untuk ikut.')));
    }
  }

  Future<void> _startNavigation() async {
    final mock = _mock;
    final status = mock != null ? null : await ref.read(trackingRepositoryProvider).requestPermissions();
    if (!mounted) return;
    if (status != null && !status.location) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Izin lokasi diperlukan untuk navigasi.')));
      return;
    }
    if (widget.ride) unawaited(_startIntercom());
    var first = true;
    _resyncMarkersSoon();
    setState(() {
      _following = true;
      _headingSub = (mock?.me ?? ref.read(trackingRepositoryProvider).deviceHeading()).listen(
        (h) {
          final route = ref.read(touringRouteProvider(widget.touringId)).value;
          setState(() {
            _me = h;
            if (route != null) {
              _progress = RouteProgress.compute(route, h.lat, h.lng);
            }
          });
          if (_styleReady) {
            _puck?.update(lat: h.lat, lng: h.lng, bearing: h.bearing);
          }
          if (_following) _followCamera(animate: first);
          first = false;
        },
        onError: (Object e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppFailure.from(e).message)));
          }
          _stopNavigation();
        },
      );
    });
  }

  /// Kamera ke posisi sendiri, zoom dekat, miring, dan diputar sesuai arah.
  void _followCamera({required bool animate}) {
    final me = _me;
    final map = _map;
    if (me == null || map == null) return;
    final update = CameraUpdate.newCameraPosition(
      CameraPosition(target: LatLng(me.lat, me.lng), zoom: _navZoom, tilt: _navTilt, bearing: me.bearing),
    );
    if (animate) {
      map.animateCamera(update, duration: const Duration(milliseconds: 700));
    } else {
      map.animateCamera(update, duration: const Duration(milliseconds: 500));
    }
  }

  Future<void> _stopNavigation({bool exit = true}) async {
    if (exit) unawaited(_intercom.stop());
    await _headingSub?.cancel();
    await _puck?.remove();
    if (!mounted) return;
    if (widget.ride && exit) {
      _headingSub = null;
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _headingSub = null;
      _me = null;
      _progress = null;
    });
    _resyncMarkersSoon();
    final route = ref.read(touringRouteProvider(widget.touringId)).value;
    final touring = ref.read(touringProvider(widget.touringId)).value;
    final positions = ref.read(livePositionsProvider(widget.touringId)).value ?? const <LivePosition>[];
    await _map?.animateCamera(CameraUpdate.tiltTo(0));
    await _map?.animateCamera(CameraUpdate.bearingTo(0));
    _fitAll(positions, route: route, touring: touring);
  }

  void _resyncMarkersSoon() => WidgetsBinding.instance.addPostFrameCallback((_) => _refreshMarkers());

  Future<void> _drawRoute(TouringRoute? route, Touring? touring) async {
    if (!_styleReady || _routeLayer == null) return;
    await _routeLayer!.render(
      route: route,
      points: [?touring?.meetingPoint, ...?touring?.waypoints, ?touring?.destination],
    );
  }

  void _fitAll(List<LivePosition> items, {TouringRoute? route, Touring? touring}) {
    final map = _map;
    if (map == null) return;
    RouteLayer.fit(
      map,
      route: route,
      points: [
        for (final p in items) Place(name: p.uid, lat: p.lat, lng: p.lng),
        ?touring?.meetingPoint,
        ?touring?.destination,
      ],
      bottomPadding: MediaQuery.sizeOf(context).height * 0.3,
    );
  }

  /// Gambar ulang semua anggota (asli + simulasi) dari state terkini.
  void _refreshMarkers() {
    if (!mounted || !_styleReady || _members == null) return;
    final uid = ref.read(currentUidProvider);
    final touring = ref.read(touringProvider(widget.touringId)).value;
    final items = _withMock(ref.read(livePositionsProvider(widget.touringId)).value ?? const [], uid);
    final members = touring == null
        ? const []
        : ref.read(groupMembersProvider(touring.groupId)).value ?? const <AppUser>[];
    final users = {for (final m in members) m.uid: m};
    final mockNames = {for (final r in MockConvoy.riders) r.uid: r.name};
    final sos = ref.read(activeSosProvider(widget.touringId)).value ?? const <SosAlert>[];
    final sosUids = {for (final a in sos) a.uid};
    final liveUids = {for (final p in items) p.uid};
    _members!.render([
      for (final p in items)
        // Saat navigasi, posisi saya sudah ditunjukkan panah navigasi.
        if (!(_navigating && p.uid == uid))
          MemberMarker(
            uid: p.uid,
            lat: p.lat,
            lng: p.lng,
            name: users[p.uid]?.name ?? mockNames[p.uid] ?? 'Rider',
            photoUrl: users[p.uid]?.photoUrl,
            color: sosUids.contains(p.uid) ? sosRed : _roleColor(riderRoleOf(touring, p.uid), isMe: p.uid == uid),
            heading: p.moving ? p.heading : null,
            stale: p.isStale && !sosUids.contains(p.uid),
          ),
      // Pengirim SOS yang tidak sedang berbagi lokasi: pakai lokasi saat SOS dikirim.
      for (final a in sos)
        if (a.hasLocation && !liveUids.contains(a.uid) && !(_navigating && a.uid == uid))
          MemberMarker(
            uid: 'sos-${a.id}',
            lat: a.lat!,
            lng: a.lng!,
            name: 'SOS · ${a.name}',
            photoUrl: users[a.uid]?.photoUrl,
            color: sosRed,
          ),
    ]);
    if (!_fittedOnce && items.isNotEmpty && !_navigating) {
      _fittedOnce = true;
      _fitAll(items, route: ref.read(touringRouteProvider(widget.touringId)).value, touring: touring);
    }
  }

  static Color _roleColor(RiderRole? role, {required bool isMe}) =>
      isMe ? meColor : roleColor(role ?? RiderRole.member);
}

/// Kartu gelap di atas saat riding: status jalur.
class _RideHud extends StatelessWidget {
  const _RideHud({required this.progress, required this.heading, required this.hasRoute, required this.destination});
  final RouteProgress? progress;
  final DeviceHeading? heading;
  final bool hasRoute;
  final String? destination;

  @override
  Widget build(BuildContext context) {
    final off = progress?.isOffRoute ?? false;
    final (IconData icon, String title, String subtitle) = switch (()) {
      _ when heading == null => (Icons.gps_not_fixed_rounded, 'Mencari GPS…', 'Pastikan lokasi aktif'),
      _ when !hasRoute => (Icons.explore_rounded, 'Bebas', 'Touring ini belum punya rute'),
      _ when off => (
        Icons.wrong_location_rounded,
        'Keluar rute',
        '${metersLabel(progress!.offRouteM)} dari jalur rombongan',
      ),
      _ => (Icons.straight_rounded, 'Di jalur', destination == null ? 'Ikuti garis hitam' : 'menuju $destination'),
    };
    return Glass(
      dark: true,
      color: off ? Ink2.sos : null,
      radius: 26,
      height: 72,
      padding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: num2(size: 26, color: Colors.white)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui2(size: 13, color: Colors.white.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip status rombongan di bawah kartu atas.
class _ConvoyChip extends StatelessWidget {
  const _ConvoyChip({required this.convoy, required this.sosCount});
  final Convoy convoy;
  final int sosCount;

  @override
  Widget build(BuildContext context) {
    final lag = convoy.lagging;
    final (Color dot, Color text, String label) = sosCount > 0
        ? (Ink2.sos, Ink2.sosDeep, '$sosCount SOS aktif')
        : lag.isEmpty
        ? (Ink2.ok, Ink2.ink, 'Rombongan utuh · ${convoy.together}/${convoy.total}')
        : (
            Ink2.warn,
            Ink2.warnInk,
            lag.length == 1 ? '${lag.first.name} tertinggal' : '${lag.length} rider tertinggal',
          );
    return Glass(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ui2(size: 14, weight: FontWeight.w800, color: text),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bar bawah saat riding: sisa jarak, rombongan, SOS.
class _RideBar extends StatelessWidget {
  const _RideBar({required this.progress, required this.summary, required this.onConvoy, required this.onSos});
  final RouteProgress? progress;
  final RouteSummary? summary;
  final VoidCallback onConvoy;
  final VoidCallback? onSos;

  String? get _eta {
    final p = progress, s = summary;
    if (p == null || s == null || s.distanceM <= 0) return null;
    final seconds = p.remainingM / (s.distanceM / s.durationS);
    final t = DateTime.now().add(Duration(seconds: seconds.round()));
    return 'tiba ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final label = progress == null ? '—' : metersLabel(progress!.remainingM);
    final i = label.lastIndexOf(' ');
    return SizedBox(
      height: 92,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Glass(
              radius: 32,
              padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: i < 0 ? label : label.substring(0, i), style: num2(size: 40)),
                              if (i >= 0)
                                TextSpan(
                                  text: label.substring(i),
                                  style: num2(size: 18, color: const Color(0xFF666666)),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _eta ?? 'sisa ke tujuan',
                          style: ui2(size: 13, weight: FontWeight.w700, color: Ink2.muted),
                        ),
                      ],
                    ),
                  ),
                  Tooltip(
                    message: 'Rombongan',
                    child: Material(
                      color: Ink2.ink,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onConvoy,
                        child: const SizedBox(
                          width: 56,
                          height: 56,
                          child: Icon(Icons.groups_rounded, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (onSos != null) ...[
            const SizedBox(width: 10),
            SizedBox(
              width: 104,
              child: Material(
                color: Ink2.sos,
                elevation: 8,
                shadowColor: Ink2.sos.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(32),
                child: InkWell(
                  borderRadius: BorderRadius.circular(32),
                  onTap: onSos,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'SOS',
                        style: num2(size: 28, weight: FontWeight.w700, color: Colors.white),
                      ),
                      Text(
                        'tahan',
                        style: ui2(size: 11, weight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.9)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Kartu SOS masuk: siapa, kenapa, seberapa jauh, dan dua aksi.
class _SosCard extends ConsumerWidget {
  const _SosCard({
    required this.alert,
    required this.touring,
    required this.uid,
    required this.convoy,
    required this.onFocus,
  });
  final SosAlert alert;
  final Touring touring;
  final String? uid;
  final Convoy convoy;
  final void Function(SosAlert) onFocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = alert.uid == uid;
    final sender = convoy.entries.where((e) => e.uid == alert.uid).firstOrNull;
    final delta = sender?.deltaM;
    final ago = alert.createdAt == null ? 'baru saja' : _ago(DateTime.now().difference(alert.createdAt!));
    return MapCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(color: Ink2.sos, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  mine ? 'SOS kamu · $ago' : 'SOS · $ago',
                  style: ui2(size: 14, weight: FontWeight.w800, color: Ink2.sos),
                ),
              ),
              if (delta != null && !mine)
                Text(metersLabel(delta, signed: true), style: num2(size: 16, color: const Color(0xFF666666))),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Avatar2(
                name: alert.name,
                photoUrl: sender?.photoUrl,
                color: sender == null ? Ink2.sos : roleColor(sender.role),
                size: 60,
                ring: Ink2.sos,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mine ? 'Bantuan diminta' : alert.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: num2(size: 32),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      alert.note == null ? alert.type.label : '${alert.type.label} · ${alert.note}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ui2(size: 16, weight: FontWeight.w700, color: const Color(0xFF444444)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (!mine && alert.hasLocation) ...[
                Expanded(
                  flex: 14,
                  child: _CardButton(label: 'Lihat lokasi', color: Ink2.sos, onTap: () => onFocus(alert)),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 10,
                child: _CardButton(
                  label: mine ? 'Batalkan SOS' : 'Tangani',
                  color: Ink2.ink,
                  onTap: () => runAction(
                    context,
                    () => ref.read(sosRepositoryProvider).resolve(touring.id, alert.id),
                    success: mine ? 'SOS dibatalkan' : 'Ditandai sedang ditangani',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _ago(Duration d) {
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} menit lalu';
    return '${d.inHours} jam lalu';
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({required this.label, required this.color, required this.onTap});
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        ),
        child: Text(
          label,
          style: ui2(size: 17, weight: FontWeight.w800, color: Colors.white),
        ),
      ),
    );
  }
}

class _MemberSheet extends StatelessWidget {
  const _MemberSheet({
    required this.controller,
    required this.positions,
    required this.names,
    required this.touring,
    required this.me,
    required this.sharing,
    required this.onStartSharing,
    required this.onFocus,
  });

  final ScrollController controller;
  final List<LivePosition> positions;
  final Map<String, String> names;
  final Touring? touring;
  final LivePosition? me;
  final bool sharing;
  final VoidCallback onStartSharing;
  final ValueChanged<LivePosition> onFocus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mockCount = positions.where((p) => p.uid.startsWith('mock-')).length;
    final total = (touring?.participantIds.length ?? positions.length) + mockCount;
    return Material(
      elevation: 8,
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${positions.where((p) => !p.isStale).length} dari $total anggota terpantau',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (!sharing) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onStartSharing,
              icon: const Icon(Icons.my_location_rounded),
              label: const Text('Bagikan lokasi saya'),
            ),
          ],
          const SizedBox(height: 8),
          for (final p in positions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => onFocus(p),
              leading: UserAvatar(name: names[p.uid] ?? 'Rider'),
              title: Text(names[p.uid] ?? 'Rider'),
              subtitle: Text(_subtitle(p)),
              trailing: p.isStale
                  ? Icon(Icons.signal_wifi_off_rounded, color: theme.colorScheme.error)
                  : Text(p.speedKmh == null ? '' : '${p.speedKmh!.round()} km/j'),
            ),
        ],
      ),
    );
  }

  String _subtitle(LivePosition p) {
    final parts = <String>[
      riderRoleOf(touring, p.uid).label,
      _ago(p.age),
      if (me != null && me!.uid != p.uid) _distance(me!, p),
      if (p.battery != null) '🔋${p.battery}%',
    ];
    return parts.join(' · ');
  }

  static String _ago(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds.clamp(0, 59)} dtk lalu';
    if (d.inMinutes < 60) return '${d.inMinutes} mnt lalu';
    return '${d.inHours} jam lalu';
  }

  /// Jarak garis lurus (haversine), hanya untuk tampilan.
  static String _distance(LivePosition a, LivePosition b) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(b.lat - a.lat);
    final dLng = rad(b.lng - a.lng);
    final h =
        math.pow(math.sin(dLat / 2), 2) + math.cos(rad(a.lat)) * math.cos(rad(b.lat)) * math.pow(math.sin(dLng / 2), 2);
    final meters = 2 * r * math.asin(math.sqrt(h));
    return meters < 1000 ? '${meters.round()} m' : '${(meters / 1000).toStringAsFixed(1)} km';
  }
}

/// Peran rider, termasuk rider simulasi.
RiderRole riderRoleOf(Touring? touring, String uid) {
  for (final r in MockConvoy.riders) {
    if (r.uid == uid) return r.role;
  }
  return touring?.roleOf(uid) ?? RiderRole.member;
}
