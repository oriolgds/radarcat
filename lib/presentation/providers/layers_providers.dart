import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/datasources/icgc_remote_datasource.dart';
import '../../data/models/geojson_layer_data.dart';
import '../../domain/entities/app_entities.dart';

final icgcRemoteDataSourceProvider = Provider<ICGCRemoteDataSource>((ref) {
  return ICGCRemoteDataSource();
});

final comarquesDataProvider = FutureProvider<GeoJsonLayerData>((ref) async {
  final ds = ref.watch(icgcRemoteDataSourceProvider);
  return ds.fetchComarques();
});

final municipisDataProvider = FutureProvider<GeoJsonLayerData>((ref) async {
  final ds = ref.watch(icgcRemoteDataSourceProvider);
  return ds.fetchMunicipis();
});

class LayerSettingsNotifier extends StateNotifier<LayerSettings> {
  static const _prefsKey = 'radarcat_layer_prefs_v1';

  LayerSettingsNotifier() : super(const LayerSettings()) {
    _loadFromPrefs();
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final basemapIndex = prefs.getInt('$_prefsKey.basemap');
      final radarModeIndex = prefs.getInt('$_prefsKey.radarMode');
      final radarOpacity = prefs.getDouble('$_prefsKey.radarOpacity');
      final satelliteOpacity = prefs.getDouble('$_prefsKey.satelliteOpacity');
      final comarquesOpacity = prefs.getDouble('$_prefsKey.comarquesOpacity');
      final municipisOpacity = prefs.getDouble('$_prefsKey.municipisOpacity');
      final textOpacity = prefs.getDouble('$_prefsKey.textOpacity');
      final textSize = prefs.getDouble('$_prefsKey.textSize');
      final satelliteEnabled = prefs.getBool('$_prefsKey.satelliteEnabled');
      final cloudsOnly = prefs.getBool('$_prefsKey.cloudsOnly');
      final showMunicipis = prefs.getBool('$_prefsKey.showMunicipis');
      final showLocation = prefs.getBool('$_prefsKey.showLocation');
      final showLegend = prefs.getBool('$_prefsKey.showLegend');
      final showPrediction = prefs.getBool('$_prefsKey.showPrediction');
      final showXemaStations = prefs.getBool('$_prefsKey.showXemaStations');
      final showSmpWarnings = prefs.getBool('$_prefsKey.showSmpWarnings');
      final showLightningLive = prefs.getBool('$_prefsKey.showLightningLive');
      final accumRainOpacity = prefs.getDouble('$_prefsKey.accumRainOpacity');

      state = state.copyWith(
        basemap:
            basemapIndex != null && basemapIndex < BasemapType.values.length
            ? BasemapType.values[basemapIndex]
            : state.basemap,
        radarMode:
            radarModeIndex != null && radarModeIndex < RadarMode.values.length
            ? RadarMode.values[radarModeIndex]
            : state.radarMode,
        radarOpacity: radarOpacity ?? state.radarOpacity,
        satelliteOpacity: satelliteOpacity ?? state.satelliteOpacity,
        comarquesOpacity: comarquesOpacity ?? state.comarquesOpacity,
        municipisOpacity: municipisOpacity ?? state.municipisOpacity,
        textOpacity: textOpacity ?? state.textOpacity,
        textSize: textSize ?? state.textSize,
        accumRainOpacity: accumRainOpacity ?? state.accumRainOpacity,
        satelliteEnabled: satelliteEnabled ?? state.satelliteEnabled,
        cloudsOnly: cloudsOnly ?? state.cloudsOnly,
        showMunicipis: showMunicipis ?? state.showMunicipis,
        showLocation: showLocation ?? state.showLocation,
        showLegend: showLegend ?? state.showLegend,
        showPrediction: showPrediction ?? state.showPrediction,
        showXemaStations: showXemaStations ?? state.showXemaStations,
        showSmpWarnings: showSmpWarnings ?? state.showSmpWarnings,
        showLightningLive: showLightningLive ?? state.showLightningLive,
      );
    } catch (_) {}
  }

  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('$_prefsKey.basemap', state.basemap.index);
      await prefs.setInt('$_prefsKey.radarMode', state.radarMode.index);
      await prefs.setDouble('$_prefsKey.radarOpacity', state.radarOpacity);
      await prefs.setDouble(
        '$_prefsKey.satelliteOpacity',
        state.satelliteOpacity,
      );
      await prefs.setDouble(
        '$_prefsKey.comarquesOpacity',
        state.comarquesOpacity,
      );
      await prefs.setDouble(
        '$_prefsKey.municipisOpacity',
        state.municipisOpacity,
      );
      await prefs.setDouble('$_prefsKey.textOpacity', state.textOpacity);
      await prefs.setDouble('$_prefsKey.textSize', state.textSize);
      await prefs.setDouble(
        '$_prefsKey.accumRainOpacity',
        state.accumRainOpacity,
      );
      await prefs.setBool(
        '$_prefsKey.satelliteEnabled',
        state.satelliteEnabled,
      );
      await prefs.setBool('$_prefsKey.cloudsOnly', state.cloudsOnly);
      await prefs.setBool('$_prefsKey.showMunicipis', state.showMunicipis);
      await prefs.setBool('$_prefsKey.showLocation', state.showLocation);
      await prefs.setBool('$_prefsKey.showLegend', state.showLegend);
      await prefs.setBool('$_prefsKey.showPrediction', state.showPrediction);
      await prefs.setBool(
        '$_prefsKey.showXemaStations',
        state.showXemaStations,
      );
      await prefs.setBool('$_prefsKey.showSmpWarnings', state.showSmpWarnings);
      await prefs.setBool(
        '$_prefsKey.showLightningLive',
        state.showLightningLive,
      );
    } catch (_) {}
  }

  void setBasemap(BasemapType basemap) {
    state = state.copyWith(basemap: basemap);
    _saveToPrefs();
  }

  void setRadarMode(RadarMode mode) {
    state = state.copyWith(radarMode: mode);
    _saveToPrefs();
  }

  void setRadarOpacity(double val) {
    state = state.copyWith(radarOpacity: val.clamp(0.0, 1.0));
    _saveToPrefs();
  }

  void setSatelliteOpacity(double val) {
    state = state.copyWith(satelliteOpacity: val.clamp(0.0, 1.0));
    _saveToPrefs();
  }

  void setComarquesOpacity(double val) {
    state = state.copyWith(comarquesOpacity: val.clamp(0.0, 1.0));
    _saveToPrefs();
  }

  void setMunicipisOpacity(double val) {
    state = state.copyWith(municipisOpacity: val.clamp(0.0, 1.0));
    _saveToPrefs();
  }

  void setTextOpacity(double val) {
    state = state.copyWith(textOpacity: val.clamp(0.0, 1.0));
    _saveToPrefs();
  }

  void setTextSize(double val) {
    state = state.copyWith(textSize: val.clamp(6.0, 24.0));
    _saveToPrefs();
  }

  void setAccumRainOpacity(double val) {
    state = state.copyWith(accumRainOpacity: val.clamp(0.0, 1.0));
    _saveToPrefs();
  }

  void resetOpacitiesAndSizes() {
    state = state.copyWith(
      radarOpacity: 0.8,
      satelliteOpacity: 0.85,
      comarquesOpacity: 0.6,
      municipisOpacity: 0.4,
      textOpacity: 0.9,
      textSize: 11.0,
    );
    _saveToPrefs();
  }

  void toggleSatellite() {
    state = state.copyWith(satelliteEnabled: !state.satelliteEnabled);
    _saveToPrefs();
  }

  void toggleCloudsOnly() {
    state = state.copyWith(cloudsOnly: !state.cloudsOnly);
    _saveToPrefs();
  }

  void toggleMunicipis() {
    state = state.copyWith(showMunicipis: !state.showMunicipis);
    _saveToPrefs();
  }

  void toggleLocation() {
    state = state.copyWith(showLocation: !state.showLocation);
    _saveToPrefs();
  }

  void setShowLocation(bool val) {
    state = state.copyWith(showLocation: val);
    _saveToPrefs();
  }

  void toggleLegend() {
    state = state.copyWith(showLegend: !state.showLegend);
    _saveToPrefs();
  }

  void togglePrediction() {
    state = state.copyWith(showPrediction: !state.showPrediction);
    _saveToPrefs();
  }

  void setShowPrediction(bool val) {
    state = state.copyWith(showPrediction: val);
    _saveToPrefs();
  }

  void toggleXemaStations() {
    state = state.copyWith(showXemaStations: !state.showXemaStations);
    _saveToPrefs();
  }

  void setShowXemaStations(bool val) {
    state = state.copyWith(showXemaStations: val);
    _saveToPrefs();
  }

  void toggleSmpWarnings() {
    state = state.copyWith(showSmpWarnings: !state.showSmpWarnings);
    _saveToPrefs();
  }

  void setShowSmpWarnings(bool val) {
    state = state.copyWith(showSmpWarnings: val);
    _saveToPrefs();
  }

  void toggleLightningLive() {
    state = state.copyWith(showLightningLive: !state.showLightningLive);
    _saveToPrefs();
  }

  void setShowLightningLive(bool val) {
    state = state.copyWith(showLightningLive: val);
    _saveToPrefs();
  }
}

final layerSettingsProvider =
    StateNotifierProvider<LayerSettingsNotifier, LayerSettings>((ref) {
      return LayerSettingsNotifier();
    });
