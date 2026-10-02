import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/constants/app_constants.dart';
import '../models/geojson_layer_data.dart';

class ICGCRemoteDataSource {
  final Dio _dio;
  GeoJsonLayerData? _cachedComarques;
  GeoJsonLayerData? _cachedMunicipis;

  ICGCRemoteDataSource({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
              headers: {
                'User-Agent': 'RadarCAT-Flutter/1.0',
                'Accept': 'application/json',
              },
            ),
          );

  Future<File?> _getLocalCacheFile(String filename) async {
    try {
      final cacheDir = await getApplicationCacheDirectory();
      final dir = Directory('${cacheDir.path}/icgc_cache');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return File('${dir.path}/$filename');
    } catch (_) {
      return null;
    }
  }

  Future<GeoJsonLayerData> fetchComarques() async {
    if (_cachedComarques != null) return _cachedComarques!;

    // 1. Try reading from local disk cache
    final localFile = await _getLocalCacheFile('comarques.json');
    if (localFile != null && await localFile.exists()) {
      try {
        final content = await localFile.readAsString();
        if (content.isNotEmpty) {
          final data = await Isolate.run(() {
            final json = jsonDecode(content) as Map<String, dynamic>;
            return GeoJsonLayerData.fromJson(json);
          });
          _cachedComarques = data;
          return data;
        }
      } catch (_) {}
    }

    // 2. Fetch from network
    try {
      final response = await _dio.get<String>(
        AppConstants.comarquesWfsUrl,
        options: Options(responseType: ResponseType.plain),
      );

      if (response.data != null && response.data!.isNotEmpty) {
        final rawString = response.data!;
        // Save to disk cache asynchronously
        if (localFile != null) {
          localFile.writeAsString(rawString, flush: false).ignore();
        }

        final data = await Isolate.run(() {
          final json = jsonDecode(rawString) as Map<String, dynamic>;
          return GeoJsonLayerData.fromJson(json);
        });
        _cachedComarques = data;
        return data;
      }
    } catch (e) {
      if (_cachedComarques != null) return _cachedComarques!;
      rethrow;
    }

    throw Exception(
      'No s\'han pogut descarregar les dades de comarques de l\'ICGC',
    );
  }

  Future<GeoJsonLayerData> fetchMunicipis() async {
    if (_cachedMunicipis != null) return _cachedMunicipis!;

    // 1. Try reading from local disk cache
    final localFile = await _getLocalCacheFile('municipis_v2.json');
    if (localFile != null && await localFile.exists()) {
      try {
        final content = await localFile.readAsString();
        if (content.isNotEmpty) {
          final data = await Isolate.run(() {
            final json = jsonDecode(content) as Map<String, dynamic>;
            return GeoJsonLayerData.fromJson(json);
          });
          _cachedMunicipis = data;
          return data;
        }
      } catch (_) {}
    }

    // 2. Fetch from network
    try {
      final response = await _dio.get<String>(
        AppConstants.municipisWfsUrl,
        options: Options(responseType: ResponseType.plain),
      );

      if (response.data != null && response.data!.isNotEmpty) {
        final rawString = response.data!;
        if (localFile != null) {
          localFile.writeAsString(rawString, flush: false).ignore();
          _getLocalCacheFile('municipis.json').then((legacy) async {
            if (legacy != null && await legacy.exists()) {
              await legacy.delete();
            }
          }).ignore();
        }

        final data = await Isolate.run(() {
          final json = jsonDecode(rawString) as Map<String, dynamic>;
          return GeoJsonLayerData.fromJson(json);
        });
        _cachedMunicipis = data;
        return data;
      }
    } catch (e) {
      // Fallback to legacy cache if network failed and no v2 cache
      final legacyFile = await _getLocalCacheFile('municipis.json');
      if (legacyFile != null && await legacyFile.exists()) {
        try {
          final content = await legacyFile.readAsString();
          if (content.isNotEmpty) {
            final data = await Isolate.run(() {
              final json = jsonDecode(content) as Map<String, dynamic>;
              return GeoJsonLayerData.fromJson(json);
            });
            _cachedMunicipis = data;
            return data;
          }
        } catch (_) {}
      }
      if (_cachedMunicipis != null) return _cachedMunicipis!;
      rethrow;
    }

    throw Exception(
      'No s\'han pogut descarregar els termes municipals de l\'ICGC',
    );
  }
}
