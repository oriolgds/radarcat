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

  /// Byte budget for the memory cache (plan §4.2). A pure entry-count cap
  /// let 2000 satellite WMS tiles (~10-40 KB each) pin 40-80 MB of live
  /// heap; the LRU now evicts by actual memory footprint.
  static const int _maxMemoryBytes = 48 * 1024 * 1024;
  int _memoryBytes = 0;

  final LinkedHashMap<String, Uint8List> _memoryCache;
  final Map<String, Future<Uint8List?>> _inFlightRequests = {};
  Directory? _cacheDir;
  Completer<Directory>? _initCompleter;

  TileCacheManager._internal()
    : _maxMemoryEntries = 2000,
      _memoryCache = LinkedHashMap<String, Uint8List>(),
      _dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
          responseType: ResponseType.bytes,
          validateStatus: (status) => status != null && status < 400,
          headers: const {
            'Accept': 'image/png,image/*;q=0.8',
            'Connection': 'keep-alive',
          },
        ),
      ) {
    _getCacheDirectory().ignore();
  }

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

    // Deduplicate in-flight network requests for the exact same tile
    if (_inFlightRequests.containsKey(key)) {
      return _inFlightRequests[key];
    }

    final downloadFuture = _downloadAndCache(
      url,
      key,
      headers: headers,
      sourceKey: sourceKey,
    );
    _inFlightRequests[key] = downloadFuture;

    try {
      return await downloadFuture;
    } finally {
      _inFlightRequests.remove(key);
    }
  }

  Future<Uint8List?> _downloadAndCache(
    String url,
    String key, {
    Map<String, String>? headers,
    String sourceKey = 'general',
  }) async {
    try {
      final response = await _dio.get<List<int>>(
        url,
        options: Options(headers: headers, responseType: ResponseType.bytes),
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
    // Re-inserting an existing key (LRU refresh) must not double-count it.
    final existing = _memoryCache.remove(key);
    if (existing != null) _memoryBytes -= existing.length;

    _memoryCache[key] = bytes;
    _memoryBytes += bytes.length;

    // Evict oldest-first until both the entry cap and the byte budget hold.
    while (_memoryCache.isNotEmpty &&
        (_memoryCache.length > _maxMemoryEntries ||
            _memoryBytes > _maxMemoryBytes)) {
      final oldestKey = _memoryCache.keys.first;
      final evicted = _memoryCache.remove(oldestKey);
      if (evicted != null) _memoryBytes -= evicted.length;
    }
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

  /// Checks whether a tile is already available in memory or disk cache.
  bool isTileCached(String url, {String sourceKey = 'general'}) {
    if (url.isEmpty) return false;
    final key = _generateKey(url, sourceKey);
    if (_memoryCache.containsKey(key)) return true;
    if (_cacheDir != null) {
      final file = File('${_cacheDir!.path}/$sourceKey/$key.png');
      return file.existsSync();
    }
    return false;
  }

  /// Pre-warms/pre-fetches a single tile into disk and memory cache.
  Future<void> prefetchTile(
    String url, {
    Map<String, String>? headers,
    String sourceKey = 'general',
  }) async {
    await getTileBytes(url, headers: headers, sourceKey: sourceKey);
  }

  /// Concurrently pre-warms a list of tile URLs using a worker pool,
  /// with cancellation token check to stop workers if cancelled.
  Future<void> prefetchTilesConcurrently(
    List<String> urls, {
    int concurrency = 12,
    Map<String, String>? headers,
    String sourceKey = 'general',
    bool Function()? isCancelled,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (urls.isEmpty) return;
    final total = urls.length;
    var completed = 0;
    var nextIndex = 0;

    Future<void> worker() async {
      while (true) {
        if (isCancelled?.call() == true) return;
        if (nextIndex >= total) return;
        final current = nextIndex++;
        final url = urls[current];
        try {
          await prefetchTile(url, headers: headers, sourceKey: sourceKey);
        } catch (_) {}
        if (isCancelled?.call() == true) return;
        completed++;
        onProgress?.call(completed, total);
      }
    }

    final workerCount = concurrency.clamp(1, urls.length);
    await Future.wait(List.generate(workerCount, (_) => worker()));
  }

  /// Automatically prunes old tiles from disk based on age (default 3 days)
  /// and total directory size quota (default 250 MB).
  Future<void> pruneOldCache({
    Duration maxAge = const Duration(days: 3),
    int maxSizeBytes = 250 * 1024 * 1024,
  }) async {
    try {
      final cacheDir = await _getCacheDirectory();
      if (!await cacheDir.exists()) return;

      final now = DateTime.now();
      final allFiles = <File>[];
      int totalSize = 0;

      await for (final entity in cacheDir.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          try {
            final stat = await entity.stat();
            final age = now.difference(stat.modified);
            if (age > maxAge) {
              await entity.delete();
            } else {
              allFiles.add(entity);
              totalSize += stat.size;
            }
          } catch (_) {}
        }
      }

      // If total size exceeds maxSizeBytes, delete oldest files first
      if (totalSize > maxSizeBytes && allFiles.isNotEmpty) {
        final fileStats = <({File file, DateTime modified, int size})>[];
        for (final file in allFiles) {
          try {
            final s = await file.stat();
            fileStats.add((file: file, modified: s.modified, size: s.size));
          } catch (_) {}
        }

        fileStats.sort((a, b) => a.modified.compareTo(b.modified));

        for (final item in fileStats) {
          if (totalSize <= maxSizeBytes) break;
          try {
            await item.file.delete();
            totalSize -= item.size;
          } catch (_) {}
        }
      }
    } catch (_) {}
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
