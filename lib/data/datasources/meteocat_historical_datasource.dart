import 'package:dio/dio.dart';
import '../../domain/entities/forecast_entities.dart';

/// Data source that queries the official open data portal of Generalitat de Catalunya
/// and Servei Meteorològic de Catalunya (Meteocat) to obtain multi-temporal historical
/// series for any XEMA weather station.
///
/// Dataset: "Dades meteorològiques diàries de la XEMA" (ID: 7bvh-jvq2)
class MeteocatHistoricalDataSource {
  final Dio _dio;

  static const String socrataEndpoint =
      'https://analisi.transparenciacatalunya.cat/resource/7bvh-jvq2.json';

  // In-memory cache by '$stationCode-${range.name}'
  final Map<String, ({List<HistoricalStationDay> data, DateTime fetchedAt})>
      _cache = {};
  static const Duration _cacheTtl = Duration(hours: 1);

  MeteocatHistoricalDataSource({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 12),
                headers: {
                  'Accept': 'application/json',
                  'User-Agent': 'RadarCAT-Flutter/1.0',
                },
              ),
            );

  /// Fetches historical daily meteorological metrics for [stationCode] over [range].
  Future<List<HistoricalStationDay>> fetchHistoricalDailyData(
    String stationCode,
    StationTimeRange range, {
    bool forceRefresh = false,
  }) async {
    final cacheKey = '$stationCode-${range.name}';
    if (!forceRefresh && _cache.containsKey(cacheKey)) {
      final cached = _cache[cacheKey]!;
      if (DateTime.now().difference(cached.fetchedAt) < _cacheTtl) {
        return cached.data;
      }
    }

    // Calculate start date based on range days
    final startDate = DateTime.now().subtract(Duration(days: range.days));
    final startDateIso =
        '${startDate.year.toString().padLeft(4, '0')}-'
        '${startDate.month.toString().padLeft(2, '0')}-'
        '${startDate.day.toString().padLeft(2, '0')}T00:00:00.000';

    // Limit calculation (each day has up to 4 variables: 1000, 1001, 1002, 1300)
    final limit = (range.days + 5) * 4;

    try {
      final response = await _dio.get<List<dynamic>>(
        socrataEndpoint,
        queryParameters: {
          r'$select': 'data_lectura,codi_variable,valor',
          r'$where':
              "codi_estacio='$stationCode' AND data_lectura >= '$startDateIso' AND codi_variable in ('1000','1001','1002','1300')",
          r'$order': 'data_lectura ASC',
          r'$limit': limit > 50000 ? 50000 : limit,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final days = parseHistoricalRows(response.data!);
        _cache[cacheKey] = (data: days, fetchedAt: DateTime.now());
        return days;
      }
    } catch (_) {
      if (_cache.containsKey(cacheKey)) {
        return _cache[cacheKey]!.data;
      }
    }

    return _cache[cacheKey]?.data ?? [];
  }

  /// Groups Socrata rows by date into structured [HistoricalStationDay] records.
  static List<HistoricalStationDay> parseHistoricalRows(List<dynamic> rows) {
    // Map date string -> { '1000': val, '1001': val, '1002': val, '1300': val }
    final dateMap = <String, Map<String, double>>{};

    for (final raw in rows) {
      if (raw is! Map<String, dynamic>) continue;
      final dateStr = raw['data_lectura']?.toString();
      final varCode = raw['codi_variable']?.toString();
      final valStr = raw['valor']?.toString();

      if (dateStr == null || varCode == null || valStr == null) continue;
      final val = double.tryParse(valStr);
      if (val == null) continue;

      final key = dateStr.substring(0, 10); // YYYY-MM-DD
      dateMap.putIfAbsent(key, () => {})[varCode] = val;
    }

    final sortedKeys = dateMap.keys.toList()..sort();
    final results = <HistoricalStationDay>[];

    for (final k in sortedKeys) {
      final vars = dateMap[k]!;
      final parsedDate = DateTime.tryParse('$k 00:00:00') ?? DateTime.now();

      results.add(
        HistoricalStationDay(
          date: parsedDate,
          meanTemp: vars['1000'],
          maxTemp: vars['1001'],
          minTemp: vars['1002'],
          totalPrecipitationMm: vars['1300'] ?? 0.0,
        ),
      );
    }

    return results;
  }
}
