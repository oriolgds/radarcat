import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';

import 'cache/tile_cache_manager.dart';
import 'meteocat_tile_provider.dart' show kTransparentTileBytes;

/// Custom [TileProvider] that caches downloaded tiles in memory and on disk.
class CachedTileProvider extends TileProvider {
  final String sourceKey;

  CachedTileProvider({Map<String, String>? headers, this.sourceKey = 'general'})
    : super(headers: headers != null ? Map<String, String>.from(headers) : {});

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    return CachedTileImageProvider(
      url: url,
      headers: headers,
      sourceKey: sourceKey,
    );
  }

  /// Formats the tile URL for WMS layers or standard XYZ slippy maps, replacing {s}, {z}, {x}, {y}, and {r}.
  @override
  String getTileUrl(TileCoordinates coordinates, TileLayer options) {
    final wms = options.wmsOptions;
    if (wms != null) {
      return wms.getUrl(
        coordinates,
        options.tileDimension,
        options.resolvedRetinaMode == RetinaMode.server,
      );
    }

    var url = options.urlTemplate ?? '';
    if (options.subdomains.isNotEmpty) {
      final index =
          (coordinates.x + coordinates.y).abs() % options.subdomains.length;
      url = url.replaceAll('{s}', options.subdomains[index]);
    }
    final isRetina = options.resolvedRetinaMode == RetinaMode.server;
    url = url.replaceAll('{r}', isRetina ? '@2x' : '');
    return url
        .replaceAll('{z}', coordinates.z.toString())
        .replaceAll('{x}', coordinates.x.toString())
        .replaceAll('{y}', coordinates.y.toString());
  }
}

/// [ImageProvider] that loads tile images from [TileCacheManager].
class CachedTileImageProvider extends ImageProvider<CachedTileImageProvider> {
  final String url;
  final Map<String, String> headers;
  final String sourceKey;

  const CachedTileImageProvider({
    required this.url,
    this.headers = const {},
    this.sourceKey = 'general',
  });

  @override
  Future<CachedTileImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<CachedTileImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    CachedTileImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: 1.0,
      debugLabel: key.url,
      informationCollector: () => [DiagnosticsProperty('Tile URL', key.url)],
    );
  }

  Future<ui.Codec> _loadAsync(
    CachedTileImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    try {
      final bytes = await TileCacheManager.instance.getTileBytes(
        key.url,
        headers: key.headers,
        sourceKey: key.sourceKey,
      );

      if (bytes != null && bytes.isNotEmpty) {
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        return await decode(buffer);
      }
    } catch (_) {}

    // Graceful fallback to 1x1 transparent PNG if download/decode fails
    final fallbackBuffer = await ui.ImmutableBuffer.fromUint8List(
      kTransparentTileBytes,
    );
    return await decode(fallbackBuffer);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CachedTileImageProvider &&
          runtimeType == other.runtimeType &&
          url == other.url &&
          sourceKey == other.sourceKey;

  @override
  int get hashCode => Object.hash(url, sourceKey);
}
