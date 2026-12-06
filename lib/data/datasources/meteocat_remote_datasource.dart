import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/geo_math.dart';
import '../../domain/entities/app_entities.dart';

class MeteocatRemoteDataSource {
  final Dio _dio;

  MeteocatRemoteDataSource({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
              headers: {'User-Agent': 'RadarCAT-Flutter/1.0'},
            ),
          );

  /// Checks if a tile image exists for a given timestamp.
  ///
  /// Uses HEAD (no body transfer) — this probe runs up to 6 times per
  /// 60-second poll cycle and previously downloaded every candidate tile's
  /// full PNG body just to read the status line (plan §4.2). Falls back to a
  /// ranged GET if the server rejects HEAD.
  Future<bool> checkTileExists(String url) async {
    try {
      final response = await _dio.head<void>(url);
      return response.statusCode == 200;
    } catch (_) {
      // HEAD unsupported or network hiccup — retry with a bodyless range GET.
    }
    try {
      final response = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {'Range': 'bytes=0-0'},
          validateStatus: (status) => status != null && status < 400,
        ),
      );
      return response.statusCode == 200 ||
          response.statusCode == 206;
    } catch (_) {
      return false;
    }
  }

  /// Finds the latest available timestamp for the specified mode (rain/snow).
  Future<DateTime?> findLatestAvailableTimestamp(RadarMode mode) async {
    final template = switch (mode) {
      RadarMode.snow => AppConstants.snowUrlTemplate,
      RadarMode.radarLightning => AppConstants.radarLlampsUrlTemplate,
      _ => AppConstants.rainUrlTemplate,
    };

    final start = GeoMath.roundDownToInterval(
      DateTime.now(),
      AppConstants.intervalMinutes,
    );
    final candidates = <DateTime>[];

    for (var i = 0; i < 6; i++) {
      candidates.add(
        start.subtract(Duration(minutes: i * AppConstants.intervalMinutes)),
      );
    }

    final results = await Future.wait(
      candidates.map((date) async {
        final testUrl = GeoMath.formatMeteocatTileUrl(
          template: template,
          dateUtc: date,
          z: 7,
          x: 64,
          yTms: 80,
        );
        final exists = await checkTileExists(testUrl);
        return MapEntry(date, exists);
      }),
    );

    for (final entry in results) {
      if (entry.value) {
        return entry.key;
      }
    }
    return null;
  }

  /// Finds the latest available base timestamp for advection prediction (rain only).
  /// Tests candidate base timestamps: [latestRadar], then [latestRadar - 6min].
  Future<DateTime?> findLatestAvailableAdveccioTimestamp(
    DateTime latestRadar,
  ) async {
    final candidates = [
      latestRadar,
      latestRadar.subtract(Duration(minutes: AppConstants.intervalMinutes)),
    ];

    for (final base in candidates) {
      final testTarget = base.add(
        Duration(minutes: AppConstants.intervalMinutes),
      );
      final testUrl = GeoMath.formatMeteocatAdveccioTileUrl(
        template: AppConstants.adveccioUrlTemplate,
        baseDateUtc: base,
        targetDateUtc: testTarget,
        z: 7,
        x: 64,
        yTms: 80,
      );
      final exists = await checkTileExists(testUrl);
      if (exists) {
        return base;
      }
    }
    return null;
  }

  /// Downloads tile image bytes directly.
  Future<Uint8List?> fetchTileBytes(String url) async {
    try {
      final response = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          validateStatus: (status) => status == 200,
        ),
      );
      if (response.data != null) {
        return Uint8List.fromList(response.data!);
      }
    } catch (_) {
      // Ignored for missing or error tiles
    }
    return null;
  }
}
