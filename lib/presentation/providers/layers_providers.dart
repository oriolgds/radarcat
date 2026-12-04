import 'dart:async';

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

  /// Debounce timer for persisting layer settings. Slider drags fire setter
  // calls at 60–120 Hz; we only want to hit SharedPreferences once after the
  // user stops changing values (debounce ~300 ms), so the UI thread isn't
  // churning on async disk I/O during every drag frame.
  Timer? _prefsDebounce;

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
        satelliteEnabled: satelliteEnabled ?? state.satelliteEnabled,
        cloudsOnly: cloudsOnly ?? state.cloudsOnly,
        showMunicipis: showMunicipis ?? state.showMunicipis,
        showLocation: showLocation ?? state.showLocation,
        showLegend: showLegend ?? state.showLegend,
        showPrediction: showPrediction ?? state.showPrediction,
        showXemaStations: showXemaStations ?? state.showXemaStations,
      );
    } catch (_) {}
  }

  /// Persists all layer settings to SharedPreferences, debounced so that
  /// rapid slider/switch changes during a drag only write once after the user
  /// stops (default 300 ms). Call [_saveToPrefsDebounced] from setters.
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
    } catch (_) {}
  }

  void _saveToPrefsDebounced() {
    _prefsDebounce?.cancel();
    _prefsDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_saveToPrefs());
    });
  }

  @override
  void dispose() {
    _prefsDebounce?.cancel();
    super.dispose();
  }

  void setBasemap(BasemapType basemap) {
    state = state.copyWith(basemap: basemap);
    _saveToPrefsDebounced();
  }

  void setRadarMode(RadarMode mode) {
    state = state.copyWith(radarMode: mode);
    _saveToPrefsDebounced();
  }

  void setRadarOpacity(double val) {
    state = state.copyWith(radarOpacity: val.clamp(0.0, 1.0));
    _saveToPrefsDebounced();
  }

  void setSatelliteOpacity(double val) {
    state = state.copyWith(satelliteOpacity: val.clamp(0.0, 1.0));
    _saveToPrefsDebounced();
  }

  void setComarquesOpacity(double val) {
    state = state.copyWith(comarquesOpacity: val.clamp(0.0, 1.0));
    _saveToPrefsDebounced();
  }

  void setMunicipisOpacity(double val) {
    state = state.copyWith(municipisOpacity: val.clamp(0.0, 1.0));
    _saveToPrefsDebounced();
  }

  void setTextOpacity(double val) {
    state = state.copyWith(textOpacity: val.clamp(0.0, 1.0));
    _saveToPrefsDebounced();
  }

  void setTextSize(double val) {
    state = state.copyWith(textSize: val.clamp(6.0, 24.0));
    _saveToPrefsDebounced();
  }

  void setAccumRainOpacity(double val) {
    state = state.copyWith(accumRainOpacity: val.clamp(0.0, 1.0));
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
    _saveToPrefsDebounced();
  }

  void toggleSatellite() {
    state = state.copyWith(satelliteEnabled: !state.satelliteEnabled);
    _saveToPrefsDebounced();
  }

  void toggleCloudsOnly() {
    state = state.copyWith(cloudsOnly: !state.cloudsOnly);
    _saveToPrefsDebounced();
  }

  void toggleMunicipis() {
    state = state.copyWith(showMunicipis: !state.showMunicipis);
    _saveToPrefsDebounced();
  }

  void toggleLocation() {
    state = state.copyWith(showLocation: !state.showLocation);
    _saveToPrefsDebounced();
  }

  void setShowLocation(bool val) {
    state = state.copyWith(showLocation: val);
    _saveToPrefsDebounced();
  }

  void toggleLegend() {
    state = state.copyWith(showLegend: !state.showLegend);
    _saveToPrefsDebounced();
  }

  void togglePrediction() {
    state = state.copyWith(showPrediction: !state.showPrediction);
    _saveToPrefsDebounced();
  }

  void setShowPrediction(bool val) {
    state = state.copyWith(showPrediction: val);
    _saveToPrefsDebounced();
  }

  void toggleXemaStations() {
    state = state.copyWith(showXemaStations: !state.showXemaStations);
    _saveToPrefsDebounced();
  }

  void setShowXemaStations(bool val) {
    state = state.copyWith(showXemaStations: val);
    _saveToPrefsDebounced();
  }
}

final layerSettingsProvider =
    StateNotifierProvider<LayerSettingsNotifier, LayerSettings>((ref) {
      return LayerSettingsNotifier();
    });
