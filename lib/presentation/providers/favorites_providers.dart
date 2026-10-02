import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/database/app_database.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

final favoritesStreamProvider = StreamProvider<List<FavoriteLocation>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchAllFavorites();
});

class FavoritesController {
  final AppDatabase _db;

  FavoritesController(this._db);

  Future<int> addFavorite({
    required String name,
    required String displayName,
    required double latitude,
    required double longitude,
    String? note,
  }) async {
    return _db.insertFavorite(
      FavoriteLocationsCompanion.insert(
        name: name,
        displayName: displayName,
        latitude: latitude,
        longitude: longitude,
        note: Value(note),
      ),
    );
  }

  Future<void> removeFavorite(int id) async {
    await _db.deleteFavoriteById(id);
  }

  Future<void> updateFavoriteNote(FavoriteLocation fav, String? newNote) async {
    await _db.updateFavoriteLocation(fav.copyWith(note: Value(newNote)));
  }

  Future<FavoriteLocation?> findFavoriteNear(
    double lat,
    double lon, {
    double tolerance = 0.005,
  }) async {
    return _db.findByCoordinates(lat, lon, tolerance: tolerance);
  }

  Future<bool> toggleFavorite({
    required String name,
    required String displayName,
    required double latitude,
    required double longitude,
  }) async {
    final existing = await findFavoriteNear(latitude, longitude);
    if (existing != null) {
      await removeFavorite(existing.id);
      return false; // Removed
    } else {
      await addFavorite(
        name: name,
        displayName: displayName,
        latitude: latitude,
        longitude: longitude,
      );
      return true; // Added
    }
  }
}

final favoritesControllerProvider = Provider<FavoritesController>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return FavoritesController(db);
});
