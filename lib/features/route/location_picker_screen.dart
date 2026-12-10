import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../core/native/app_failure.dart';
import '../../data/models/route.dart';
import '../../data/models/touring.dart';
import '../../data/providers.dart';
import '../../shared/map/map_style.dart';

/// Hasil pilihan: titik + (opsional) wilayah administratif dari hasil pencarian.
typedef PickedPlace = ({Place place, String? province, String? city});

/// Pilih titik di peta: cari nama tempat atau geser peta; pin selalu di tengah layar.
class LocationPickerScreen extends ConsumerStatefulWidget {
  const LocationPickerScreen({super.key, required this.title, this.initial});

  final String title;
  final Place? initial;

  static Future<PickedPlace?> open(BuildContext context, {required String title, Place? initial}) {
    // Tutup keyboard dulu: kalau field di layar asal masih fokus, keyboard muncul lagi tepat saat
    // peta ditutup. Peta (platform view) yang berubah ukuran di tengah pembongkaran bisa membuat
    // aplikasi crash di sebagian HP.
    FocusManager.instance.primaryFocus?.unfocus();
    return Navigator.of(context).push<PickedPlace>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(title: title, initial: initial),
      ),
    );
  }

  @override
  ConsumerState<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  /// Perkiraan tinggi panel bawah (nama titik + petunjuk + tombol) untuk ruang di bawah peta.
  static const _panelHeight = 200.0;

  MapLibreMapController? _map;
  final _search = TextEditingController();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  Timer? _debounce;
  List<PlaceResult> _results = const [];
  bool _searching = false;
  int _searchSeq = 0;
  String? _emptyFor; // kueri terakhir yang hasilnya kosong
  String? _province;
  String? _city;

  LatLng get _initialTarget =>
      widget.initial?.hasCoordinate == true ? LatLng(widget.initial!.lat!, widget.initial!.lng!) : defaultCenter;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _name.dispose();
    super.dispose();
  }

  void _onQuery(String q, {bool now = false}) {
    _debounce?.cancel();
    final query = q.trim();
    if (query.length < 3) {
      _searchSeq++; // abaikan respons yang masih di jalan
      setState(() {
        _results = const [];
        _emptyFor = null;
        _searching = false;
      });
      return;
    }
    _debounce = Timer(now ? Duration.zero : const Duration(milliseconds: 450), () => _runSearch(query));
  }

  Future<void> _runSearch(String query) async {
    final seq = ++_searchSeq;
    setState(() => _searching = true);
    final center = _map?.cameraPosition?.target;
    try {
      final results = await ref
          .read(routeRepositoryProvider)
          .searchPlace(query, lat: center?.latitude, lng: center?.longitude);
      // Hanya respons dari ketikan TERAKHIR yang boleh tampil.
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _results = results;
        _emptyFor = results.isEmpty ? query : null;
      });
    } catch (e) {
      if (mounted && seq == _searchSeq) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppFailure.from(e).message)));
      }
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _searching = false);
    }
  }

  void _select(PlaceResult r) {
    FocusScope.of(context).unfocus();
    _searchSeq++;
    setState(() {
      _results = const [];
      _emptyFor = null;
      _name.text = r.place.name;
      _province = r.province;
      _city = r.city;
    });
    _search.text = r.place.name;
    _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(r.place.lat!, r.place.lng!), 16));
  }

  Future<void> _myLocation() async {
    await ref.read(trackingRepositoryProvider).requestPermissions();
    final me = await _map?.requestMyLocationLatLng();
    if (me != null) await _map?.animateCamera(CameraUpdate.newLatLngZoom(me, 16));
  }

  void _confirm() {
    FocusManager.instance.primaryFocus?.unfocus();
    final target = _map?.cameraPosition?.target ?? _initialTarget;
    final name = _name.text.trim().isEmpty ? widget.title : _name.text.trim();
    Navigator.pop<PickedPlace>(context, (
      place: Place(name: name, lat: target.latitude, lng: target.longitude),
      province: _province,
      city: _city,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      // Peta tidak ikut mengecil saat keyboard muncul (ukuran platform view tetap); panel bawah
      // yang naik mengikuti keyboard.
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _search,
                  onChanged: _onQuery,
                  onSubmitted: (q) => _onQuery(q, now: true),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Cari tempat, mis. "SPBU Cibubur"',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searching
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : null,
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    MapLibreMap(
                      styleString: mapStyleUrl,
                      androidView: kAndroidMapView,
                      initialCameraPosition: CameraPosition(
                        target: _initialTarget,
                        zoom: widget.initial?.hasCoordinate == true ? 16 : 11,
                      ),
                      trackCameraPosition: true,
                      myLocationEnabled: true,
                      onMapCreated: (c) => _map = c,
                    ),
                    // Pin di tengah: ujung bawah ikon = titik yang dipilih.
                    IgnorePointer(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 44),
                          child: Icon(Icons.location_on_rounded, size: 48, color: scheme.primary),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 16,
                      bottom: 16,
                      child: FloatingActionButton.small(
                        heroTag: 'my-location',
                        onPressed: _myLocation,
                        child: const Icon(Icons.my_location_rounded),
                      ),
                    ),
                    if (_results.isEmpty && _emptyFor != null)
                      Material(
                        elevation: 4,
                        color: scheme.surface,
                        child: ListTile(
                          leading: const Icon(Icons.search_off_rounded),
                          title: Text('Tidak ada hasil untuk "$_emptyFor"'),
                          subtitle: const Text('Coba kata lain, atau geser peta lalu letakkan pin manual.'),
                        ),
                      ),
                    if (_results.isNotEmpty)
                      Material(
                        elevation: 4,
                        color: scheme.surface,
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final r in _results)
                              ListTile(
                                leading: const Icon(Icons.place_outlined),
                                title: Text(r.place.name),
                                subtitle: Text(r.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                                onTap: () => _select(r),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: _panelHeight + safeBottom),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: insets,
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: _name,
                        decoration: const InputDecoration(labelText: 'Nama titik'),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Pastikan pin berada tepat di jalan yang bisa dilalui motor.',
                        style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(onPressed: _confirm, child: const Text('Pakai titik ini')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
