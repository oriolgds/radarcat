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
            rings.add(GeoJsonPolygonRing(pts));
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
              rings.add(GeoJsonPolygonRing(pts));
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
}
