import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:latlong2/latlong.dart';

import '../../core/utils/geo_math.dart';
import '../../data/datasources/meteocat_xema_remote_datasource.dart';
import '../../domain/entities/xema_entities.dart';

final xemaRemoteDataSourceProvider = Provider<MeteocatXemaRemoteDataSource>((
  ref,
) {
  return MeteocatXemaRemoteDataSource();
});

/// Exposes the complete list of 189 XEMA weather stations across Catalonia.
final xemaStationsProvider = FutureProvider<List<XemaStation>>((ref) async {
  final ds = ref.watch(xemaRemoteDataSourceProvider);
  return ds.fetchAllStations();
});

/// Finds the nearest station to a given coordinate.
final nearestStationProvider =
    Provider.family<({XemaStation station, double distanceKm})?, LatLng>((
      ref,
      point,
    ) {
      return GeoMath.findNearestStation(point);
    });

/// Fetches full historical details, summary, and graphs for a given station.
final xemaStationDetailsProvider =
    FutureProvider.family<XemaStationDetails, String>((ref, stationCode) async {
      final ds = ref.watch(xemaRemoteDataSourceProvider);
      return ds.fetchStationDetails(stationCode);
    });

/// Active station selected by the user for inspection.
final selectedStationProvider = StateProvider<XemaStation?>((ref) => null);
