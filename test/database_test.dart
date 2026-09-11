import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/data/datasources/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('AppDatabase - FavoriteLocations', () {
    test('inserts, streams, and deletes a favorite location', () async {
      final id = await db.insertFavorite(
        FavoriteLocationsCompanion.insert(
          name: 'Vic',
          displayName: 'Vic, Osona (Barcelona)',
          latitude: 41.9304,
          longitude: 2.2549,
          note: const Value('Centre ciutat'),
        ),
      );

      expect(id, greaterThan(0));

      final all = await db.getAllFavorites();
      expect(all.length, equals(1));
      expect(all.first.name, equals('Vic'));
      expect(all.first.note, equals('Centre ciutat'));

      // Find by coordinates
      final found = await db.findByCoordinates(41.930, 2.255);
      expect(found, isNotNull);
      expect(found!.id, equals(id));

      // Update favorite note
      await db.updateFavoriteLocation(
        all.first.copyWith(note: const Value('Nova nota')),
      );
      final updated = await db.getAllFavorites();
      expect(updated.first.note, equals('Nova nota'));

      // Delete favorite
      final deletedCount = await db.deleteFavoriteById(id);
      expect(deletedCount, equals(1));

      final empty = await db.getAllFavorites();
      expect(empty.isEmpty, isTrue);
    });

    test('watchAllFavorites emits updates reactively', () async {
      final expectation = expectLater(
        db.watchAllFavorites(),
        emitsInOrder([
          isEmpty,
          hasLength(1),
          isEmpty,
        ]),
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));

      final id = await db.insertFavorite(
        FavoriteLocationsCompanion.insert(
          name: 'Girona',
          displayName: 'Girona, Gironès',
          latitude: 41.979,
          longitude: 2.821,
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));

      await db.deleteFavoriteById(id);

      await expectation;
    });
  });
}
