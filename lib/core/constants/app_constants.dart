import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:latlong2/latlong.dart';

/// Constants used throughout the RadarCAT application.
class AppConstants {
  AppConstants._();

  // General Map Config
  static const LatLng catalunyaCenter = LatLng(41.7, 1.8);
  static const double defaultZoom = 8.0;
  static const double minZoom = 6.0;
  static const double maxZoom = 18.0;
  static const int radarNativeZoom = 7;
  static const double comarquesLabelMinZoom = 9.2;

  // Radar Timeline & Intervals
  static const int intervalMinutes = 6;
  static const int timelineLength = 27; // 27 frames * 6min = ~2.7 hours
  static const int predictionFramesCount =
      10; // 10 frames * 6min = 60 min (1 hour prediction)
  static const int accumFrameCount =
      11; // 11 frames = 10 intervals * 6min = 60 min (1 hour)
  static const int animationSpeedMs = 280; // 280ms per frame for smooth interpolation
  static const int loopPauseMs = 1000; // 1s pause at the end of loop
  static const int radarPollBaseMs = 60000; // 60s
  static const int radarPollMaxMs = 300000; // 5 min

  // Satellite (EUMETSAT)
  static const String eumetsatWmsUrl =
      'https://view.eumetsat.int/geoserver/wms';
  static const String eumetsatLayer = 'mtg_fd:rgb_geocolour';
  static const int satelliteStepMinutes = 10;
  static const int satelliteRefreshIntervalMs = 120000;

  // Tile and WFS/WMS URLs
  static const String rainUrlTemplate =
      'https://static-m.meteo.cat/tiles/radar/{any}/{mes}/{dia}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png';
  static const String adveccioUrlTemplate =
      'https://static-m.meteo.cat/tiles/adveccio/{anyPrediccio}/{mesPrediccio}/{diaPrediccio}/{any}/{mes}/{dia}/{horaPrediccio}/{minutPrediccio}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png';
  static const String snowUrlTemplate =
      'https://static-m.meteo.cat/tiles/plujaneu/{any}/{mes}/{dia}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png';
  static const String radarLlampsUrlTemplate =
      'https://static-m.meteo.cat/tiles/combinada/{any}/{mes}/{dia}/{hora}/{minut}/6/{z}/000/000/{x}/000/000/{y}.png';
  static const String accumRainUrlTemplate =
      'https://static-m.meteo.cat/tiles/acumulada/1h/{any}/{mes}/{dia}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png';

  static String get cartoLightUrl {
    String? key;
    try {
      if (dotenv.isInitialized) {
        key = dotenv.maybeGet('CARTO');
      }
    } catch (_) {}
    final base =
        'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png';
    return key != null && key.isNotEmpty ? '$base?key=$key' : base;
  }

  static const List<String> cartoSubdomains = ['a', 'b', 'c', 'd'];

  static const String osmUrl =
      'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const List<String> osmSubdomains = ['a', 'b', 'c'];

  static const String googleMapsUrl =
      'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}';

  static const String pnoaWmsUrl =
      'https://www.ign.es/wms-inspire/pnoa-ma?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetMap&BBOX={bbox}&CRS=EPSG:3857&WIDTH=256&HEIGHT=256&LAYERS=OI.OrthoimageCoverage&STYLES=&FORMAT=image/jpeg';

  static const String hillshadeUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/Elevation/World_Hillshade/MapServer/tile/{z}/{y}/{x}';

  static const String comarquesWfsUrl =
      'https://geoserveis.icgc.cat/servei/catalunya/divisions-administratives/wfs?SERVICE=WFS&VERSION=2.0.0&REQUEST=GetFeature&TYPENAME=divisions_administratives_comarques_1000000&OUTPUTFORMAT=geojson&SRSNAME=EPSG:4326';

  static const String municipisWfsUrl =
      'https://geoserveis.icgc.cat/servei/catalunya/divisions-administratives/wfs?SERVICE=WFS&VERSION=2.0.0&REQUEST=GetFeature&TYPENAME=divisions_administratives_municipis_1000000&OUTPUTFORMAT=geojson&SRSNAME=EPSG:4326';

  static const String nominatimSearchUrl =
      'https://nominatim.openstreetmap.org/search';
  static const String catalunyaViewbox = '0.15,42.9,3.4,40.5';

  // Rain Intensity Palette & Labels
  static const List<String> rainHexColors = [
    '#7E1BCE',
    '#4214C9',
    '#151AE8',
    '#0328FF',
    '#01DEFE',
    '#00FFB2',
    '#08FF36',
    '#64FF00',
    '#A8FF00',
    '#EEFF00',
    '#FDB700',
    '#FF7B00',
    '#FF3B00',
    '#E40000',
    '#C5002C',
    '#ED006A',
    '#F300C3',
    '#E300FF',
    '#FFFFFF',
  ];

  static const List<double> rainIntensityMmh = [
    0.1,
    0.2,
    0.5,
    1.0,
    1.5,
    2.0,
    3.0,
    4.0,
    5.0,
    6.0,
    8.0,
    10.0,
    15.0,
    20.0,
    30.0,
    40.0,
    60.0,
    80.0,
    100.0,
  ];

  // Snow Palette
  static const List<String> snowHexColors = [
    '#F9C7CB',
    '#F49F9F',
    '#EE7777',
    '#E94F4F',
    '#D73030',
    '#A61C1C',
    '#DDF5CD',
    '#BDF2AA',
    '#91F080',
    '#54E747',
    '#1EAA14',
    '#098402',
    '#CAECFA',
    '#9FCAE6',
    '#73A8D3',
    '#4A87C1',
    '#2264AC',
    '#0D4293',
  ];

  // Accumulated Rain Bins (mm in 1h)
  static const List<double> accumBinsMm = [
    0.1,
    1.0,
    2.0,
    3.0,
    5.0,
    7.0,
    10.0,
    13.0,
    17.0,
    21.0,
    26.0,
    32.0,
    40.0,
    50.0,
    65.0,
    80.0,
    100.0,
    130.0,
    160.0,
  ];

  static const Color accumNoRainGray = Color(0xFFAFAFAF);

  static List<Color> parseHexColors(List<String> hexList) {
    return hexList.map((hex) {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    }).toList();
  }
}
