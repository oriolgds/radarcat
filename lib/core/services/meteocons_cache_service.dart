import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/weather_symbol_helper.dart';

typedef MeteoconsBytesFetcher = Future<Uint8List?> Function(String url);

/// Downloads, memory-caches, and disk-caches animated Meteocons v3.0 Lottie JSON files.
class MeteoconsCacheService {
  MeteoconsCacheService._();

  static final MeteoconsCacheService instance = MeteoconsCacheService._();

  final Map<String, Uint8List> _memoryCache = {};
  final Map<String, Future<Uint8List?>> _inFlight = {};
  Directory? _cacheDir;
  bool _cacheDirAttempted = false;

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
      responseType: ResponseType.bytes,
    ),
  );

  @visibleForTesting
  MeteoconsBytesFetcher? testFetcher;

  /// Returns cached bytes immediately from memory if already loaded.
  Uint8List? getCachedSync(String slug) => _memoryCache[slug];

  /// Loads a Meteocons Lottie JSON from memory, disk cache, or CDN, deduplicating concurrent requests.
  Future<Uint8List?> loadLottie(String slug) {
    final existing = _memoryCache[slug];
    if (existing != null) return Future.value(existing);

    return _inFlight.putIfAbsent(slug, () async {
      try {
        final fromDisk = await _readFromDisk(slug);
        if (fromDisk != null) {
          _memoryCache[slug] = fromDisk;
          return fromDisk;
        }

        final url = '${WeatherSymbolHelper.meteoconsBaseUrl}/$slug.json';
        final bytes = await _fetchBytes(url);
        if (_isValidLottieJson(bytes)) {
          _memoryCache[slug] = bytes!;
          await _writeToDisk(slug, bytes);
          return bytes;
        }
        return null;
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(slug);
      }
    });
  }

  /// Preloads a batch of slugs (e.g. visible forecast icons) concurrently.
  Future<void> preloadSlugs(Iterable<String> slugs) async {
    final unique = slugs.toSet();
    await Future.wait(unique.map(loadLottie));
  }

  Future<Uint8List?> _fetchBytes(String url) async {
    if (testFetcher != null) {
      return testFetcher!(url);
    }
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    try {
      final response = await _dio.get<List<int>>(url);
      final data = response.data;
      if (response.statusCode == 200 && data != null && data.isNotEmpty) {
        return Uint8List.fromList(data);
      }
    } catch (_) {
      // Fall back gracefully to vector CustomPainter when offline or blocked.
    }
    return null;
  }

  bool _isValidLottieJson(Uint8List? bytes) {
    if (bytes == null || bytes.length < 2) return false;
    // Trim leading ASCII whitespace and verify JSON object start '{'.
    for (var i = 0; i < bytes.length && i < 16; i++) {
      final b = bytes[i];
      if (b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D) continue;
      return b == 0x7B;
    }
    return false;
  }

  Future<Directory?> _getCacheDir() async {
    if (_cacheDir != null) return _cacheDir;
    if (_cacheDirAttempted) return null;
    _cacheDirAttempted = true;
    try {
      final tempDir = await getTemporaryDirectory();
      final dir = Directory(
        p.join(tempDir.path, 'meteocons_3_0_0_next_10_fill'),
      );
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _readFromDisk(String slug) async {
    try {
      final dir = await _getCacheDir();
      if (dir == null) return null;
      final file = File(p.join(dir.path, '$slug.json'));
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (_isValidLottieJson(bytes)) return bytes;
      }
    } catch (_) {
      // Ignore disk errors in sandboxed/test environments.
    }
    return null;
  }

  Future<void> _writeToDisk(String slug, Uint8List bytes) async {
    try {
      final dir = await _getCacheDir();
      if (dir == null) return;
      final file = File(p.join(dir.path, '$slug.json'));
      await file.writeAsBytes(bytes, flush: false);
    } catch (_) {
      // Ignore disk errors in sandboxed/test environments.
    }
  }

  @visibleForTesting
  void seedMemoryCache(String slug, Uint8List bytes) {
    _memoryCache[slug] = bytes;
  }

  @visibleForTesting
  void clearCacheForTest() {
    _memoryCache.clear();
    _inFlight.clear();
    testFetcher = null;
  }
}
