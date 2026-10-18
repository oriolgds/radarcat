import 'package:latlong2/latlong.dart';

enum BasemapType {
  carto('Carto Light (Defecte)'),
  osm('OpenStreetMap'),
  google('Google Maps'),
  pnoa('Ortofoto PNOA (IGN)'),
  hillshade('Relleu Sombrejat (Hillshade)');

  final String displayName;
  const BasemapType(this.displayName);
}

enum RadarMode {
  rain('Radar'),
  snow('Pluja / Neu'),
  radarLightning('Radar + Llamps'),
  accumRain('Pluja Acumulada');

  final String label;
  const RadarMode(this.label);
}

class LayerSettings {
  final BasemapType basemap;
  final RadarMode radarMode;
  final double radarOpacity;
  final double satelliteOpacity;
  final double comarquesOpacity;
  final double municipisOpacity;
  final double textOpacity;
  final double textSize;
  final double accumRainOpacity;
  final bool satelliteEnabled;
  final bool cloudsOnly;
  final bool showMunicipis;
  final bool showLocation;
  final bool showLegend;
  final bool showPrediction;
  final bool showXemaStations;
  final bool showSmpWarnings;
  final bool showLightningLive;

  const LayerSettings({
    this.basemap = BasemapType.carto,
    this.radarMode = RadarMode.rain,
    this.radarOpacity = 0.80,
    this.satelliteOpacity = 0.85,
    this.comarquesOpacity = 0.60,
    this.municipisOpacity = 0.40,
    this.textOpacity = 0.90,
    this.textSize = 11.0,
    this.accumRainOpacity = 0.85,
    this.satelliteEnabled = false,
    this.cloudsOnly = false,
    this.showMunicipis = false,
    this.showLocation = false,
    this.showLegend = false,
    this.showPrediction = true,
    this.showXemaStations = false,
    this.showSmpWarnings = true,
    this.showLightningLive = false,
  });

  LayerSettings copyWith({
    BasemapType? basemap,
    RadarMode? radarMode,
    double? radarOpacity,
    double? satelliteOpacity,
    double? comarquesOpacity,
    double? municipisOpacity,
    double? textOpacity,
    double? textSize,
    double? accumRainOpacity,
    bool? satelliteEnabled,
    bool? cloudsOnly,
    bool? showMunicipis,
    bool? showLocation,
    bool? showLegend,
    bool? showPrediction,
    bool? showXemaStations,
    bool? showSmpWarnings,
    bool? showLightningLive,
  }) {
    return LayerSettings(
      basemap: basemap ?? this.basemap,
      radarMode: radarMode ?? this.radarMode,
      radarOpacity: radarOpacity ?? this.radarOpacity,
      satelliteOpacity: satelliteOpacity ?? this.satelliteOpacity,
      comarquesOpacity: comarquesOpacity ?? this.comarquesOpacity,
      municipisOpacity: municipisOpacity ?? this.municipisOpacity,
      textOpacity: textOpacity ?? this.textOpacity,
      textSize: textSize ?? this.textSize,
      accumRainOpacity: accumRainOpacity ?? this.accumRainOpacity,
      satelliteEnabled: satelliteEnabled ?? this.satelliteEnabled,
      cloudsOnly: cloudsOnly ?? this.cloudsOnly,
      showMunicipis: showMunicipis ?? this.showMunicipis,
      showLocation: showLocation ?? this.showLocation,
      showLegend: showLegend ?? this.showLegend,
      showPrediction: showPrediction ?? this.showPrediction,
      showXemaStations: showXemaStations ?? this.showXemaStations,
      showSmpWarnings: showSmpWarnings ?? this.showSmpWarnings,
      showLightningLive: showLightningLive ?? this.showLightningLive,
    );
  }
}

class PrecipPointSeries {
  final DateTime time;
  final double cumulativeMm;

  const PrecipPointSeries({required this.time, required this.cumulativeMm});
}

class PrecipPointResult {
  final LatLng point;
  final double totalMm;
  final bool incomplete;
  final List<PrecipPointSeries> series;

  const PrecipPointResult({
    required this.point,
    required this.totalMm,
    required this.incomplete,
    required this.series,
  });
}

class SearchLocation {
  final String displayName;
  final String shortName;
  final double lat;
  final double lon;
  final List<double>? boundingBox;
  final bool isPinned;

  const SearchLocation({
    required this.displayName,
    required this.shortName,
    required this.lat,
    required this.lon,
    this.boundingBox,
    this.isPinned = false,
  });

  SearchLocation copyWith({bool? isPinned}) {
    return SearchLocation(
      displayName: displayName,
      shortName: shortName,
      lat: lat,
      lon: lon,
      boundingBox: boundingBox,
      isPinned: isPinned ?? this.isPinned,
    );
  }
}
