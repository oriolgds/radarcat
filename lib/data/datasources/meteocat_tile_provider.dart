import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';

import 'cached_tile_provider.dart';

/// 1x1 transparent PNG bytes used as a graceful fallback when a tile returns 404
/// (e.g. coordinates outside Catalonia radar coverage).
final Uint8List kTransparentTileBytes = Uint8List.fromList([
  137,
  80,
  78,
  71,
  13,
  10,
  26,
  10,
  0,
  0,
  0,
  13,
  73,
  72,
  68,
  82,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  1,
  8,
  6,
  0,
  0,
  0,
  31,
  21,
  196,
  137,
  0,
  0,
  0,
  11,
  73,
  68,
  65,
  84,
  120,
  156,
  99,
  97,
  0,
  2,
  0,
  0,
  25,
  0,
  5,
  164,
  165,
  53,
  172,
  0,
  0,
  0,
  0,
  73,
  69,
  78,
  68,
  174,
  66,
  96,
  130,
]);

/// Custom [TileProvider] for Meteocat radar and precipitation layers.
///
/// Zero-pads coordinates for Meteocat TMS paths and converts the Y axis from
/// XYZ/slippy (origin top) to TMS (origin bottom):
/// - zoom `{z}`: 2 digits (e.g. `07`)
/// - tile `{x}`: 3 digits (e.g. `064`)
/// - tile `{y}`: 3 digits TMS value (e.g. `080`), computed as `2^z - 1 - y_xyz`
///
/// NOTE: flutter_map always passes XYZ coordinates to [getTileUrl], even when
/// `tms: true` is set on the [TileLayer]. The TMS conversion must be done here.
class MeteocatTileProvider extends CachedTileProvider {
  MeteocatTileProvider({super.headers}) : super(sourceKey: 'meteocat_radar');

  @override
  String getTileUrl(TileCoordinates coordinates, TileLayer options) {
    final z = coordinates.z.toString().padLeft(2, '0');
    final x = coordinates.x.toString().padLeft(3, '0');
    // Convert from XYZ (y=0 at top) to TMS (y=0 at bottom).
    final yTms = (1 << coordinates.z) - 1 - coordinates.y;
    final y = yTms.toString().padLeft(3, '0');

    final url = options.urlTemplate ?? '';
    return url.replaceAll('{z}', z).replaceAll('{x}', x).replaceAll('{y}', y);
  }
}
