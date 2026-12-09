import 'dart:typed_data';

import 'parse.dart';
import 'touring.dart';

/// Rute tersimpan untuk satu touring (tourings/{id}/route/current).
class TouringRoute {
  const TouringRoute({required this.coords, required this.summary, required this.points});

  /// [lat, lng, lat, lng, ...] hasil decode polyline di native.
  final Float64List coords;
  final RouteSummary? summary;
  final List<Place> points;

  int get length => coords.length ~/ 2;
  double latAt(int i) => coords[i * 2];
  double lngAt(int i) => coords[i * 2 + 1];

  static TouringRoute? fromRaw(Object? raw) {
    final m = asMap(raw);
    final coords = m['coords'];
    if (coords is! Float64List || coords.length < 4) return null;
    return TouringRoute(
      coords: coords,
      summary: RouteSummary.fromRaw(m),
      points: asMapList(m['points']).map(Place.fromRaw).whereType<Place>().toList(),
    );
  }
}

/// Hasil pencarian tempat.
class PlaceResult {
  const PlaceResult({required this.place, required this.address, this.province, this.city});

  final Place place;
  final String address;
  final String? province;
  final String? city;

  static PlaceResult? fromRaw(Object? raw) {
    final m = asMap(raw);
    final place = Place.fromRaw(m);
    if (place == null || !place.hasCoordinate) return null;
    return PlaceResult(
      place: place,
      address: (m['address'] as String?) ?? '',
      province: m['province'] as String?,
      city: m['city'] as String?,
    );
  }
}
