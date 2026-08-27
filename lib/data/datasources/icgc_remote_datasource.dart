import 'package:dio/dio.dart';
import '../../core/constants/app_constants.dart';
import '../models/geojson_layer_data.dart';

class ICGCRemoteDataSource {
  final Dio _dio;
  GeoJsonLayerData? _cachedComarques;
  GeoJsonLayerData? _cachedMunicipis;

  ICGCRemoteDataSource({Dio? dio})
      : _dio = dio ??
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

  Future<GeoJsonLayerData> fetchComarques() async {
    if (_cachedComarques != null) return _cachedComarques!;

    final response = await _dio.get<Map<String, dynamic>>(
      AppConstants.comarquesWfsUrl,
      options: Options(responseType: ResponseType.json),
    );

    if (response.data != null) {
      _cachedComarques = GeoJsonLayerData.fromJson(response.data!);
      return _cachedComarques!;
    }
    throw Exception('No s\'han pogut descarregar les dades de comarques de l\'ICGC');
  }

  Future<GeoJsonLayerData> fetchMunicipis() async {
    if (_cachedMunicipis != null) return _cachedMunicipis!;

    final response = await _dio.get<Map<String, dynamic>>(
      AppConstants.municipisWfsUrl,
      options: Options(responseType: ResponseType.json),
    );

    if (response.data != null) {
      _cachedMunicipis = GeoJsonLayerData.fromJson(response.data!);
      return _cachedMunicipis!;
    }
    throw Exception('No s\'han pogut descarregar els termes municipals de l\'ICGC');
  }
}
