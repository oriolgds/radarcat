import 'package:latlong2/latlong.dart';

/// Represents a meteorological station from the Meteocat XEMA network
/// (Xarxa d'Estacions Meteorològiques Automàtiques de Catalunya).
class XemaStation {
  final String code;
  final String name;
  final double lat;
  final double lon;
  final double altitude;
  final String municipality;
  final String comarca;
  final String status;
  final double? currentTemperature;
  final double? currentPrecipitation;

  const XemaStation({
    required this.code,
    required this.name,
    required this.lat,
    required this.lon,
    this.altitude = 0.0,
    this.municipality = '',
    this.comarca = '',
    this.status = 'Operativa',
    this.currentTemperature,
    this.currentPrecipitation,
  });

  LatLng get coordinates => LatLng(lat, lon);

  XemaStation copyWith({
    String? code,
    String? name,
    double? lat,
    double? lon,
    double? altitude,
    String? municipality,
    String? comarca,
    String? status,
    double? currentTemperature,
    double? currentPrecipitation,
  }) {
    return XemaStation(
      code: code ?? this.code,
      name: name ?? this.name,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      altitude: altitude ?? this.altitude,
      municipality: municipality ?? this.municipality,
      comarca: comarca ?? this.comarca,
      status: status ?? this.status,
      currentTemperature: currentTemperature ?? this.currentTemperature,
      currentPrecipitation: currentPrecipitation ?? this.currentPrecipitation,
    );
  }

  factory XemaStation.fromJson(Map<String, dynamic> json) {
    final coords = json['coordenades'] as Map<String, dynamic>? ?? {};
    final mun = json['municipi'] as Map<String, dynamic>? ?? {};
    final com = json['comarca'] as Map<String, dynamic>? ?? {};

    return XemaStation(
      code: (json['codi'] ?? json['code'] ?? '').toString(),
      name: (json['nom'] ?? json['name'] ?? '').toString(),
      lat:
          (coords['latitud'] as num?)?.toDouble() ??
          (json['lat'] as num?)?.toDouble() ??
          0.0,
      lon:
          (coords['longitud'] as num?)?.toDouble() ??
          (json['lon'] as num?)?.toDouble() ??
          0.0,
      altitude:
          (json['altitud'] as num?)?.toDouble() ??
          (json['altitude'] as num?)?.toDouble() ??
          0.0,
      municipality: (mun['nom'] ?? json['municipality'] ?? '').toString(),
      comarca: (com['nom'] ?? json['comarca'] ?? '').toString(),
      status: (json['estat'] ?? json['status'] ?? 'Operativa').toString(),
      currentTemperature:
          (json['currentTemperature'] as num?)?.toDouble() ??
          (json['temperatura'] as num?)?.toDouble(),
      currentPrecipitation:
          (json['currentPrecipitation'] as num?)?.toDouble() ??
          (json['precipitacio'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'code': code,
    'name': name,
    'lat': lat,
    'lon': lon,
    'altitude': altitude,
    'municipality': municipality,
    'comarca': comarca,
    'status': status,
    'currentTemperature': currentTemperature,
    'currentPrecipitation': currentPrecipitation,
  };
}

/// Daily meteorological summary from XEMA ("Resum diari").
class XemaDailySummary {
  final double? avgTemp;
  final double? maxTemp;
  final String? maxTempTime;
  final double? minTemp;
  final String? minTempTime;
  final double? avgHumidity;
  final double totalPrecipitationMm;
  final double? maxWindGust;
  final double? maxWindGustDirection;
  final String? maxWindGustTime;
  final double? solarRadiation;
  final double? avgPressure;

  const XemaDailySummary({
    this.avgTemp,
    this.maxTemp,
    this.maxTempTime,
    this.minTemp,
    this.minTempTime,
    this.avgHumidity,
    this.totalPrecipitationMm = 0.0,
    this.maxWindGust,
    this.maxWindGustDirection,
    this.maxWindGustTime,
    this.solarRadiation,
    this.avgPressure,
  });
}

/// An individual semi-hourly observation period ("Dades de període").
class XemaObservationPeriod {
  final String period; // e.g. "13:00 - 13:30"
  final double? tempAvg;
  final double? tempMax;
  final double? tempMin;
  final double? humidity;
  final double precipitationMm;
  final double? windSpeed;
  final double? windDirection;
  final double? windGust;
  final double? solarRadiation;
  final double? pressure;

  const XemaObservationPeriod({
    required this.period,
    this.tempAvg,
    this.tempMax,
    this.tempMin,
    this.humidity,
    this.precipitationMm = 0.0,
    this.windSpeed,
    this.windDirection,
    this.windGust,
    this.solarRadiation,
    this.pressure,
  });
}

/// Comprehensive details of a station for a given day.
class XemaStationDetails {
  final XemaStation station;
  final DateTime date;
  final XemaDailySummary summary;
  final List<XemaObservationPeriod> periods;
  final List<double> precipitationSeries;
  final List<double> temperatureSeries;
  final List<double> humiditySeries;
  final List<double> windSpeedSeries;
  final List<double> windDirectionSeries;
  final String? lastUpdateUtc;

  const XemaStationDetails({
    required this.station,
    required this.date,
    required this.summary,
    required this.periods,
    this.precipitationSeries = const [],
    this.temperatureSeries = const [],
    this.humiditySeries = const [],
    this.windSpeedSeries = const [],
    this.windDirectionSeries = const [],
    this.lastUpdateUtc,
  });
}
