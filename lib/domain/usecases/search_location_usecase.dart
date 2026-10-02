import '../../data/datasources/catalonia_cities_datasource.dart';
import '../../data/datasources/nominatim_remote_datasource.dart';
import '../entities/app_entities.dart';

class SearchLocationUseCase {
  final NominatimRemoteDataSource _nominatim;

  SearchLocationUseCase({NominatimRemoteDataSource? nominatim})
    : _nominatim = nominatim ?? NominatimRemoteDataSource();

  Future<List<SearchLocation>> call(String query) async {
    // Strictly search Catalonia cities with instant matching and no external network delay
    return CataloniaCitiesDataSource.searchCities(query);
  }

  /// Resolves GPS coordinates to a Catalonia municipality name.
  /// Tries online reverse geocoding with a 2-second timeout, then falls back
  /// to the nearest municipality from the offline Catalonia database.
  Future<({String name, String displayName})> reverseGeocode(
    double lat,
    double lon,
  ) async {
    try {
      final res = await _nominatim
          .reverseGeocode(lat, lon)
          .timeout(const Duration(seconds: 2));
      if (res != null) return res;
    } catch (_) {}

    final nearest = CataloniaCitiesDataSource.findNearest(lat, lon);
    return (name: nearest.name, displayName: nearest.displayName);
  }
}
