import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class FavoriteLocations extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get displayName => text().withLength(min: 1, max: 250)();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get note => text().nullable()();
}

@DriftDatabase(tables: [FavoriteLocations])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'radarcat_db');
  }

  Stream<List<FavoriteLocation>> watchAllFavorites() {
    return (select(favoriteLocations)..orderBy([
          (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
        ]))
        .watch();
  }

  Future<List<FavoriteLocation>> getAllFavorites() {
    return (select(favoriteLocations)..orderBy([
          (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
        ]))
        .get();
  }

  Future<int> insertFavorite(FavoriteLocationsCompanion entry) {
    return into(favoriteLocations).insert(entry);
  }

  Future<bool> updateFavoriteLocation(FavoriteLocation entry) {
    return update(favoriteLocations).replace(entry);
  }

  Future<int> deleteFavoriteById(int id) {
    return (delete(favoriteLocations)..where((t) => t.id.equals(id))).go();
  }

  Future<FavoriteLocation?> findByCoordinates(
    double lat,
    double lon, {
    double tolerance = 0.005,
  }) async {
    final list = await getAllFavorites();
    for (final fav in list) {
      if ((fav.latitude - lat).abs() < tolerance &&
          (fav.longitude - lon).abs() < tolerance) {
        return fav;
      }
    }
    return null;
  }
}
