import 'package:dio/dio.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_entities.dart';

class NominatimRemoteDataSource {
  final Dio _dio;

  NominatimRemoteDataSource({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
              headers: {
                'User-Agent': 'RadarCAT-Flutter-App/1.0',
                'Accept': 'application/json',
              },
            ),
          );

  Future<List<SearchLocation>> searchPlaces(String query) async {
    if (query.trim().length < 3) return [];

    final response = await _dio.get<List<dynamic>>(
      AppConstants.nominatimSearchUrl,
      queryParameters: {
        'format': 'jsonv2',
        'addressdetails': '1',
        'limit': '6',
        'q': query.trim(),
        'viewbox': AppConstants.catalunyaViewbox,
        'bounded': '0',
        'accept-language': 'ca',
      },
    );

    final list = <SearchLocation>[];
    if (response.data != null) {
      for (final item in response.data!) {
        if (item is! Map<String, dynamic>) continue;
        final latStr = item['lat']?.toString();
        final lonStr = item['lon']?.toString();
        final displayName = item['display_name']?.toString() ?? '';

        if (latStr == null || lonStr == null) continue;
        final lat = double.tryParse(latStr);
        final lon = double.tryParse(lonStr);
        if (lat == null || lon == null) continue;

        final shortName = displayName.split(',').first.trim();
        List<double>? bbox;
        final rawBbox = item['boundingbox'];
        if (rawBbox is List && rawBbox.length == 4) {
          final b0 = double.tryParse(rawBbox[0].toString());
          final b1 = double.tryParse(rawBbox[1].toString());
          final b2 = double.tryParse(rawBbox[2].toString());
          final b3 = double.tryParse(rawBbox[3].toString());
          if (b0 != null && b1 != null && b2 != null && b3 != null) {
            bbox = [b0, b1, b2, b3];
          }
        }

        list.add(
          SearchLocation(
            displayName: displayName,
            shortName: shortName,
            lat: lat,
            lon: lon,
            boundingBox: bbox,
          ),
        );
      }
    }
    return list;
  }

  /// Reverse geocodes coordinates to a municipality/town name in Catalan.
  Future<({String name, String displayName})?> reverseGeocode(
    double lat,
    double lon,
  ) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://nominatim.openstreetmap.org/reverse',
        queryParameters: {
          'format': 'jsonv2',
          'lat': lat,
          'lon': lon,
          'accept-language': 'ca',
          'zoom': '14',
        },
      );
      if (response.data != null) {
        final address = response.data!['address'] as Map<String, dynamic>?;
        final name =
            address?['city'] ??
            address?['town'] ??
            address?['village'] ??
            address?['municipality'] ??
            address?['hamlet'] ??
            response.data!['name'];
        final county = address?['county'] ?? address?['state_district'] ?? '';
        final state = address?['state'] ?? 'Catalunya';
        if (name != null && name.toString().trim().isNotEmpty) {
          final cityName = name.toString().trim();
          final display = county.toString().isNotEmpty
              ? '$cityName, ${county.toString()}'
              : '$cityName, ${state.toString()}';
          return (name: cityName, displayName: display);
        }
      }
    } catch (_) {}
    return null;
  }
}
