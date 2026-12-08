import 'dart:convert';
import 'dart:isolate';

import 'package:dio/dio.dart';

import '../../domain/entities/xema_entities.dart';
import 'xema_stations_static_data.dart';

/// Remote data source responsible for scraping and parsing Meteocat XEMA data:
/// 1. Map of all 189 stations and current observations (https://meteo.cat/observacions/xema)
/// 2. Detailed station history, summary, graphs and period tables (https://meteo.cat/observacions/xema/dades?codi=...)
class MeteocatXemaRemoteDataSource {
  final Dio _dio;

  static const String xemaMapUrl = 'https://meteo.cat/observacions/xema';
  static const String xemaDadesUrl =
      'https://meteo.cat/observacions/xema/dades';

  // In-memory cache for all stations
  List<XemaStation>? _cachedStations;
  Map<String, Map<String, dynamic>> _cachedLatestObservations = {};
  DateTime? _stationsCacheTime;
  static const Duration _cacheTtl = Duration(minutes: 15);

  // In-memory cache for station details by station code
  final Map<String, ({XemaStationDetails details, DateTime fetchedAt})>
  _detailsCache = {};

  MeteocatXemaRemoteDataSource({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
              headers: {
                'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
                'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
                'Accept-Language': 'ca,es,en;q=0.9',
              },
            ),
          );

  /// Returns all 189 XEMA stations with metadata, optionally refreshed from Meteocat.
  Future<List<XemaStation>> fetchAllStations({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedStations != null &&
        _stationsCacheTime != null &&
        DateTime.now().difference(_stationsCacheTime!) < _cacheTtl) {
      return _cachedStations!;
    }

    try {
      final response = await _dio.get<String>(
        xemaMapUrl,
        options: Options(responseType: ResponseType.plain),
      );

      if (response.statusCode == 200 && response.data != null) {
        // Regex passes + jsonDecode over the full station map page — parse
        // on a background isolate (plan §4.2 main-isolate spikes).
        final parsed = await Isolate.run(
          () => parseStationsFromHtml(response.data!),
        );
        if (parsed.stations.isNotEmpty) {
          _cachedStations = parsed.stations;
          _cachedLatestObservations = parsed.latestObservations;
          _stationsCacheTime = DateTime.now();
          return _cachedStations!;
        }
      }
    } catch (_) {
      // Graceful fallback to static precompiled stations
    }

    _cachedStations ??= XemaStationsStaticData.stations;
    return _cachedStations!;
  }

  /// Returns the latest observation map for a specific station if available from the map page.
  Map<String, dynamic>? getCachedObservationForStation(String stationCode) {
    return _cachedLatestObservations[stationCode];
  }

  /// Parses `var meta` and `var dades` from the XEMA map HTML page.
  static ({
    List<XemaStation> stations,
    Map<String, Map<String, dynamic>> latestObservations,
  })
  parseStationsFromHtml(String html) {
    final stations = <XemaStation>[];
    final latestObs = <String, Map<String, dynamic>>{};

    try {
      // 1. Extract metadata
      final metaRegex = RegExp(
        r'var\s+meta\s*=\s*(\{.*?\});\s*Meteocat\.mapaEstacions',
        dotAll: true,
      );
      final metaMatch = metaRegex.firstMatch(html);
      if (metaMatch != null) {
        final metaJson =
            jsonDecode(metaMatch.group(1)!) as Map<String, dynamic>;
        for (final entry in metaJson.entries) {
          final val = entry.value as Map<String, dynamic>;
          stations.add(XemaStation.fromJson(val));
        }
      }

      // 2. Extract recent observation values
      final dadesRegex = RegExp(
        r'var\s+dades\s*=\s*(\{.*?\});\s*var\s+meta',
        dotAll: true,
      );
      final dadesMatch = dadesRegex.firstMatch(html);
      if (dadesMatch != null) {
        final dadesJson =
            jsonDecode(dadesMatch.group(1)!) as Map<String, dynamic>;
        final timestamps = dadesJson.keys.toList()..sort();
        if (timestamps.isNotEmpty) {
          final latestTs = timestamps.last;
          final stationsData =
              dadesJson[latestTs] as Map<String, dynamic>? ?? {};
          for (final entry in stationsData.entries) {
            if (entry.value is Map<String, dynamic>) {
              latestObs[entry.key] = entry.value as Map<String, dynamic>;
            }
          }
        }
      }

      // 3. Attach latest temperature and precipitation into each station
      for (var i = 0; i < stations.length; i++) {
        final st = stations[i];
        final obs = latestObs[st.code];
        if (obs != null) {
          final temp = (obs['temperatura'] as num?)?.toDouble();
          final precip = (obs['precipitacio'] as num?)?.toDouble();
          stations[i] = st.copyWith(
            currentTemperature: temp,
            currentPrecipitation: precip,
          );
        }
      }
    } catch (_) {}

    return (stations: stations, latestObservations: latestObs);
  }

  /// Fetches comprehensive details for a specific station (daily summary, graphs, and period table).
  Future<XemaStationDetails> fetchStationDetails(
    String stationCode, {
    DateTime? date,
    bool forceRefresh = false,
  }) async {
    final cacheKey =
        '$stationCode-${date?.toIso8601String().substring(0, 10) ?? 'today'}';
    if (!forceRefresh && _detailsCache.containsKey(cacheKey)) {
      final cached = _detailsCache[cacheKey]!;
      if (DateTime.now().difference(cached.fetchedAt) <
          const Duration(minutes: 5)) {
        return cached.details;
      }
    }

    var url = '$xemaDadesUrl?codi=$stationCode';
    if (date != null) {
      final y = date.year.toString().padLeft(4, '0');
      final m = date.month.toString().padLeft(2, '0');
      final d = date.day.toString().padLeft(2, '0');
      url += '&dia=$y-$m-${d}T00:00Z';
    }

    final response = await _dio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain),
    );

    if (response.statusCode != 200 || response.data == null) {
      throw Exception(
        'No s\'han pogut descarregar les dades de l\'estació $stationCode.',
      );
    }

    // Resolve station metadata (fallback to static list if needed)
    final allStations = _cachedStations ?? XemaStationsStaticData.stations;
    final station = allStations.firstWhere(
      (s) => s.code == stationCode,
      orElse: () =>
          XemaStation(code: stationCode, name: stationCode, lat: 0, lon: 0),
    );

    final details = await Isolate.run(
      () => parseStationDetailsFromHtml(
        html: response.data!,
        station: station,
        targetDate: date ?? DateTime.now(),
      ),
    );

    _detailsCache[cacheKey] = (details: details, fetchedAt: DateTime.now());
    return details;
  }

  /// Parses the station HTML page into a structured [XemaStationDetails] instance.
  static XemaStationDetails parseStationDetailsFromHtml({
    required String html,
    required XemaStation station,
    required DateTime targetDate,
  }) {
    // 1. Parse Daily Summary ("Resum diari") table
    final summary = parseDailySummary(html);

    // 2. Parse graph series arrays from scripts
    final graphSeries = parseGraphSeries(html);

    // 3. Parse observation periods ("Dades de període") table
    final periods = parseObservationPeriods(html);

    // Extract station name if available from HTML title
    var updatedStation = station;
    final titleMatch = RegExp(r'<title>(.*?) \| Meteocat</title>')
        .firstMatch(html);
    if (titleMatch != null) {
      var rawTitle = titleMatch.group(1)!;
      rawTitle = rawTitle
          .replaceAll("Dades de l'estaci&oacute; autom&agrave;tica ", '')
          .replaceAll("Dades de l'estació automàtica ", '')
          .trim();
      if (rawTitle.isNotEmpty && station.name.isEmpty) {
        updatedStation = XemaStation(
          code: station.code,
          name: rawTitle,
          lat: station.lat,
          lon: station.lon,
          altitude: station.altitude,
          municipality: station.municipality,
          comarca: station.comarca,
          status: station.status,
        );
      }
    }

    return XemaStationDetails(
      station: updatedStation,
      date: targetDate,
      summary: summary,
      periods: periods,
      precipitationSeries: graphSeries.precip,
      temperatureSeries: graphSeries.temp,
      humiditySeries: graphSeries.humidity,
      windSpeedSeries: graphSeries.windSpeed,
      windDirectionSeries: graphSeries.windDirection,
      lastUpdateUtc: graphSeries.lastUpdateUtc,
    );
  }

  /// Extracts the daily summary metrics from HTML.
  static XemaDailySummary parseDailySummary(String html) {
    double? avgTemp;
    double? maxTemp;
    String? maxTempTime;
    double? minTemp;
    String? minTempTime;
    double? avgHumidity;
    double totalPrecip = 0.0;
    double? maxGust;
    double? maxGustDir;
    String? maxGustTime;
    double? solarRad;
    double? avgPressure;

    // Iterate through table rows
    final rowRegex = RegExp(
      r'<tr[^>]*>\s*<th[^>]*>(.*?)</th>(.*?)</tr>',
      dotAll: true,
    );
    for (final match in rowRegex.allMatches(html)) {
      final rawKey = match.group(1)!.replaceAll(RegExp(r'<.*?>'), '').trim();
      final tdBlock = match.group(2)!;
      final cells = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true)
          .allMatches(tdBlock)
          .map((m) => m.group(1)!.replaceAll(RegExp(r'<.*?>'), '').trim())
          .toList();

      if (cells.isEmpty) continue;

      if (rawKey.contains('Temperatura mitjana')) {
        avgTemp = _parseDouble(cells.first);
      } else if (rawKey.contains('Temperatura màxima')) {
        maxTemp = _parseDouble(cells.first);
        if (cells.length > 1) maxTempTime = cells[1];
      } else if (rawKey.contains('Temperatura mínima')) {
        minTemp = _parseDouble(cells.first);
        if (cells.length > 1) minTempTime = cells[1];
      } else if (rawKey.contains('Humitat relativa mitjana')) {
        avgHumidity = _parseDouble(cells.first);
      } else if (rawKey.contains('Precipitació acumulada')) {
        totalPrecip = _parseDouble(cells.first) ?? 0.0;
      } else if (rawKey.contains('Ratxa màxima del vent')) {
        final val = cells.first; // e.g. "24.5 km/h - 237º"
        final parts = val.split('-');
        if (parts.isNotEmpty) {
          maxGust = _parseDouble(parts.first);
          if (parts.length > 1) {
            maxGustDir = _parseDouble(parts[1].replaceAll('º', ''));
          }
        }
        if (cells.length > 1) maxGustTime = cells[1];
      } else if (rawKey.contains('Pressió atmosfèrica mitjana')) {
        avgPressure = _parseDouble(cells.first);
      } else if (rawKey.contains('Irradiació solar global')) {
        solarRad = _parseDouble(cells.first);
      }
    }

    return XemaDailySummary(
      avgTemp: avgTemp,
      maxTemp: maxTemp,
      maxTempTime: maxTempTime,
      minTemp: minTemp,
      minTempTime: minTempTime,
      avgHumidity: avgHumidity,
      totalPrecipitationMm: totalPrecip,
      maxWindGust: maxGust,
      maxWindGustDirection: maxGustDir,
      maxWindGustTime: maxGustTime,
      solarRadiation: solarRad,
      avgPressure: avgPressure,
    );
  }

  /// Extracts graph series arrays passed to `Meteocat.grafiquesEstacions.*`.
  static ({
    List<double> precip,
    List<double> temp,
    List<double> humidity,
    List<double> windSpeed,
    List<double> windDirection,
    String? lastUpdateUtc,
  })
  parseGraphSeries(String html) {
    List<double> precip = [];
    List<double> temp = [];
    List<double> hum = [];
    List<double> windSpeed = [];
    List<double> windDir = [];
    String? updateTime;

    // Precipitation graph
    final pMatch = RegExp(
      r"renderitzarGraficaPrecipitacio\(\s*\{.*?'precipitacio'\s*:\s*(\[[^\]]+\])",
      dotAll: true,
    ).firstMatch(html);
    if (pMatch != null) {
      precip = _parseNumList(pMatch.group(1)!);
    }

    // Temperature & Humidity graph
    final thBlock = RegExp(
      r'renderitzarGraficaTemperaturaHumitat\(\s*\{(.*?)\}\s*\);',
      dotAll: true,
    ).firstMatch(html);
    if (thBlock != null) {
      final block = thBlock.group(1)!;
      final tMatch = RegExp(r"'temperatura'\s*:\s*(\[[^\]]+\])")
          .firstMatch(block);
      if (tMatch != null) temp = _parseNumList(tMatch.group(1)!);

      final hMatch = RegExp(r"'humitat'\s*:\s*(\[[^\]]+\])").firstMatch(block);
      if (hMatch != null) hum = _parseNumList(hMatch.group(1)!);

      final dMatch = RegExp(r"'data'\s*:\s*'([^']+)'").firstMatch(block);
      if (dMatch != null) updateTime = dMatch.group(1);
    }

    // Wind graph
    final wBlock = RegExp(
      r'renderitzarGraficaVelocitatDireccioVent\(\s*\{(.*?)\}\s*\);',
      dotAll: true,
    ).firstMatch(html);
    if (wBlock != null) {
      final block = wBlock.group(1)!;
      final wsMatch = RegExp(r"'velocitatVent'\s*:\s*(\[[^\]]+\])")
          .firstMatch(block);
      if (wsMatch != null) windSpeed = _parseNumList(wsMatch.group(1)!);

      final wdMatch = RegExp(r"'direccioVent'\s*:\s*(\[[^\]]+\])")
          .firstMatch(block);
      if (wdMatch != null) windDir = _parseNumList(wdMatch.group(1)!);
    }

    return (
      precip: precip,
      temp: temp,
      humidity: hum,
      windSpeed: windSpeed,
      windDirection: windDir,
      lastUpdateUtc: updateTime,
    );
  }

  /// Extracts the half-hourly observation table ("Dades de període").
  static List<XemaObservationPeriod> parseObservationPeriods(String html) {
    final periods = <XemaObservationPeriod>[];

    // Find table containing "Dades de període"
    final tableMatch = RegExp(
      r'<caption>Dades de per&iacute;ode</caption>(.*?)(?:</table>|$)',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(html);

    final tableHtml = tableMatch != null ? tableMatch.group(1)! : html;

    // Detect column mapping from header row if available
    final headerRowMatch = RegExp(
      r'<tr[^>]*>(.*?)</tr>',
      dotAll: true,
    ).firstMatch(tableHtml);

    int? tempAvgCol;
    int? tempMaxCol;
    int? tempMinCol;
    int? humidityCol;
    int? precipCol;
    int? windSpeedCol;
    int? windDirCol;
    int? windGustCol;
    int? pressureCol;
    int? radiationCol;

    if (headerRowMatch != null) {
      final thMatches = RegExp(
        r'<th[^>]*>(.*?)</th>',
        dotAll: true,
      ).allMatches(headerRowMatch.group(1)!).toList();

      // thMatches[0] is typically the period header (scope="col" or class="sortable")
      // Data cells (<td>) correspond to thMatches starting from index 1.
      if (thMatches.length > 1) {
        for (var i = 1; i < thMatches.length; i++) {
          final thFull = thMatches[i].group(0)!.toLowerCase();
          final thContent = thMatches[i].group(1)!;

          // Check tooltip span or stripped text
          final tooltipMatch = RegExp(
            r'<span[^>]*class="tooltip"[^>]*>([^<]+)</span>',
            caseSensitive: false,
          ).firstMatch(thContent);
          final abbr =
              (tooltipMatch != null
                      ? tooltipMatch.group(1)!
                      : thContent.replaceAll(RegExp(r'<.*?>'), ' '))
                  .trim()
                  .toUpperCase();

          final colIdx = i - 1;

          if (abbr == 'TM' || thFull.contains('temperatura mitjana')) {
            tempAvgCol ??= colIdx;
          } else if (abbr == 'TX' ||
              thFull.contains('temperatura m&agrave;xima') ||
              thFull.contains('temperatura màxima')) {
            tempMaxCol ??= colIdx;
          } else if (abbr == 'TN' ||
              thFull.contains('temperatura m&iacute;nima') ||
              thFull.contains('temperatura mínima')) {
            tempMinCol ??= colIdx;
          } else if (abbr == 'HRM' || thFull.contains('humitat')) {
            humidityCol ??= colIdx;
          } else if (abbr == 'PPT' || thFull.contains('precipitaci')) {
            precipCol ??= colIdx;
          } else if (abbr.startsWith('VVM') ||
              thFull.contains('velocitat mitjana')) {
            windSpeedCol ??= colIdx;
          } else if (abbr.startsWith('DVM') || thFull.contains('direcci')) {
            windDirCol ??= colIdx;
          } else if (abbr.startsWith('VVX') || thFull.contains('ratxa')) {
            windGustCol ??= colIdx;
          } else if (abbr == 'PM' ||
              abbr.startsWith('PM') ||
              thFull.contains('pressi') ||
              thFull.contains('hpa')) {
            pressureCol ??= colIdx;
          } else if (abbr == 'RS' ||
              abbr.startsWith('RS') ||
              thFull.contains('irradi') ||
              thFull.contains('radiaci') ||
              thFull.contains('w/m')) {
            radiationCol ??= colIdx;
          }
        }
      }
    }

    final rowRegex = RegExp(
      r'<tr[^>]*>\s*<th[^>]*>(.*?)</th>(.*?)</tr>',
      dotAll: true,
    );

    for (final match in rowRegex.allMatches(tableHtml)) {
      final periodStr = match.group(1)!.replaceAll(RegExp(r'<.*?>'), '').trim();
      // Must match a time format e.g. "00:00 - 00:30"
      if (!periodStr.contains('-') || !periodStr.contains(':')) continue;

      final tdBlock = match.group(2)!;
      final cells = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true)
          .allMatches(tdBlock)
          .map((m) => m.group(1)!.replaceAll(RegExp(r'<.*?>'), '').trim())
          .toList();

      if (cells.isNotEmpty) {
        double? getVal(int? colIdx) {
          if (colIdx != null && colIdx >= 0 && colIdx < cells.length) {
            return _parseDouble(cells[colIdx]);
          }
          return null;
        }

        double? tempAvg = getVal(tempAvgCol);
        double? tempMax = getVal(tempMaxCol);
        double? tempMin = getVal(tempMinCol);
        double? humidity = getVal(humidityCol);
        double? precip = getVal(precipCol);
        double? windSpeed = getVal(windSpeedCol);
        double? windDir = getVal(windDirCol);
        double? windGust = getVal(windGustCol);
        double? pressure = getVal(pressureCol);
        double? solarRadiation = getVal(radiationCol);

        // Fallback when headers were absent or unmapped
        if (tempAvgCol == null && cells.length >= 5) {
          tempAvg = _parseDouble(cells[0]);
          tempMax = cells.length > 1 ? _parseDouble(cells[1]) : null;
          tempMin = cells.length > 2 ? _parseDouble(cells[2]) : null;
          humidity = cells.length > 3 ? _parseDouble(cells[3]) : null;
          precip = cells.length > 4 ? _parseDouble(cells[4]) : null;
          windSpeed = cells.length > 5 ? _parseDouble(cells[5]) : null;
          windDir = cells.length > 6 ? _parseDouble(cells[6]) : null;
          windGust = cells.length > 7 ? _parseDouble(cells[7]) : null;

          if (cells.length > 8) {
            final val8 = _parseDouble(cells[8]);
            if (val8 != null) {
              if (val8 > 700) {
                // Clearly atmospheric pressure in hPa
                pressure = val8;
                if (cells.length > 9) {
                  solarRadiation = _parseDouble(cells[9]);
                }
              } else {
                solarRadiation = val8;
              }
            }
          }
        } else {
          // Extra guard: If a value parsed as radiation is in typical pressure range (> 700)
          // and pressure is unset, reassign it to pressure.
          if (solarRadiation != null &&
              solarRadiation > 700 &&
              pressure == null) {
            pressure = solarRadiation;
            solarRadiation = null;
          }
        }

        periods.add(
          XemaObservationPeriod(
            period: periodStr,
            tempAvg: tempAvg,
            tempMax: tempMax,
            tempMin: tempMin,
            humidity: humidity,
            precipitationMm: precip ?? 0.0,
            windSpeed: windSpeed,
            windDirection: windDir,
            windGust: windGust,
            solarRadiation: solarRadiation,
            pressure: pressure,
          ),
        );
      }
    }

    return periods;
  }

  static double? _parseDouble(String raw) {
    final cleaned = raw
        .replaceAll('°C', '')
        .replaceAll('°', '')
        .replaceAll('%', '')
        .replaceAll('mm', '')
        .replaceAll('km/h', '')
        .replaceAll('hPa', '')
        .replaceAll('MJ/m2', '')
        .replaceAll('MJ/m²', '')
        .replaceAll('W/m2', '')
        .replaceAll('W/m²', '')
        .replaceAll(',', '.')
        .trim();
    return double.tryParse(cleaned);
  }

  static List<double> _parseNumList(String rawJson) {
    try {
      final clean = rawJson.replaceAll("'", '"');
      final list = jsonDecode(clean) as List<dynamic>;
      return list.map((e) => (e as num?)?.toDouble() ?? 0.0).toList();
    } catch (_) {
      return [];
    }
  }
}
