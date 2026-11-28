import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../data/datasources/meteocat_forecast_remote_datasource.dart';
import '../../data/datasources/meteocat_historical_datasource.dart';
import '../../domain/entities/forecast_entities.dart';

/// Provider for the Meteocat forecast remote data source.
final forecastDataSourceProvider = Provider<MeteocatForecastRemoteDataSource>((
  ref,
) {
  return MeteocatForecastRemoteDataSource();
});

/// Provider for Catalonia's 3-day general weather prediction and official SMP warnings.
final generalForecastProvider = FutureProvider<List<GeneralForecast>>((
  ref,
) async {
  final ds = ref.watch(forecastDataSourceProvider);
  return ds.fetchGeneralForecast();
});

/// Currently selected day index for general prediction (0: Avui, 1: Demà, 2: Passat demà).
final selectedGeneralDayIndexProvider = StateProvider<int>((ref) => 0);

/// Currently selected period for general prediction map symbols (0: Matí, 1: Tarda).
final selectedGeneralPeriodProvider = StateProvider<int>((ref) => 0);

/// Provider for detailed municipal weather forecast (24h hourly + 7-day outlook).
final municipalForecastProvider =
    FutureProvider.family<MunicipalForecast, String>((
      ref,
      municipalityCode,
    ) async {
      final ds = ref.watch(forecastDataSourceProvider);
      return ds.fetchMunicipalForecast(municipalityCode);
    });

/// Provider for the Meteocat historical open data source.
final historicalDataSourceProvider = Provider<MeteocatHistoricalDataSource>((
  ref,
) {
  return MeteocatHistoricalDataSource();
});

/// Selected historical time range for a specific station.
final stationHistoricalRangeProvider =
    StateProvider.family<StationTimeRange, String>((ref, stationCode) {
      return StationTimeRange.oneDay;
    });

/// Provider for historical daily metrics (temperature, precipitation) over [range] for [stationCode].
final stationHistoricalDataProvider =
    FutureProvider.family<
      List<HistoricalStationDay>,
      ({String stationCode, StationTimeRange range})
    >((ref, params) async {
      final ds = ref.watch(historicalDataSourceProvider);
      return ds.fetchHistoricalDailyData(params.stationCode, params.range);
    });
