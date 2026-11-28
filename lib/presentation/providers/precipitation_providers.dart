import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:latlong2/latlong.dart';

import '../../core/utils/geo_math.dart';
import '../../domain/entities/app_entities.dart';
import '../../domain/entities/xema_entities.dart';
import '../../domain/usecases/calculate_precipitation_usecase.dart';
import 'search_providers.dart';
import 'xema_providers.dart';

final calculatePrecipitationUseCaseProvider =
    Provider<CalculatePrecipitationUseCase>((ref) {
      return CalculatePrecipitationUseCase();
    });

class PointPrecipitationState {
  final bool isLoading;
  final LatLng? tappedPoint;
  final String? locationName;
  final PrecipPointResult? result;
  final String? errorMessage;
  final XemaStation? nearestStation;
  final double? stationDistanceKm;
  final XemaStationDetails? stationDetails;
  final bool isRealStationData;

  const PointPrecipitationState({
    this.isLoading = false,
    this.tappedPoint,
    this.locationName,
    this.result,
    this.errorMessage,
    this.nearestStation,
    this.stationDistanceKm,
    this.stationDetails,
    this.isRealStationData = false,
  });

  PointPrecipitationState copyWith({
    bool? isLoading,
    LatLng? tappedPoint,
    String? locationName,
    PrecipPointResult? result,
    String? errorMessage,
    XemaStation? nearestStation,
    double? stationDistanceKm,
    XemaStationDetails? stationDetails,
    bool? isRealStationData,
  }) {
    return PointPrecipitationState(
      isLoading: isLoading ?? this.isLoading,
      tappedPoint: tappedPoint ?? this.tappedPoint,
      locationName: locationName ?? this.locationName,
      result: result ?? this.result,
      errorMessage: errorMessage,
      nearestStation: nearestStation ?? this.nearestStation,
      stationDistanceKm: stationDistanceKm ?? this.stationDistanceKm,
      stationDetails: stationDetails ?? this.stationDetails,
      isRealStationData: isRealStationData ?? this.isRealStationData,
    );
  }
}

class PointPrecipitationNotifier
    extends StateNotifier<PointPrecipitationState> {
  final Ref _ref;

  PointPrecipitationNotifier(this._ref)
    : super(const PointPrecipitationState());

  Future<void> calculateForPoint(LatLng point, {String? locationName}) async {
    // 1. Validate if coordinate is inside Catalonia territory
    if (!GeoMath.isInsideCatalunya(point)) {
      state = PointPrecipitationState(
        isLoading: false,
        tappedPoint: point,
        locationName: locationName ?? 'Punt fora de Catalunya',
        errorMessage: 'Només hi ha dades disponibles per a punts de Catalunya.',
      );
      return;
    }

    final nearest = GeoMath.findNearestStation(point);

    state = PointPrecipitationState(
      isLoading: true,
      tappedPoint: point,
      locationName: locationName,
      nearestStation: nearest?.station,
      stationDistanceKm: nearest?.distanceKm,
    );

    if (locationName == null) {
      _resolveNameAsync(point);
    }

    // 2. Fetch real data from the nearest XEMA weather station
    if (nearest != null) {
      try {
        final xemaDs = _ref.read(xemaRemoteDataSourceProvider);
        final details = await xemaDs.fetchStationDetails(nearest.station.code);

        // Build series from real station observations
        final series = _buildSeriesFromStationDetails(details);
        final realResult = PrecipPointResult(
          point: point,
          totalMm: details.summary.totalPrecipitationMm,
          incomplete: false,
          series: series,
        );

        state = state.copyWith(
          isLoading: false,
          result: realResult,
          stationDetails: details,
          isRealStationData: true,
          errorMessage: null,
        );
        return;
      } catch (_) {
        // Fallback to radar estimation if station scraping fails
      }
    }

    // 3. Fallback: Radar pixel calculation
    try {
      final useCase = _ref.read(calculatePrecipitationUseCaseProvider);
      final res = await useCase.execute(point);
      state = state.copyWith(
        isLoading: false,
        result: res,
        isRealStationData: false,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  /// Directly loads data for a selected XEMA station (e.g. from a map marker).
  Future<void> loadForStation(XemaStation station) async {
    final point = station.coordinates;
    state = PointPrecipitationState(
      isLoading: true,
      tappedPoint: point,
      locationName: station.name,
      nearestStation: station,
      stationDistanceKm: 0.0,
    );

    try {
      final xemaDs = _ref.read(xemaRemoteDataSourceProvider);
      final details = await xemaDs.fetchStationDetails(station.code);
      final series = _buildSeriesFromStationDetails(details);

      final realResult = PrecipPointResult(
        point: point,
        totalMm: details.summary.totalPrecipitationMm,
        incomplete: false,
        series: series,
      );

      state = state.copyWith(
        isLoading: false,
        result: realResult,
        stationDetails: details,
        isRealStationData: true,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  List<PrecipPointSeries> _buildSeriesFromStationDetails(
    XemaStationDetails details,
  ) {
    final series = <PrecipPointSeries>[];
    final precipList = details.precipitationSeries;

    if (precipList.isNotEmpty) {
      // Half-hourly data throughout the day
      var cumulative = 0.0;
      final baseDate = DateTime(
        details.date.year,
        details.date.month,
        details.date.day,
      );
      for (var i = 0; i < precipList.length; i++) {
        cumulative += precipList[i];
        final time = baseDate.add(Duration(minutes: i * 30));
        series.add(PrecipPointSeries(time: time, cumulativeMm: cumulative));
      }
    } else if (details.periods.isNotEmpty) {
      var cumulative = 0.0;
      for (var i = 0; i < details.periods.length; i++) {
        final p = details.periods[i];
        cumulative += p.precipitationMm;
        final time = DateTime.now().subtract(
          Duration(minutes: (details.periods.length - 1 - i) * 30),
        );
        series.add(PrecipPointSeries(time: time, cumulativeMm: cumulative));
      }
    }

    return series;
  }

  void _resolveNameAsync(LatLng point) async {
    try {
      final searchUseCase = _ref.read(searchLocationUseCaseProvider);
      final res = await searchUseCase.reverseGeocode(
        point.latitude,
        point.longitude,
      );
      if (state.tappedPoint == point && state.locationName == null) {
        state = state.copyWith(locationName: res.name);
      }
    } catch (_) {}
  }

  void clear() {
    state = const PointPrecipitationState();
  }
}

final pointPrecipitationProvider =
    StateNotifierProvider<PointPrecipitationNotifier, PointPrecipitationState>((
      ref,
    ) {
      return PointPrecipitationNotifier(ref);
    });
