import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

/// Manages high-performance memory and disk caching for map tiles (both basemap and radar).
class TileCacheManager {
  static final TileCacheManager instance = TileCacheManager._internal();

  final Dio _dio;
  final int _maxMemoryEntries;
  final LinkedHashMap<String, Uint8List> _memoryCache;
  Directory? _cacheDir;
  Completer<Directory>? _initCompleter;

  TileCacheManager._internal()
      : _maxMemoryEntries = 600,
        _memoryCache = LinkedHashMap<String, Uint8List>(),
        _dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 6),
            responseType: ResponseType.bytes,
            validateStatus: (status) => status != null && status < 400,
          ),
        );

  Future<Directory> _getCacheDirectory() async {
    if (_cacheDir != null) return _cacheDir!;
    if (_initCompleter != null) return _initCompleter!.future;

    final completer = Completer<Directory>();
    _initCompleter = completer;
    try {
      final base = await getApplicationCacheDirectory();
      final dir = Directory('${base.path}/radarcat_tiles');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
      completer.complete(dir);
    } catch (_) {
      final fallback = Directory.systemTemp;
      _cacheDir = fallback;
      completer.complete(fallback);
    }
    return _cacheDir!;
  }

  String _generateKey(String url, String sourceKey) {
    final hash = md5.convert(utf8.encode(url)).toString();
    return '${sourceKey}_$hash';
  }

  /// Gets cached tile bytes from memory, disk, or downloads over network.
  Future<Uint8List?> getTileBytes(
    String url, {
    Map<String, String>? headers,
    String sourceKey = 'general',
  }) async {
    if (url.isEmpty) return null;

    final key = _generateKey(url, sourceKey);

    // 1. Check in-memory LRU cache
    final memBytes = _memoryCache.remove(key);
    if (memBytes != null) {
      _memoryCache[key] = memBytes;
      return memBytes;
    }

    // 2. Check disk cache
    try {
      final cacheDir = await _getCacheDirectory();
      final sourceDir = Directory('${cacheDir.path}/$sourceKey');
      final file = File('${sourceDir.path}/$key.png');

      if (await file.exists()) {
        final diskBytes = await file.readAsBytes();
        if (diskBytes.isNotEmpty) {
          _putInMemory(key, diskBytes);
          return diskBytes;
        }
      }
    } catch (_) {
      // Fallback to network download if disk read fails
    }

    // 3. Download from network
    try {
      final response = await _dio.get<List<int>>(
        url,
        options: Options(
          headers: headers,
          responseType: ResponseType.bytes,
        ),
      );

      if (response.statusCode == 200 &&
          response.data != null &&
          response.data!.isNotEmpty) {
        final bytes = Uint8List.fromList(response.data!);
        _putInMemory(key, bytes);

        // Save to disk asynchronously in background
        _saveToDiskAsync(sourceKey, key, bytes);

        return bytes;
      }
    } catch (_) {
      // Return null on download error (404, timeout, offline)
    }

    return null;
  }

  void _putInMemory(String key, Uint8List bytes) {
    if (_memoryCache.length >= _maxMemoryEntries) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
    _memoryCache[key] = bytes;
  }

  void _saveToDiskAsync(String sourceKey, String key, Uint8List bytes) async {
    try {
      final cacheDir = await _getCacheDirectory();
      final sourceDir = Directory('${cacheDir.path}/$sourceKey');
      if (!await sourceDir.exists()) {
        await sourceDir.create(recursive: true);
      }
      final file = File('${sourceDir.path}/$key.png');
      await file.writeAsBytes(bytes, flush: false);
    } catch (_) {
      // Non-fatal disk write error
    }
  }

  /// Pre-warms/pre-fetches a tile into disk and memory cache.
  Future<void> prefetchTile(
    String url, {
    Map<String, String>? headers,
    String sourceKey = 'general',
  }) async {
    await getTileBytes(url, headers: headers, sourceKey: sourceKey);
  }

  /// Clears the memory cache.
  void clearMemoryCache() {
    _memoryCache.clear();
  }

  /// Clears all cached tiles from disk.
  Future<void> clearDiskCache() async {
    try {
      final cacheDir = await _getCacheDirectory();
      if (await cacheDir.exists()) {
        await cacheDir.delete(recursive: true);
        await cacheDir.create(recursive: true);
      }
    } catch (_) {}
  }
}
