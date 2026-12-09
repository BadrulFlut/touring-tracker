import 'package:maplibre_gl/maplibre_gl.dart';

/// Style vektor gratis tanpa API key. Ganti ke provider sendiri (MapTiler/Protomaps) untuk produksi.
const mapStyleUrl = 'https://tiles.openfreemap.org/styles/liberty';
const defaultCenter = LatLng(-6.2, 106.816666); // Jakarta

/// Warna marker/garis (hex, format yang dipakai MapLibre).
abstract final class MapColors {
  static const route = '#111111';
  static const routeCasing = '#FFFFFF';
  static const start = '#2E7D32';
  static const waypoint = '#F9A825';
  static const finish = '#C62828';
}
