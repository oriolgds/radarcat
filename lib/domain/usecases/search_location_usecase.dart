import '../../data/datasources/nominatim_remote_datasource.dart';
import '../entities/app_entities.dart';

class SearchLocationUseCase {
  final NominatimRemoteDataSource _dataSource;

  SearchLocationUseCase({NominatimRemoteDataSource? dataSource})
      : _dataSource = dataSource ?? NominatimRemoteDataSource();

  Future<List<SearchLocation>> call(String query) {
    return _dataSource.searchPlaces(query);
  }
}
