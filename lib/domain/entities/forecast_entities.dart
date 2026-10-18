import 'package:flutter/foundation.dart';

/// Weather condition symbol on map coordinates.
@immutable
class ForecastSymbolPoint {
  final int code;
  final double lat;
  final double lon;
  final String? url;

  const ForecastSymbolPoint({
    required this.code,
    required this.lat,
    required this.lon,
    this.url,
  });

  factory ForecastSymbolPoint.fromJson(Map<String, dynamic> json) {
    final coords = json['coordenades'] as Map<String, dynamic>? ?? {};
    return ForecastSymbolPoint(
      code: (json['codi'] as num?)?.toInt() ?? 1,
      lat: (coords['latitud'] as num?)?.toDouble() ?? 0.0,
      lon: (coords['longitud'] as num?)?.toDouble() ?? 0.0,
      url: json['url'] as String?,
    );
  }
}

/// Wind forecast symbol with direction and Beaufort speed scale.
@immutable
class ForecastWindPoint {
  final int direction;
  final String speed;
  final String beaufort;
  final double lat;
  final double lon;

  const ForecastWindPoint({
    required this.direction,
    required this.speed,
    required this.beaufort,
    required this.lat,
    required this.lon,
  });

  factory ForecastWindPoint.fromJson(Map<String, dynamic> json) {
    final coords = json['coordenades'] as Map<String, dynamic>? ?? {};
    return ForecastWindPoint(
      direction: (json['direccio'] as num?)?.toInt() ?? 0,
      speed: json['velocitat']?.toString() ?? '',
      beaufort: json['beaufort']?.toString() ?? '',
      lat: (coords['latitud'] as num?)?.toDouble() ?? 0.0,
      lon: (coords['longitud'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Sea status symbol.
@immutable
class ForecastSeaPoint {
  final int code;
  final double lat;
  final double lon;
  final String? url;

  const ForecastSeaPoint({
    required this.code,
    required this.lat,
    required this.lon,
    this.url,
  });

  factory ForecastSeaPoint.fromJson(Map<String, dynamic> json) {
    final coords = json['coordenades'] as Map<String, dynamic>? ?? {};
    return ForecastSeaPoint(
      code: (json['codi'] as num?)?.toInt() ?? 50,
      lat: (coords['latitud'] as num?)?.toDouble() ?? 0.0,
      lon: (coords['longitud'] as num?)?.toDouble() ?? 0.0,
      url: json['url'] as String?,
    );
  }
}

/// Collection of symbol points for a period (morning / afternoon).
@immutable
class ForecastPeriodSymbols {
  final List<ForecastSymbolPoint> sky;
  final List<ForecastSeaPoint> sea;
  final List<ForecastWindPoint> wind;
  final int? temperatureTendency;

  const ForecastPeriodSymbols({
    this.sky = const [],
    this.sea = const [],
    this.wind = const [],
    this.temperatureTendency,
  });

  factory ForecastPeriodSymbols.fromJson(Map<String, dynamic> json) {
    final simbols = (json['simbols'] is Map<String, dynamic>)
        ? json['simbols'] as Map<String, dynamic>
        : json;
    final rawSky = (simbols['estatDelCel'] ?? simbols['simbols']) as List<dynamic>? ?? [];
    final rawSea = (simbols['estatDelMar'] ?? simbols['estatsMar']) as List<dynamic>? ?? [];
    final rawWind = (simbols['vent'] ?? simbols['vents']) as List<dynamic>? ?? [];

    int? tempTend;
    final rawTend = (json['tendencies'] as List<dynamic>?) ?? [];
    if (rawTend.isNotEmpty && rawTend.first is Map) {
      tempTend = (rawTend.first['valor'] as num?)?.toInt();
    }

    return ForecastPeriodSymbols(
      sky: rawSky
          .whereType<Map<String, dynamic>>()
          .map((e) => ForecastSymbolPoint.fromJson(e))
          .toList(),
      sea: rawSea
          .whereType<Map<String, dynamic>>()
          .map((e) => ForecastSeaPoint.fromJson(e))
          .toList(),
      wind: rawWind
          .whereType<Map<String, dynamic>>()
          .map((e) => ForecastWindPoint.fromJson(e))
          .toList(),
      temperatureTendency: tempTend,
    );
  }
}

/// Descriptive text paragraphs written by official Meteocat meteorologists.
@immutable
class GeneralForecastVariables {
  final String? skyState;
  final String? precipitation;
  final String? temperature;
  final String? visibility;
  final String? wind;

  const GeneralForecastVariables({
    this.skyState,
    this.precipitation,
    this.temperature,
    this.visibility,
    this.wind,
  });

  factory GeneralForecastVariables.fromJson(Map<String, dynamic> json) {
    return GeneralForecastVariables(
      skyState: (json['estatDelCel'] ?? json['estatCel']) as String?,
      precipitation: (json['precipitacions'] ?? json['precipitacio']) as String?,
      temperature: (json['temperatures'] ?? json['temperatura']) as String?,
      visibility: json['visibilitat'] as String?,
      wind: json['vent'] as String?,
    );
  }
}

/// Official SMP (Situació Meteorològica de Perill) warning affectation per comarca.
@immutable
class SmpAlertPeriodAffectation {
  final int comarcaId;
  final double dangerLevel; // 1.0 to 6.0
  final int level;
  final String threshold;

  const SmpAlertPeriodAffectation({
    required this.comarcaId,
    required this.dangerLevel,
    required this.level,
    required this.threshold,
  });

  factory SmpAlertPeriodAffectation.fromJson(Map<String, dynamic> json) {
    return SmpAlertPeriodAffectation(
      comarcaId: ((json['idComarca'] as num?)?.toInt()) ?? 0,
      dangerLevel: ((json['perill'] as num?)?.toDouble()) ?? 1.0,
      level: ((json['nivell'] as num?)?.toInt()) ?? 1,
      threshold: json['llindar']?.toString() ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SmpAlertPeriodAffectation &&
          runtimeType == other.runtimeType &&
          comarcaId == other.comarcaId &&
          dangerLevel == other.dangerLevel &&
          level == other.level &&
          threshold == other.threshold;

  @override
  int get hashCode => Object.hash(comarcaId, dangerLevel, level, threshold);
}

/// Official SMP Alert (e.g. Pluja intensa, Vent, Estat de la Mar, Neu, Calor).
@immutable
class SmpAlert {
  final String? id;
  final String meteorName;
  final String status;
  final String? comment;
  final double maxDanger;
  final DateTime? startDate;
  final DateTime? endDate;
  final List<SmpAlertPeriodAffectation> affectations;

  const SmpAlert({
    this.id,
    required this.meteorName,
    this.status = 'Obert',
    this.comment,
    this.maxDanger = 1.0,
    this.startDate,
    this.endDate,
    this.affectations = const [],
  });

  bool get isActive => status.toLowerCase() != 'tancat';

  /// Whether the alert is active right now (not closed and not past its end time).
  bool get isCurrentlyActive {
    if (!isActive) return false;
    final now = DateTime.now();
    if (endDate != null && now.isAfter(endDate!)) return false;
    return true;
  }

  String get dangerLabel {
    if (maxDanger >= 5) return 'Molt Alt (Vermell)';
    if (maxDanger >= 3) return 'Alt (Taronja)';
    if (maxDanger >= 1) return 'Moderat (Groc)';
    return 'Baix (Verd)';
  }

  int get dangerColorHex {
    if (maxDanger >= 5) return 0xFFE02E2E; // Vermell
    if (maxDanger >= 3) return 0xFFFF8D1A; // Taronja
    if (maxDanger >= 1) return 0xFFFFCC00; // Groc
    return 0xFF34C759; // Verd
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SmpAlert &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          meteorName == other.meteorName &&
          status == other.status &&
          maxDanger == other.maxDanger &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          listEquals(affectations, other.affectations);

  @override
  int get hashCode => Object.hash(
        id,
        meteorName,
        status,
        maxDanger,
        startDate,
        endDate,
        Object.hashAll(affectations),
      );
}

/// Comarcal weather forecast metrics.
@immutable
class ComarcaForecast {
  final int comarcaId;
  final int? skySymbol;
  final int? precipProbability; // 1: null/molt baixa, 2: baixa, 3: mitjana, 4: alta
  final int? precipIntensity;
  final int? precipAccumulation;
  final int? hailLevel;

  const ComarcaForecast({
    required this.comarcaId,
    this.skySymbol,
    this.precipProbability,
    this.precipIntensity,
    this.precipAccumulation,
    this.hailLevel,
  });
}

/// General forecast for one day across Catalonia.
@immutable
class GeneralForecast {
  final DateTime date;
  final String rawDateString;
  final GeneralForecastVariables variables;
  final ForecastPeriodSymbols morning;
  final ForecastPeriodSymbols afternoon;
  final List<ComarcaForecast> morningComarcal;
  final List<ComarcaForecast> afternoonComarcal;
  final List<SmpAlert> alerts;

  const GeneralForecast({
    required this.date,
    required this.rawDateString,
    required this.variables,
    required this.morning,
    required this.afternoon,
    this.morningComarcal = const [],
    this.afternoonComarcal = const [],
    this.alerts = const [],
  });
}

/// Hourly municipal weather prediction data (24h).
@immutable
class MunicipalHourlyForecast {
  final int hour;
  final double? temperature;
  final double? precipitationMm;
  final int? skyCode;
  final String? skyIconUrl;
  final String? skyCondition;
  final double? windSpeedKmH;
  final int? windDirectionDegrees;
  final bool isTomorrow;

  const MunicipalHourlyForecast({
    required this.hour,
    this.temperature,
    this.precipitationMm,
    this.skyCode,
    this.skyIconUrl,
    this.skyCondition,
    this.windSpeedKmH,
    this.windDirectionDegrees,
    this.isTomorrow = false,
  });
}

/// Daily municipal weather prediction for 6-7 days ahead.
@immutable
class MunicipalDailyForecast {
  final String dayLabel; // e.g. "DL. 19"
  final int maxTemp;
  final int minTemp;
  final int precipProbability; // % e.g. 85
  final String? skyIconUrl;

  const MunicipalDailyForecast({
    required this.dayLabel,
    required this.maxTemp,
    required this.minTemp,
    required this.precipProbability,
    this.skyIconUrl,
  });
}

/// Full Municipal weather forecast for a municipality.
@immutable
class MunicipalForecast {
  final String municipalityCode;
  final String municipalityName;
  final String? comarca;
  final List<MunicipalHourlyForecast> hourly;
  final List<MunicipalDailyForecast> daily;
  final List<SmpAlert> alerts;

  const MunicipalForecast({
    required this.municipalityCode,
    required this.municipalityName,
    this.comarca,
    this.hourly = const [],
    this.daily = const [],
    this.alerts = const [],
  });

  MunicipalHourlyForecast? get currentHourForecast {
    if (hourly.isEmpty) return null;
    final currentHour = DateTime.now().hour;
    return hourly.firstWhere(
      (h) => h.hour == currentHour && !h.isTomorrow,
      orElse: () => hourly.firstWhere(
        (h) => h.hour == currentHour,
        orElse: () => hourly.first,
      ),
    );
  }
}

/// Historical observation day metrics from Meteocat XEMA / Gencat Open Data.
@immutable
class HistoricalStationDay {
  final DateTime date;
  final double? meanTemp;
  final double? maxTemp;
  final double? minTemp;
  final double? totalPrecipitationMm;

  const HistoricalStationDay({
    required this.date,
    this.meanTemp,
    this.maxTemp,
    this.minTemp,
    this.totalPrecipitationMm,
  });
}

/// Available historical time ranges for weather station analysis.
enum StationTimeRange {
  oneDay('1D', 'Avui', 1),
  oneWeek('1S', '1 Setmana', 7),
  oneMonth('1M', '1 Mes', 30),
  threeMonths('3M', '3 Mesos', 90),
  nineMonths('9M', '9 Mesos', 270),
  oneYear('1A', '1 Any', 365),
  twoYears('2A', '2 Anys', 730),
  fiveYears('5A', '5 Anys', 1825);

  final String label;
  final String fullTitle;
  final int days;

  const StationTimeRange(this.label, this.fullTitle, this.days);
}
