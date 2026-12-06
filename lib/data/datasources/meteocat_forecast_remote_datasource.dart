import 'dart:convert';
import 'dart:isolate';

import 'package:dio/dio.dart';

import '../../domain/entities/forecast_entities.dart';

/// Remote data source responsible for fetching and parsing official Meteocat forecasts:
/// 1. General Catalonia forecast for today, tomorrow, and day + 2 (https://meteo.cat/prediccio/general)
/// 2. Detailed municipal forecast (24h hourly and 7-day outlook) for any municipality (https://meteo.cat/prediccio/municipal/{codi})
class MeteocatForecastRemoteDataSource {
  final Dio _dio;

  static const String generalForecastUrl =
      'https://meteo.cat/prediccio/general';
  static const String municipalBaseUrl =
      'https://meteo.cat/prediccio/municipal';

  // In-memory caches with TTL
  List<GeneralForecast>? _cachedGeneralForecast;
  DateTime? _generalForecastCacheTime;
  static const Duration _generalCacheTtl = Duration(minutes: 15);

  final Map<String, ({MunicipalForecast forecast, DateTime fetchedAt})>
  _municipalCache = {};
  static const Duration _municipalCacheTtl = Duration(minutes: 20);

  MeteocatForecastRemoteDataSource({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 10),
              headers: {
                'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
                'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
                'Accept-Language': 'ca,es,en;q=0.9',
              },
            ),
          );

  /// Fetches the general 3-day forecast and active SMP alerts for Catalonia.
  Future<List<GeneralForecast>> fetchGeneralForecast({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedGeneralForecast != null &&
        _generalForecastCacheTime != null &&
        DateTime.now().difference(_generalForecastCacheTime!) <
            _generalCacheTtl) {
      return _cachedGeneralForecast!;
    }

    try {
      final response = await _dio.get<String>(
        generalForecastUrl,
        options: Options(responseType: ResponseType.plain),
      );

      if (response.statusCode == 200 && response.data != null) {
        // HTML scraping runs many regex passes over a large page — parse on
        // a background isolate so the UI never stalls on arrival.
        final parsed = await Isolate.run(
          () => parseGeneralForecastFromHtml(response.data!),
        );
        if (parsed.isNotEmpty) {
          _cachedGeneralForecast = parsed;
          _generalForecastCacheTime = DateTime.now();
          return parsed;
        }
      }
    } catch (_) {
      if (_cachedGeneralForecast != null) {
        return _cachedGeneralForecast!;
      }
    }

    return _cachedGeneralForecast ?? [];
  }

  /// Parses the HTML of https://meteo.cat/prediccio/general.
  static List<GeneralForecast> parseGeneralForecastFromHtml(String html) {
    final results = <GeneralForecast>[];

    try {
      // 1. Extract 'prediccions: [...]'
      final posPrediccions = html.findJsArrayAfter('prediccions:');
      if (posPrediccions == null) return results;

      final prediccionsList = jsonDecode(posPrediccions) as List<dynamic>;

      // 2. Extract 'avisos: [...]'
      final rawAvisos = <SmpAlert>[];
      final posAvisos = html.findJsArrayAfter('avisos:');
      if (posAvisos != null) {
        try {
          final avisosJson = jsonDecode(posAvisos) as List<dynamic>;
          rawAvisos.addAll(_parseAvisosJson(avisosJson));
        } catch (_) {}
      }

      for (final rawDay in prediccionsList) {
        if (rawDay is! Map<String, dynamic>) continue;

        final rawDate = rawDay['dia']?.toString() ?? '';
        final parsedDate =
            DateTime.tryParse(rawDate.replaceAll('Z', '')) ?? DateTime.now();

        final generalMap = rawDay['general'] as Map<String, dynamic>? ?? {};
        final varsMap = generalMap['variables'] as Map<String, dynamic>? ?? {};
        final variables = GeneralForecastVariables.fromJson(varsMap);

        final matiMap = generalMap['mati'] as Map<String, dynamic>? ?? {};
        final morning = ForecastPeriodSymbols.fromJson(matiMap);

        final tardaMap = generalMap['tarda'] as Map<String, dynamic>? ?? {};
        final afternoon = ForecastPeriodSymbols.fromJson(tardaMap);

        // Comarcal predictions
        final comarcalMap = rawDay['comarcal'] as Map<String, dynamic>? ?? {};
        final morningComarcal = _parseComarcalList(comarcalMap['mati']);
        final afternoonComarcal = _parseComarcalList(comarcalMap['tarda']);

        // Match SMP alerts applicable to this day
        final dayAlerts = rawAvisos.where((a) {
          if (a.startDate == null) return true;
          return a.startDate!.day == parsedDate.day &&
              a.startDate!.month == parsedDate.month;
        }).toList();

        results.add(
          GeneralForecast(
            date: parsedDate,
            rawDateString: rawDate,
            variables: variables,
            morning: morning,
            afternoon: afternoon,
            morningComarcal: morningComarcal,
            afternoonComarcal: afternoonComarcal,
            alerts: dayAlerts.isNotEmpty ? dayAlerts : rawAvisos,
          ),
        );
      }
    } catch (_) {}

    return results;
  }

  static List<ComarcaForecast> _parseComarcalList(dynamic rawPeriod) {
    if (rawPeriod is! Map<String, dynamic>) return const [];
    final list = <ComarcaForecast>[];

    final celList = (rawPeriod['cel'] as List<dynamic>?) ?? [];
    final precList = (rawPeriod['precipitacio'] as List<dynamic>?) ?? [];
    final calList = (rawPeriod['calamarsa'] as List<dynamic>?) ?? [];

    final mapById = <int, Map<String, dynamic>>{};

    for (final item in celList) {
      if (item is Map<String, dynamic>) {
        final id = (item['idComarca'] as num?)?.toInt() ?? 0;
        mapById.putIfAbsent(id, () => {})['cel'] = item['simbol'];
      }
    }
    for (final item in precList) {
      if (item is Map<String, dynamic>) {
        final id = (item['idComarca'] as num?)?.toInt() ?? 0;
        final entry = mapById.putIfAbsent(id, () => {});
        entry['probabilitat'] = item['probabilitat'];
        entry['intensitat'] = item['intensitat'];
        entry['acumulacio'] = item['acumulacio'];
      }
    }
    for (final item in calList) {
      if (item is Map<String, dynamic>) {
        final id = (item['idComarca'] as num?)?.toInt() ?? 0;
        mapById.putIfAbsent(id, () => {})['calamarsa'] = item['nivell'];
      }
    }

    for (final entry in mapById.entries) {
      list.add(
        ComarcaForecast(
          comarcaId: entry.key,
          skySymbol: (entry.value['cel'] as num?)?.toInt(),
          precipProbability: (entry.value['probabilitat'] as num?)?.toInt(),
          precipIntensity: (entry.value['intensitat'] as num?)?.toInt(),
          precipAccumulation: (entry.value['acumulacio'] as num?)?.toInt(),
          hailLevel: (entry.value['calamarsa'] as num?)?.toInt(),
        ),
      );
    }

    return list;
  }

  static List<SmpAlert> _parseAvisosJson(List<dynamic> avisosTree) {
    final result = <SmpAlert>[];

    for (final group in avisosTree) {
      final list = group is List ? group : [group];
      for (final item in list) {
        final meteor = item['meteor'] is Map<String, dynamic>
            ? item['meteor'] as Map<String, dynamic>
            : null;
        final meteorName =
            meteor?['nom']?.toString() ??
            item['tipus']?.toString() ??
            'Avís Meteorològic';
        final statusMap = item['estat'] is Map<String, dynamic>
            ? item['estat'] as Map<String, dynamic>
            : null;
        final status =
            statusMap?['nom']?.toString() ??
            (item['estat'] is String ? item['estat'] as String : 'Obert');

        final innerAvisos = item['avisos'] as List<dynamic>? ?? [];
        for (final inner in innerAvisos) {
          if (inner is! Map<String, dynamic>) continue;
          final startIso = inner['dataInici']?.toString();
          final endIso = inner['dataFi']?.toString();
          final startDate = startIso != null
              ? DateTime.tryParse(startIso)
              : null;
          final endDate = endIso != null ? DateTime.tryParse(endIso) : null;

          final evolucions = inner['evolucions'] as List<dynamic>? ?? [];
          String? comment;
          double maxDanger = 1.0;
          final affectations = <SmpAlertPeriodAffectation>[];

          for (final evo in evolucions) {
            if (evo is! Map<String, dynamic>) continue;
            comment ??= evo['comentari']?.toString();
            final repDanger = (evo['representatiu'] as num?)?.toDouble() ?? 1.0;
            if (repDanger > maxDanger) maxDanger = repDanger;

            final periodes = evo['periodes'] as List<dynamic>? ?? [];
            for (final per in periodes) {
              if (per is! Map<String, dynamic>) continue;
              final afects = per['afectacions'] as List<dynamic>? ?? [];
              for (final af in afects) {
                if (af is Map<String, dynamic>) {
                  affectations.add(SmpAlertPeriodAffectation.fromJson(af));
                }
              }
            }
          }

          result.add(
            SmpAlert(
              meteorName: meteorName,
              status: status,
              comment: comment,
              maxDanger: maxDanger,
              startDate: startDate,
              endDate: endDate,
              affectations: affectations,
            ),
          );
        }
      }
    }

    return result;
  }

  /// Fetches the municipal forecast (24h hourly and 7-day outlook) for a given municipality code.
  Future<MunicipalForecast> fetchMunicipalForecast(
    String municipalityCode, {
    String? fallbackName,
    bool forceRefresh = false,
  }) async {
    final cleanCode = municipalityCode.trim();
    if (!forceRefresh && _municipalCache.containsKey(cleanCode)) {
      final cached = _municipalCache[cleanCode]!;
      if (DateTime.now().difference(cached.fetchedAt) < _municipalCacheTtl) {
        return cached.forecast;
      }
    }

    final url = '$municipalBaseUrl/$cleanCode';
    final response = await _dio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain),
    );

    if (response.statusCode != 200 || response.data == null) {
      throw Exception(
        'No s\'han pogut descarregar les dades de predicció del municipi $cleanCode.',
      );
    }

    // Municipal pages are large tabular HTML; regex parsing is heavy enough
    // to jank the radar map when a forecast opens, so it runs off the UI
    // isolate.
    final forecast = await Isolate.run(
      () => parseMunicipalForecastFromHtml(
        html: response.data!,
        municipalityCode: cleanCode,
        fallbackName: fallbackName,
      ),
    );

    _municipalCache[cleanCode] = (
      forecast: forecast,
      fetchedAt: DateTime.now(),
    );
    return forecast;
  }

  /// Parses the HTML of https://meteo.cat/prediccio/municipal/{codi}.
  static MunicipalForecast parseMunicipalForecastFromHtml({
    required String html,
    required String municipalityCode,
    String? fallbackName,
  }) {
    // 1. Extract municipality name
    String name = fallbackName ?? municipalityCode;
    final nameMatch = RegExp(
      r'<h1>Predicci&oacute; municipal</h1>\s*<h2>(.*?)</h2>',
      caseSensitive: false,
    ).firstMatch(html);
    if (nameMatch != null) {
      name = nameMatch.group(1)!.trim();
    } else {
      final titleMatch = RegExp(r'<title>(.*?) \| Meteocat</title>')
          .firstMatch(html);
      if (titleMatch != null) {
        name = titleMatch
            .group(1)!
            .replaceAll(RegExp(r'El temps a\s+', caseSensitive: false), '')
            .replaceAll(RegExp(r'\. Predicci.*', caseSensitive: false), '')
            .trim();
      }
    }

    // 2. Parse hourly forecast tables & tabs (Avui + Demà + Demà passat)
    final hourly = <MunicipalHourlyForecast>[];
    final tabDaily = <MunicipalDailyForecast>[];

    // Check for tab blocks: <div id="tabs-dia1" data-tab="Diumenge 8"> ...
    final tabRegex = RegExp(
      r'<div\s+id=[\x27\x22](tabs-dia\d+)[\x27\x22][^>]*data-tab=[\x27\x22]([^\x27\x22]+)[\x27\x22][^>]*>(.*?)(?=<div\s+id=[\x27\x22]tabs-dia|$)',
      dotAll: true,
    );
    final tabMatches = tabRegex.allMatches(html).toList();

    if (tabMatches.isNotEmpty) {
      for (var tIdx = 0; tIdx < tabMatches.length; tIdx++) {
        final tm = tabMatches[tIdx];
        final dataTab = tm.group(2) ?? '';
        final content = tm.group(3) ?? '';
        final isTomorrow = tIdx > 0;

        final timeMatch = RegExp(
          r'<time[^>]*datetime=[\x27\x22]([^\x27\x22]+)[\x27\x22][^>]*>([^<]+)</time>',
        ).firstMatch(content);
        final rawLabel = timeMatch?.group(2)?.trim() ?? dataTab.trim();
        final dayLabel = _formatDayLabel(rawLabel);

        final tableMatch = RegExp(
          r'<table[^>]*>(.*?)</table>',
          dotAll: true,
        ).firstMatch(content);
        if (tableMatch == null) continue;

        final tableHtml = tableMatch.group(1)!;
        final rows = RegExp(
          r'<tr[^>]*>(.*?)</tr>',
          dotAll: true,
        ).allMatches(tableHtml).map((m) => m.group(1)!).toList();

        if (rows.length >= 4) {
          final hours = RegExp(r'<th[^>]*>(.*?)</th>', dotAll: true)
              .allMatches(rows[0])
              .map(
                (m) => int.tryParse(m.group(1)!.replaceAll(RegExp(r'\D'), '')),
              )
              .whereType<int>()
              .toList();

          final skyIcons = <String?>[];
          final skyDescs = <String?>[];
          final skyCells = RegExp(
            r'<td[^>]*>(.*?)</td>',
            dotAll: true,
          ).allMatches(rows[1]).map((m) => m.group(1)!).toList();

          for (final cell in skyCells) {
            final srcMatch = RegExp(r'<img[^>]+src="([^"]+)"').firstMatch(cell);
            skyIcons.add(srcMatch?.group(1));

            final descMatch = RegExp(r'title="([^"]+)"|alt="([^"]+)"')
                .firstMatch(cell);
            final rawDesc = descMatch?.group(1) ?? descMatch?.group(2);
            skyDescs.add(rawDesc != null ? _decodeHtmlEntities(rawDesc) : null);
          }

          final temps = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true)
              .allMatches(rows[2])
              .map(
                (m) => double.tryParse(
                  m.group(1)!.replaceAll(RegExp(r'[^\d.-]'), ''),
                ),
              )
              .toList();

          final precips = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true)
              .allMatches(rows[3])
              .map(
                (m) => double.tryParse(
                  m.group(1)!.replaceAll(RegExp(r'[^\d.-]'), ''),
                ),
              )
              .toList();

          final windTds = rows.length >= 5
              ? RegExp(
                  r'<td[^>]*>(.*?)</td>',
                  dotAll: true,
                ).allMatches(rows[4]).map((m) => m.group(1)!).toList()
              : <String>[];

          for (var i = 0; i < hours.length; i++) {
            final h = hours[i];
            final sky = i < skyIcons.length ? skyIcons[i] : null;
            final desc = i < skyDescs.length ? skyDescs[i] : null;
            final temp = i < temps.length ? temps[i] : null;
            final precip = i < precips.length ? precips[i] : null;

            double? windSpd;
            int? windDeg;
            if (i < windTds.length) {
              final wtd = windTds[i];
              final degMatch = RegExp(r'rotate\((\d+)deg\)').firstMatch(wtd);
              if (degMatch != null) {
                windDeg = int.tryParse(degMatch.group(1)!);
              }
              final clean = wtd.replaceAll(RegExp(r'<[^>]+>'), '').trim();
              final spdMatch = RegExp(r'(\d+)').firstMatch(clean);
              if (spdMatch != null) {
                windSpd = double.tryParse(spdMatch.group(1)!);
              }
            }

            hourly.add(
              MunicipalHourlyForecast(
                hour: h,
                temperature: temp,
                precipitationMm: precip,
                skyIconUrl: sky,
                skyCondition: desc,
                windSpeedKmH: windSpd,
                windDirectionDegrees: windDeg,
                isTomorrow: isTomorrow,
              ),
            );
          }

          // Build daily item from this tab
          final validTemps = temps.whereType<double>().toList();
          final minT = validTemps.isNotEmpty
              ? validTemps.reduce((a, b) => a < b ? a : b).round()
              : 10;
          final maxT = validTemps.isNotEmpty
              ? validTemps.reduce((a, b) => a > b ? a : b).round()
              : 20;

          // Representative midday icon (14h, 12h, or middle)
          int midIdx = 0;
          if (hours.contains(14)) {
            midIdx = hours.indexOf(14);
          } else if (hours.contains(12)) {
            midIdx = hours.indexOf(12);
          } else if (skyIcons.isNotEmpty) {
            midIdx = skyIcons.length ~/ 2;
          }
          final repIcon = midIdx < skyIcons.length
              ? skyIcons[midIdx]
              : (skyIcons.isNotEmpty ? skyIcons.first : null);

          final hasRain = precips.whereType<double>().any((p) => p > 0);
          final precipProb = hasRain ? 50 : 0;

          tabDaily.add(
            MunicipalDailyForecast(
              dayLabel: dayLabel,
              maxTemp: maxT,
              minTemp: minT,
              precipProbability: precipProb,
              skyIconUrl: repIcon,
            ),
          );
        }
      }
    } else {
      // Fallback: parse tables from properesHores section if tabs not structured with tabs-dia
      final properesHoresPos = html.indexOf(
        'Meteocat.properesHoresMunicipal.init()',
      );
      if (properesHoresPos != -1) {
        final sectionStart = html.indexOf('Properes hores');
        final searchFrom =
            (sectionStart != -1 && sectionStart < properesHoresPos)
            ? sectionStart
            : 0;
        final sectionHtml = html.substring(searchFrom, properesHoresPos);

        final tableMatches = RegExp(
          r'<table[^>]*>(.*?)</table>',
          dotAll: true,
        ).allMatches(sectionHtml).toList();

        for (var tIdx = 0; tIdx < tableMatches.length; tIdx++) {
          final tableHtml = tableMatches[tIdx].group(1)!;
          final isTomorrow = tIdx > 0;
          final rows = RegExp(
            r'<tr[^>]*>(.*?)</tr>',
            dotAll: true,
          ).allMatches(tableHtml).map((m) => m.group(1)!).toList();

          if (rows.length >= 5) {
            final hours = RegExp(r'<th[^>]*>(.*?)</th>', dotAll: true)
                .allMatches(rows[0])
                .map(
                  (m) =>
                      int.tryParse(m.group(1)!.replaceAll(RegExp(r'\D'), '')),
                )
                .whereType<int>()
                .toList();

            final skyIcons = <String?>[];
            final skyDescs = <String?>[];
            final skyCells = RegExp(
              r'<td[^>]*>(.*?)</td>',
              dotAll: true,
            ).allMatches(rows[1]).map((m) => m.group(1)!).toList();

            for (final cell in skyCells) {
              final srcMatch = RegExp(r'<img[^>]+src="([^"]+)"')
                  .firstMatch(cell);
              skyIcons.add(srcMatch?.group(1));

              final descMatch = RegExp(r'title="([^"]+)"|alt="([^"]+)"')
                  .firstMatch(cell);
              final rawDesc = descMatch?.group(1) ?? descMatch?.group(2);
              skyDescs.add(
                rawDesc != null ? _decodeHtmlEntities(rawDesc) : null,
              );
            }

            final temps = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true)
                .allMatches(rows[2])
                .map(
                  (m) => double.tryParse(
                    m.group(1)!.replaceAll(RegExp(r'[^\d.-]'), ''),
                  ),
                )
                .toList();

            final precips = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true)
                .allMatches(rows[3])
                .map(
                  (m) => double.tryParse(
                    m.group(1)!.replaceAll(RegExp(r'[^\d.-]'), ''),
                  ),
                )
                .toList();

            final windTds = RegExp(
              r'<td[^>]*>(.*?)</td>',
              dotAll: true,
            ).allMatches(rows[4]).map((m) => m.group(1)!).toList();

            for (var i = 0; i < hours.length; i++) {
              final h = hours[i];
              final sky = i < skyIcons.length ? skyIcons[i] : null;
              final desc = i < skyDescs.length ? skyDescs[i] : null;
              final temp = i < temps.length ? temps[i] : null;
              final precip = i < precips.length ? precips[i] : null;

              double? windSpd;
              int? windDeg;
              if (i < windTds.length) {
                final wtd = windTds[i];
                final degMatch = RegExp(r'rotate\((\d+)deg\)').firstMatch(wtd);
                if (degMatch != null) {
                  windDeg = int.tryParse(degMatch.group(1)!);
                }
                final clean = wtd.replaceAll(RegExp(r'<[^>]+>'), '').trim();
                final spdMatch = RegExp(r'(\d+)').firstMatch(clean);
                if (spdMatch != null) {
                  windSpd = double.tryParse(spdMatch.group(1)!);
                }
              }

              hourly.add(
                MunicipalHourlyForecast(
                  hour: h,
                  temperature: temp,
                  precipitationMm: precip,
                  skyIconUrl: sky,
                  skyCondition: desc,
                  windSpeedKmH: windSpd,
                  windDirectionDegrees: windDeg,
                  isTomorrow: isTomorrow,
                ),
              );
            }
          }
        }
      }
    }

    // 3. Parse medium-term 6-7 day forecast outlook from renderitzarGrafica
    final daily = <MunicipalDailyForecast>[...tabDaily];

    // Find the first Javascript object passed to renderitzarGrafica:
    // Meteocat.graficaMunicipal.renderitzarGrafica('grafica-municipal', { ... }, { ... });
    String? rawG;
    final renderPos = html.indexOf(
      'Meteocat.graficaMunicipal.renderitzarGrafica(',
    );
    if (renderPos != -1) {
      final after = html.substring(renderPos);
      final objStart = after.indexOf('{');
      if (objStart != -1) {
        var depth = 0;
        for (var i = objStart; i < after.length; i++) {
          if (after[i] == '{') {
            depth++;
          } else if (after[i] == '}') {
            depth--;
            if (depth == 0) {
              rawG = after.substring(objStart, i + 1);
              break;
            }
          }
        }
      }
    } else {
      final fallbackMatch = RegExp(
        r'renderitzarGrafica\(\s*[\x27\x22][^\x27\x22]+[\x27\x22]\s*,\s*(\{.*?\})\s*,\s*\{',
        dotAll: true,
      ).firstMatch(html);
      rawG = fallbackMatch?.group(1);
    }

    if (rawG != null) {
      final diesMatch = RegExp(r'[\x27\x22]dies[\x27\x22]\s*:\s*\[(.*?)\]')
          .firstMatch(rawG);
      final tmaxMatch = RegExp(r'[\x27\x22]tmax[\x27\x22]\s*:\s*\[(.*?)\]')
          .firstMatch(rawG);
      final tminMatch = RegExp(r'[\x27\x22]tmin[\x27\x22]\s*:\s*\[(.*?)\]')
          .firstMatch(rawG);
      final pprecMatch = RegExp(r'[\x27\x22]pprec[\x27\x22]\s*:\s*\[(.*?)\]')
          .firstMatch(rawG);

      final dies = diesMatch != null
          ? RegExp(r'[\x27\x22]([^\x27\x22]+)[\x27\x22]')
                .allMatches(diesMatch.group(1)!)
                .map((m) => m.group(1)!)
                .toList()
          : <String>[];

      final tmax = tmaxMatch != null
          ? tmaxMatch
                .group(1)!
                .split(',')
                .map((s) => int.tryParse(s.trim()) ?? 0)
                .toList()
          : <int>[];

      final tmin = tminMatch != null
          ? tminMatch
                .group(1)!
                .split(',')
                .map((s) => int.tryParse(s.trim()) ?? 0)
                .toList()
          : <int>[];

      final pprec = pprecMatch != null
          ? pprecMatch
                .group(1)!
                .split(',')
                .map((s) => int.tryParse(s.trim()) ?? 0)
                .toList()
          : <int>[];

      final estatcelArray = rawG.findJsArrayAfter('estatcel');
      final icons = estatcelArray != null
          ? RegExp(r'url\(([^\)]+)\)')
                .allMatches(estatcelArray)
                .map((m) => m.group(1)!)
                .toList()
          : (RegExp(r'url\(([^\)]+)\)')
                .allMatches(rawG)
                .map((m) => m.group(1)!)
                .toList());

      // If we got days from tabs, merge chart days without duplicating days already present
      final existingDayNums = <int>{};
      for (final d in tabDaily) {
        final numMatch = RegExp(r'\d+').firstMatch(d.dayLabel);
        if (numMatch != null) {
          final n = int.tryParse(numMatch.group(0)!);
          if (n != null) existingDayNums.add(n);
        }
      }

      for (var i = 0; i < dies.length; i++) {
        final dayStr = dies[i];
        final numMatch = RegExp(r'\d+').firstMatch(dayStr);
        final dayNum = numMatch != null
            ? int.tryParse(numMatch.group(0)!)
            : null;

        if (dayNum != null && existingDayNums.contains(dayNum)) {
          // Already have more detailed hourly data for this day from tabs
          continue;
        }

        daily.add(
          MunicipalDailyForecast(
            dayLabel: dayStr,
            maxTemp: i < tmax.length ? tmax[i] : 20,
            minTemp: i < tmin.length ? tmin[i] : 10,
            precipProbability: i < pprec.length ? pprec[i] : 0,
            skyIconUrl: i < icons.length ? icons[i] : null,
          ),
        );
      }
    }

    // Cap daily outlook to strictly 7 days (today + next 6 days) to match the Apple 7-day forecast
    final effectiveDaily = daily.length > 7 ? daily.sublist(0, 7) : daily;

    return MunicipalForecast(
      municipalityCode: municipalityCode,
      municipalityName: name,
      hourly: hourly,
      daily: effectiveDaily,
    );
  }
}

extension _JsStringFinder on String {
  /// Finds the substring representing a balanced JavaScript array `[...]` following [marker].
  String? findJsArrayAfter(String marker) {
    final pos = indexOf(marker);
    if (pos == -1) return null;

    final arrayStart = indexOf('[', pos + marker.length);
    if (arrayStart == -1) return null;

    var depth = 0;
    for (var i = arrayStart; i < length; i++) {
      final c = this[i];
      if (c == '[') {
        depth++;
      } else if (c == ']') {
        depth--;
        if (depth == 0) {
          return substring(arrayStart, i + 1);
        }
      }
    }
    return null;
  }
}

String _decodeHtmlEntities(String text) {
  return text
      .replaceAll('&uacute;', 'ú')
      .replaceAll('&oacute;', 'ó')
      .replaceAll('&ograve;', 'ò')
      .replaceAll('&eacute;', 'é')
      .replaceAll('&egrave;', 'è')
      .replaceAll('&agrave;', 'à')
      .replaceAll('&aacute;', 'á')
      .replaceAll('&iacute;', 'í')
      .replaceAll('&iuml;', 'ï')
      .replaceAll('&uuml;', 'ü')
      .replaceAll('&ccedil;', 'ç')
      .replaceAll('&middot;', '·')
      .replaceAll('&deg;', '°')
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&');
}

String _formatDayLabel(String raw) {
  final clean = raw.trim();
  final m = RegExp(
    r'^(dilluns|dimarts|dimecres|dijous|divendres|dissabte|diumenge)\s*(\d+)',
    caseSensitive: false,
  ).firstMatch(clean);
  if (m != null) {
    final name = m.group(1)!.toLowerCase();
    final num = m.group(2)!;
    const prefixMap = {
      'dilluns': 'DL.',
      'dimarts': 'DT.',
      'dimecres': 'DC.',
      'dijous': 'DJ.',
      'divendres': 'DV.',
      'dissabte': 'DS.',
      'diumenge': 'DG.',
    };
    final prefix = prefixMap[name] ?? name.toUpperCase();
    return '$prefix $num';
  }
  return clean;
}
