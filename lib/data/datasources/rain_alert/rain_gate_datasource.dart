/// Day-level forecast gate (RAIN_ALERT_PLAN.md §2.1 / §3.1): one request per
/// day decides whether the engine needs to watch radar at all today.
library;

import 'package:latlong2/latlong.dart';

import '../../../domain/entities/forecast_entities.dart';
import '../../../domain/usecases/rain_alert_types.dart';
import '../../datasources/meteocat_forecast_remote_datasource.dart';
import '../../datasources/meteocat_municipalities_static_data.dart';

class RainGateDataSource {
  final MeteocatForecastRemoteDataSource _forecastDataSource;

  /// Hourly precipitation (mm) above which a local hour joins a risk window.
  static const double riskHourMm = 0.2;

  RainGateDataSource({MeteocatForecastRemoteDataSource? forecastDataSource})
      : _forecastDataSource =
            forecastDataSource ?? MeteocatForecastRemoteDataSource();

  /// Evaluates the gate for the municipality nearest to [point] over
  /// [horizonDays] days (1 = today only).
  Future<RainGateResult> evaluateGate(
    LatLng point, {
    int horizonDays = 1,
  }) async {
    final municipality =
        MeteocatMunicipalitiesStaticData.findNearest(point.latitude, point.longitude);
    try {
      final forecast = await _forecastDataSource.fetchMunicipalForecast(
        municipality.code,
        fallbackName: municipality.name,
      );
      return _fromForecast(forecast, horizonDays);
    } catch (_) {
      // A failed gate must never unlock radar polling (plan §3.4 spirit):
      // report not-ok, which reads as "sleep" downstream.
      return RainGateResult(
        municipalityCode: municipality.code,
        municipalityName: municipality.name,
        dayMaxProbPercent: 0,
        riskWindows: const [],
        ok: false,
      );
    }
  }

  RainGateResult _fromForecast(MunicipalForecast forecast, int horizonDays) {
    final daily = forecast.daily.take(horizonDays).toList();
    var dayMaxProb = 0;
    for (final day in daily) {
      dayMaxProb = dayMaxProb > day.precipProbability
          ? dayMaxProb
          : day.precipProbability;
    }

    // Risk windows from the hourly expected-precipitation curve of the
    // evaluated horizon. Group contiguous wet hours into windows.
    final wetHours = <int>[];
    for (final hour in forecast.hourly) {
      final inHorizon = hour.isTomorrow ? horizonDays >= 2 : true;
      if (!inHorizon) continue;
      final precip = hour.precipitationMm ?? 0.0;
      if (precip >= riskHourMm) {
        wetHours.add(hour.isTomorrow ? hour.hour + 24 : hour.hour);
      }
    }

    final windows = <RainRiskWindow>[];
    var runStart = -1;
    for (var h = 0; h <= 48; h++) {
      final wet = h < 48 && wetHours.contains(h);
      if (wet && runStart < 0) {
        runStart = h;
      } else if (!wet && runStart >= 0) {
        windows.add(
          RainRiskWindow(
            startHour: runStart % 24,
            endHour: h % 24,
          ),
        );
        runStart = -1;
      }
    }

    return RainGateResult(
      municipalityCode: forecast.municipalityCode,
      municipalityName: forecast.municipalityName,
      dayMaxProbPercent: dayMaxProb,
      riskWindows: windows,
      ok: forecast.hourly.isNotEmpty || forecast.daily.isNotEmpty,
    );
  }
}
