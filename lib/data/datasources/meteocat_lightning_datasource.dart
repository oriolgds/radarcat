import 'dart:convert';
import 'package:dio/dio.dart';
import '../../domain/entities/xdde_lightning.dart';

/// Remote data source responsible for fetching real-time lightning strikes from Meteocat XDDE.
class MeteocatLightningRemoteDataSource {
  final Dio _dio;
  static const String llampsUrl = 'https://www.meteo.cat/observacions/llamps';

  List<XddeLightningStrike>? _cachedStrikes;
  DateTime? _cacheTime;
  static const Duration _cacheTtl = Duration(minutes: 2);

  MeteocatLightningRemoteDataSource({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
                headers: {
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
                  'Accept':
                      'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
                  'Accept-Language': 'ca,es,en;q=0.9',
                },
              ),
            );

  /// Parses XDDE lightning strikes from Meteocat HTML page.
  static List<XddeLightningStrike> parseStrikesFromHtml(String html) {
    if (html.isEmpty) return [];

    // Extract llamps JSON payload from embedded script
    // Matches single-quoted ' [...] ', double-quoted " [...] ", or raw array [...]
    final match = RegExp(
      r'''llamps\s*:\s*(?:'(\[[\s\S]*?\])'|"(\[[\s\S]*?\])"|(\[[\s\S]*?\]))(?=[\s,;\n\}])''',
      dotAll: true,
    ).firstMatch(html);

    if (match == null) return [];

    var jsonStr = match.group(1) ?? match.group(2) ?? match.group(3);
    if (jsonStr == null || jsonStr.trim().isEmpty) return [];

    // If extracted from a JS string literal, unescape quotes and backslashes
    if (match.group(1) != null || match.group(2) != null) {
      jsonStr = jsonStr
          .replaceAll(r'\"', '"')
          .replaceAll(r"\'", "'")
          .replaceAll(r'\\', r'\');
    }

    try {
      final decoded = json.decode(jsonStr) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((m) => XddeLightningStrike.fromJson(m))
          .toList(growable: false);
    } catch (_) {
      return [];
    }
  }

  /// Fetches real-time lightning strike observations.
  Future<List<XddeLightningStrike>> fetchRealtimeStrikes({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedStrikes != null &&
        _cacheTime != null &&
        DateTime.now().difference(_cacheTime!) < _cacheTtl) {
      return _cachedStrikes!;
    }

    try {
      final response = await _dio.get<String>(llampsUrl);
      final html = response.data;
      if (html == null || html.isEmpty) return _cachedStrikes ?? [];

      final strikes = parseStrikesFromHtml(html);
      _cachedStrikes = strikes;
      _cacheTime = DateTime.now();
      return strikes;
    } catch (_) {
      return _cachedStrikes ?? [];
    }
  }
}
