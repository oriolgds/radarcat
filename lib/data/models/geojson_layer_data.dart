import 'package:latlong2/latlong.dart';

class GeoJsonPolygonRing {
  final List<LatLng> points;
  const GeoJsonPolygonRing(this.points);
}

class GeoJsonFeature {
  final String name;
  final LatLng centroid;
  final List<GeoJsonPolygonRing> rings;

  const GeoJsonFeature({
    required this.name,
    required this.centroid,
    required this.rings,
  });
}

class GeoJsonLayerData {
  final List<GeoJsonFeature> features;

  const GeoJsonLayerData({required this.features});

  factory GeoJsonLayerData.fromJson(Map<String, dynamic> json) {
    final rawFeatures = json['features'] as List<dynamic>? ?? [];
    final parsedFeatures = <GeoJsonFeature>[];

    for (final raw in rawFeatures) {
      if (raw is! Map<String, dynamic>) continue;
      final props = raw['properties'] as Map<String, dynamic>? ?? {};
      final geom = raw['geometry'] as Map<String, dynamic>?;
      if (geom == null) continue;

      // Extract feature name with ICGC fallbacks
      final name = (props['nomcomar'] ??
              props['NOMCOMAR'] ??
              props['nom_comarca'] ??
              props['NOM_COMARCA'] ??
              props['NOM_COM'] ??
              props['nom_muni'] ??
              props['NOM_MUNI'] ??
              props['nom'] ??
              props['NOM'] ??
              props['comarca'] ??
              props['municipi'] ??
              props['name'] ??
              props['NAME'] ??
              'Comarca')
          .toString();

      final geomType = geom['type']?.toString();
      final coords = geom['coordinates'];
      if (coords is! List) continue;

      final rings = <GeoJsonPolygonRing>[];
      var totalLat = 0.0;
      var totalLon = 0.0;
      var totalPoints = 0;

      if (geomType == 'Polygon') {
        for (final rawRing in coords) {
          if (rawRing is! List) continue;
          final pts = <LatLng>[];
          for (final coord in rawRing) {
            if (coord is List && coord.length >= 2) {
              final lon = (coord[0] as num).toDouble();
              final lat = (coord[1] as num).toDouble();
              pts.add(LatLng(lat, lon));
              totalLat += lat;
              totalLon += lon;
              totalPoints++;
            }
          }
          if (pts.isNotEmpty) {
            rings.add(GeoJsonPolygonRing(_simplifyRing(pts, 0.0005)));
          }
        }
      } else if (geomType == 'MultiPolygon') {
        for (final poly in coords) {
          if (poly is! List) continue;
          for (final rawRing in poly) {
            if (rawRing is! List) continue;
            final pts = <LatLng>[];
            for (final coord in rawRing) {
              if (coord is List && coord.length >= 2) {
                final lon = (coord[0] as num).toDouble();
                final lat = (coord[1] as num).toDouble();
                pts.add(LatLng(lat, lon));
                totalLat += lat;
                totalLon += lon;
                totalPoints++;
              }
            }
            if (pts.isNotEmpty) {
              rings.add(GeoJsonPolygonRing(_simplifyRing(pts, 0.0005)));
            }
          }
        }
      }

      if (rings.isNotEmpty && totalPoints > 0) {
        final centroid = LatLng(totalLat / totalPoints, totalLon / totalPoints);
        parsedFeatures.add(
          GeoJsonFeature(
            name: name,
            centroid: centroid,
            rings: rings,
          ),
        );
      }
    }

    return GeoJsonLayerData(features: parsedFeatures);
  }

  /// High-performance iterative Ramer-Douglas-Peucker simplification to keep frame rate at 60-120 FPS
  static List<LatLng> _simplifyRing(List<LatLng> points, double epsilon) {
    if (points.length <= 4) return points;
    final epsSq = epsilon * epsilon;
    final keep = List<bool>.filled(points.length, true);

    // Iterative stack implementation to eliminate recursion overhead and stack overflow risk
    final stack = <int>[0, points.length - 1];

    while (stack.length >= 2) {
      final end = stack.removeLast();
      final start = stack.removeLast();
      if (end <= start + 1) continue;

      double maxDistSq = 0;
      int index = start;
      final p1 = points[start];
      final p2 = points[end];
      final dx = p2.longitude - p1.longitude;
      final dy = p2.latitude - p1.latitude;
      final l2 = dx * dx + dy * dy;

      for (int i = start + 1; i < end; i++) {
        final p = points[i];
        double distSq;
        if (l2 == 0) {
          final dX = p.longitude - p1.longitude;
          final dY = p.latitude - p1.latitude;
          distSq = dX * dX + dY * dY;
        } else {
          final t = ((p.longitude - p1.longitude) * dx + (p.latitude - p1.latitude) * dy) / l2;
          final clampedT = t.clamp(0.0, 1.0);
          final projX = p1.longitude + clampedT * dx;
          final projY = p1.latitude + clampedT * dy;
          final dX = p.longitude - projX;
          final dY = p.latitude - projY;
          distSq = dX * dX + dY * dY;
        }
        if (distSq > maxDistSq) {
          maxDistSq = distSq;
          index = i;
        }
      }

      if (maxDistSq > epsSq) {
        stack.add(start);
        stack.add(index);
        stack.add(index);
        stack.add(end);
      } else {
        for (int i = start + 1; i < end; i++) {
          keep[i] = false;
        }
      }
    }

    final result = <LatLng>[];
    for (int i = 0; i < points.length; i++) {
      if (keep[i]) result.add(points[i]);
    }
    if (result.length >= 3 &&
        (result.first.latitude != result.last.latitude ||
            result.first.longitude != result.last.longitude)) {
      result.add(result.first);
    }
    return result;
  }
}
