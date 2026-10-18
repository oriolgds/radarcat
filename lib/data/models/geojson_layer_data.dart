import 'package:latlong2/latlong.dart';

class GeoJsonPolygonRing {
  final List<LatLng> points;
  const GeoJsonPolygonRing(this.points);
}

class GeoJsonFeature {
  final String name;
  final String? code;
  final int? comarcaId;
  final LatLng centroid;
  final List<GeoJsonPolygonRing> rings;

  const GeoJsonFeature({
    required this.name,
    this.code,
    this.comarcaId,
    required this.centroid,
    required this.rings,
  });
}

class GeoJsonLayerData {
  final List<GeoJsonFeature> features;
  final List<List<LatLng>> borderLines;

  const GeoJsonLayerData({required this.features, this.borderLines = const []});

  factory GeoJsonLayerData.fromJson(Map<String, dynamic> json) {
    final rawFeatures = json['features'] as List<dynamic>? ?? [];
    final parsedFeatures = <GeoJsonFeature>[];

    for (final raw in rawFeatures) {
      if (raw is! Map<String, dynamic>) continue;
      final props = raw['properties'] as Map<String, dynamic>? ?? {};
      final geom = raw['geometry'] as Map<String, dynamic>?;
      if (geom == null) continue;

      // Extract feature name with ICGC fallbacks.
      // Prioritize municipality-specific attributes before comarca attributes,
      // because municipal GeoJSON features also contain the parent comarca name.
      final name =
          (props['nommuni'] ??
                  props['NOMMUNI'] ??
                  props['nom_muni'] ??
                  props['NOM_MUNI'] ??
                  props['municipi'] ??
                  props['MUNICIPI'] ??
                  props['capmuni'] ??
                  props['CAPMUNI'] ??
                  props['nomcomar'] ??
                  props['NOMCOMAR'] ??
                  props['nom_comarca'] ??
                  props['NOM_COMARCA'] ??
                  props['nom_com'] ??
                  props['NOM_COM'] ??
                  props['comarca'] ??
                  props['COMARCA'] ??
                  props['nom'] ??
                  props['NOM'] ??
                  props['name'] ??
                  props['NAME'] ??
                  'Desconegut')
              .toString();

      final code = (props['codicomar'] ??
              props['CODICOMAR'] ??
              props['codi_comarca'] ??
              props['CODI_COM'] ??
              props['codi'] ??
              props['CODI'] ??
              props['id'] ??
              props['ID'] ??
              props['codimuni'] ??
              props['CODIMUNI'])
          ?.toString();
      final comarcaId = int.tryParse(code ?? '') ?? _comarcaNameToId(name);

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
            code: code,
            comarcaId: comarcaId,
            centroid: centroid,
            rings: rings,
          ),
        );
      }
    }

    final borderLines = _extractBorderLines(parsedFeatures);

    return GeoJsonLayerData(features: parsedFeatures, borderLines: borderLines);
  }

  /// Extracts unique, non-overlapping boundary chains from features.
  /// Eliminates duplicate opposing segments on shared municipal borders,
  /// guaranteeing clean topological overlap and optimal rendering performance.
  static List<List<LatLng>> _extractBorderLines(List<GeoJsonFeature> features) {
    if (features.isEmpty) return const [];

    (int, int) pack(double lat, double lon) =>
        ((lat * 1000000).round(), (lon * 1000000).round());

    bool nodeLess((int, int) a, (int, int) b) =>
        a.$1 != b.$1 ? a.$1 < b.$1 : a.$2 < b.$2;

    final adj = <(int, int), Set<(int, int)>>{};
    final coordMap = <(int, int), LatLng>{};

    for (final f in features) {
      for (final r in f.rings) {
        final pts = r.points;
        for (int i = 0; i < pts.length - 1; i++) {
          final p1 = pts[i];
          final p2 = pts[i + 1];
          final k1 = pack(p1.latitude, p1.longitude);
          final k2 = pack(p2.latitude, p2.longitude);
          if (k1 == k2) continue;

          coordMap[k1] ??= LatLng(k1.$1 / 1000000, k1.$2 / 1000000);
          coordMap[k2] ??= LatLng(k2.$1 / 1000000, k2.$2 / 1000000);

          (adj[k1] ??= <(int, int)>{}).add(k2);
          (adj[k2] ??= <(int, int)>{}).add(k1);
        }
      }
    }

    if (adj.isEmpty) return const [];

    final visitedEdges = <((int, int), (int, int))>{};

    ((int, int), (int, int)) makeEdge((int, int) a, (int, int) b) =>
        nodeLess(a, b) ? (a, b) : (b, a);

    // Junctions are nodes where degree != 2 (endpoints, tri-points, intersections)
    final junctions = <(int, int)>{};
    for (final entry in adj.entries) {
      if (entry.value.length != 2) {
        junctions.add(entry.key);
      }
    }

    final chains = <List<LatLng>>[];

    // 1. Trace chains starting from junction nodes
    for (final j in junctions) {
      for (final neighbor in adj[j]!) {
        final initialEdge = makeEdge(j, neighbor);
        if (visitedEdges.contains(initialEdge)) continue;
        visitedEdges.add(initialEdge);

        final chain = <LatLng>[coordMap[j]!, coordMap[neighbor]!];
        var prev = j;
        var curr = neighbor;

        while (!junctions.contains(curr) && adj[curr]!.length == 2) {
          final nextPt = adj[curr]!.firstWhere((p) => p != prev);
          final edge = makeEdge(curr, nextPt);
          if (visitedEdges.contains(edge)) break;
          visitedEdges.add(edge);
          chain.add(coordMap[nextPt]!);
          prev = curr;
          curr = nextPt;
        }
        chains.add(chain);
      }
    }

    // 2. Trace isolated cycles (closed loops with no junctions, e.g. enclaves/islands)
    for (final pt in adj.keys) {
      for (final neighbor in adj[pt]!) {
        final initialEdge = makeEdge(pt, neighbor);
        if (visitedEdges.contains(initialEdge)) continue;
        visitedEdges.add(initialEdge);

        final chain = <LatLng>[coordMap[pt]!, coordMap[neighbor]!];
        var prev = pt;
        var curr = neighbor;

        while (curr != pt) {
          (int, int)? nextPt;
          for (final p in adj[curr]!) {
            if (p != prev) {
              final edge = makeEdge(curr, p);
              if (!visitedEdges.contains(edge)) {
                nextPt = p;
                break;
              }
            }
          }
          if (nextPt == null) break;
          visitedEdges.add(makeEdge(curr, nextPt));
          chain.add(coordMap[nextPt]!);
          prev = curr;
          curr = nextPt;
        }
        chains.add(chain);
      }
    }

    return chains;
  }

  static int? _comarcaNameToId(String rawName) {
    final clean = rawName
        .toLowerCase()
        .replaceAll('à', 'a')
        .replaceAll('á', 'a')
        .replaceAll('è', 'e')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ï', 'i')
        .replaceAll('ò', 'o')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r"[^a-z0-9 ]"), '')
        .trim();

    return _canonicalComarques[clean];
  }

  static const Map<String, int> _canonicalComarques = {
    'alt camp': 1,
    'alt emporda': 2,
    'alt penedes': 3,
    'alt urgell': 4,
    'alta ribagorca': 5,
    'anoia': 6,
    'bages': 7,
    'baix camp': 8,
    'baix ebre': 9,
    'baix emporda': 10,
    'baix llobregat': 11,
    'baix penedes': 12,
    'barcelones': 13,
    'bergueda': 14,
    'cerdanya': 15,
    'conca de barbera': 16,
    'garraf': 17,
    'garrigues': 18,
    'les garrigues': 18,
    'garrotxa': 19,
    'la garrotxa': 19,
    'girones': 20,
    'el girones': 20,
    'maresme': 21,
    'el maresme': 21,
    'montsia': 22,
    'el montsia': 22,
    'noguera': 23,
    'la noguera': 23,
    'osona': 24,
    'pallars jussa': 25,
    'pallars sobira': 26,
    'pla durgell': 27,
    'el pla durgell': 27,
    'pla de lestany': 28,
    'el pla de lestany': 28,
    'priorat': 29,
    'el priorat': 29,
    'ribera debre': 30,
    'la ribera debre': 30,
    'ripolles': 31,
    'el ripolles': 31,
    'segarra': 32,
    'la segarra': 32,
    'segria': 33,
    'el segria': 33,
    'selva': 34,
    'la selva': 34,
    'solsones': 35,
    'el solsones': 35,
    'tarragones': 36,
    'el tarragones': 36,
    'terra alta': 37,
    'la terra alta': 37,
    'urgell': 38,
    'lurgell': 38,
    'val daran': 39,
    'aran': 39,
    'valles occidental': 40,
    'el valles occidental': 40,
    'valles oriental': 41,
    'el valles oriental': 41,
    'moianes': 42,
    'el moianes': 42,
    'llucanes': 43,
    'el llucanes': 43,
  };
}
