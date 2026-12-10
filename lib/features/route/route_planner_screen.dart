import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../data/models/touring.dart';
import '../../data/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/map/map_style.dart';
import '../../shared/map/route_layer.dart';
import '../../shared/widgets/async_value_view.dart';
import 'location_picker_screen.dart';

/// Admin: tentukan titik, hitung rute, periksa di peta, koreksi lewat titik singgah.
/// Anggota: melihat rute yang sudah ditetapkan.
class RoutePlannerScreen extends ConsumerWidget {
  const RoutePlannerScreen({super.key, required this.touringId});
  final String touringId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final touring = ref.watch(touringProvider(touringId));
    return Scaffold(
      appBar: AppBar(title: const Text('Rute touring')),
      body: AsyncValueView(
        value: touring,
        data: (t) => t == null
            ? const EmptyState(icon: Icons.search_off_rounded, title: 'Touring tidak ditemukan')
            : _Planner(touring: t, isAdmin: t.isAdmin(ref.watch(currentUidProvider))),
      ),
    );
  }
}

class _Planner extends ConsumerStatefulWidget {
  const _Planner({required this.touring, required this.isAdmin});
  final Touring touring;
  final bool isAdmin;

  @override
  ConsumerState<_Planner> createState() => _PlannerState();
}

class _PlannerState extends ConsumerState<_Planner> {
  MapLibreMapController? _map;
  RouteLayer? _layer;
  bool _styleReady = false;
  bool _fitted = false;
  bool _computing = false;

  Touring get t => widget.touring;
  List<Place> get _points => [?t.meetingPoint, ...t.waypoints, ?t.destination];

  @override
  void didUpdateWidget(covariant _Planner old) {
    super.didUpdateWidget(old);
    if (old.touring != widget.touring) {
      final before = [old.touring.meetingPoint, ...old.touring.waypoints, old.touring.destination];
      if (before.map((p) => '${p?.lat},${p?.lng}').join() != _points.map((p) => '${p.lat},${p.lng}').join()) {
        _fitted = false;
      }
      _redraw();
    }
  }

  @override
  void dispose() {
    _layer?.dispose();
    _map = null;
    super.dispose();
  }

  Future<void> _redraw() async {
    if (!mounted || !_styleReady || _layer == null) return;
    final route = ref.read(touringRouteProvider(t.id)).value;
    await _layer!.render(route: route, points: _points);
    final map = _map;
    if (!mounted || map == null) return;
    if (!_fitted && (route != null || _points.any((p) => p.hasCoordinate))) {
      _fitted = true;
      try {
        await RouteLayer.fit(map, route: route, points: _points, bottomPadding: 40);
      } catch (_) {
        // Peta sudah ditutup.
      }
    }
  }

  Future<void> _editEndpoint({required bool start}) async {
    final picked = await LocationPickerScreen.open(
      context,
      title: start ? 'Titik kumpul' : 'Tujuan',
      initial: start ? t.meetingPoint : t.destination,
    );
    if (picked == null || !mounted) return;
    await runAction(
      context,
      () => ref
          .read(touringRepositoryProvider)
          .updatePoints(t.id, meetingPoint: start ? picked.place : null, destination: start ? null : picked.place),
    );
  }

  Future<void> _addWaypoint() async {
    final picked = await LocationPickerScreen.open(context, title: 'Titik singgah', initial: t.destination);
    if (picked == null || !mounted) return;
    await runAction(
      context,
      () => ref.read(routeRepositoryProvider).setWaypoints(t.id, [...t.waypoints, picked.place]),
    );
  }

  Future<void> _removeWaypoint(int index) async {
    final next = [...t.waypoints]..removeAt(index);
    await runAction(context, () => ref.read(routeRepositoryProvider).setWaypoints(t.id, next));
  }

  Future<void> _moveWaypoint(int index, int delta) async {
    final next = [...t.waypoints];
    final item = next.removeAt(index);
    next.insert(index + delta, item);
    await runAction(context, () => ref.read(routeRepositoryProvider).setWaypoints(t.id, next));
  }

  Future<void> _compute() async {
    setState(() => _computing = true);
    _fitted = false;
    await runAction(
      context,
      () => ref.read(routeRepositoryProvider).compute(t.id),
      success: 'Rute disimpan untuk semua anggota',
    );
    if (mounted) setState(() => _computing = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(touringRouteProvider(t.id), (_, _) => _redraw());
    final theme = Theme.of(context);
    final summary = t.routeSummary;

    return Column(
      children: [
        Expanded(
          flex: 5,
          child: MapLibreMap(
            styleString: mapStyleUrl,
            androidView: kAndroidMapView,
            initialCameraPosition: CameraPosition(
              target: t.meetingPoint?.hasCoordinate == true
                  ? LatLng(t.meetingPoint!.lat!, t.meetingPoint!.lng!)
                  : defaultCenter,
              zoom: 11,
            ),
            onMapCreated: (c) {
              _map = c;
              _layer = RouteLayer(c);
            },
            onStyleLoadedCallback: () {
              _styleReady = true;
              _redraw();
            },
          ),
        ),
        Expanded(
          flex: 5,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              if (summary != null)
                Row(
                  children: [
                    _Stat(icon: Icons.straighten_rounded, label: summary.distanceLabel),
                    const SizedBox(width: 20),
                    _Stat(icon: Icons.schedule_rounded, label: summary.durationLabel),
                    const Spacer(),
                    Text(
                      'Motor · tanpa tol',
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12),
                    ),
                  ],
                )
              else
                Text(
                  t.canPlanRoute ? 'Rute belum dihitung.' : 'Pilih titik kumpul dan tujuan di peta dulu.',
                  style: theme.textTheme.titleSmall,
                ),
              if (t.routeStale && summary != null)
                _Banner(
                  color: theme.colorScheme.tertiaryContainer,
                  icon: Icons.sync_problem_rounded,
                  text: 'Titik berubah sejak rute terakhir dihitung. Hitung ulang supaya rute sesuai.',
                ),
              for (final w in summary?.warnings ?? const <String>[])
                _Banner(color: theme.colorScheme.errorContainer, icon: Icons.warning_amber_rounded, text: w),
              const SizedBox(height: 12),
              _PointTile(
                color: Colors.green.shade700,
                label: 'Titik kumpul',
                place: t.meetingPoint,
                onTap: widget.isAdmin ? () => _editEndpoint(start: true) : null,
              ),
              for (var i = 0; i < t.waypoints.length; i++)
                _PointTile(
                  color: Colors.amber.shade700,
                  label: 'Singgah ${i + 1}',
                  place: t.waypoints[i],
                  trailing: widget.isAdmin
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (i > 0)
                              IconButton(
                                icon: const Icon(Icons.arrow_upward_rounded),
                                onPressed: () => _moveWaypoint(i, -1),
                              ),
                            IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => _removeWaypoint(i)),
                          ],
                        )
                      : null,
                ),
              if (widget.isAdmin)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _addWaypoint,
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('Tambah titik singgah'),
                  ),
                ),
              _PointTile(
                color: Colors.red.shade700,
                label: 'Tujuan',
                place: t.destination,
                onTap: widget.isAdmin ? () => _editEndpoint(start: false) : null,
              ),
              if (widget.isAdmin) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: t.canPlanRoute && !_computing ? _compute : null,
                  icon: _computing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.alt_route_rounded),
                  label: Text(summary == null ? 'Hitung rute' : 'Hitung ulang rute'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Periksa jalurnya di peta. Kalau rute lewat jalan yang tidak diinginkan atau buntu, '
                  'tambahkan titik singgah di jalan yang benar lalu hitung ulang.',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
    ],
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.icon, required this.text});
  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _PointTile extends StatelessWidget {
  const _PointTile({required this.color, required this.label, required this.place, this.onTap, this.trailing});

  final Color color;
  final String label;
  final Place? place;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final missing = place?.hasCoordinate != true;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: CircleAvatar(radius: 8, backgroundColor: color),
      title: Text(place?.name ?? 'Belum dipilih'),
      subtitle: Text(missing && place != null ? '$label · belum ada titik di peta' : label),
      trailing: trailing ?? (onTap != null ? const Icon(Icons.edit_location_alt_outlined) : null),
    );
  }
}
