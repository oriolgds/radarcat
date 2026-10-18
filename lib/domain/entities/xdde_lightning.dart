import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Real-time lightning strike detected by Meteocat's XDDE (Xarxa de Detecció de Descàrregues Elèctriques).
@immutable
class XddeLightningStrike {
  final DateTime dateTime;
  final LatLng position;
  final double currentKa;
  final int numSensors;
  final double riseTime;

  const XddeLightningStrike({
    required this.dateTime,
    required this.position,
    required this.currentKa,
    this.numSensors = 0,
    this.riseTime = 0.0,
  });

  /// Whether this is a positive cloud-to-ground or intra-cloud discharge.
  bool get isPositive => currentKa >= 0;

  /// Distance in kilometers from this lightning strike to a target coordinate.
  double distanceKmTo(LatLng other) {
    return const Distance().as(LengthUnit.Kilometer, position, other);
  }

  factory XddeLightningStrike.fromJson(Map<String, dynamic> json) {
    final lat = double.tryParse(json['lat']?.toString() ?? '') ?? 0.0;
    final lon = double.tryParse(json['lon']?.toString() ?? '') ?? 0.0;
    final rawDate = json['dataHora']?.toString() ?? '';
    DateTime dt;
    try {
      dt = DateTime.parse(rawDate.replaceAll(' ', 'T'));
    } catch (_) {
      dt = DateTime.now();
    }
    final current = double.tryParse(json['current']?.toString() ?? '') ?? 0.0;
    final numSensors = int.tryParse(
          (json['num_snsors'] ?? json['num_sensors'])?.toString() ?? '',
        ) ??
        0;
    final riseTime = double.tryParse(
          (json['rise_time'] ?? json['riseTime'])?.toString() ?? '',
        ) ??
        0.0;

    return XddeLightningStrike(
      dateTime: dt,
      position: LatLng(lat, lon),
      currentKa: current,
      numSensors: numSensors,
      riseTime: riseTime,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is XddeLightningStrike &&
          runtimeType == other.runtimeType &&
          dateTime == other.dateTime &&
          position == other.position &&
          currentKa == other.currentKa;

  @override
  int get hashCode => Object.hash(dateTime, position, currentKa);
}
