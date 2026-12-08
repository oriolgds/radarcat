import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:radarcat/data/datasources/database/app_database.dart';
import 'package:radarcat/domain/entities/app_entities.dart';
import 'package:radarcat/domain/usecases/calculate_precipitation_usecase.dart';
import 'package:radarcat/presentation/providers/favorites_providers.dart';
import 'package:radarcat/presentation/providers/precipitation_providers.dart';
import 'package:radarcat/presentation/screens/favorites_screen.dart';
import 'package:drift/drift.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';

class FakeCalculatePrecipitationUseCase
    implements CalculatePrecipitationUseCase {
  @override
  Future<PrecipPointResult> execute(LatLng point) async {
    return PrecipPointResult(
      point: point,
      totalMm: 3.5,
      incomplete: false,
      series: const [],
    );
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'LiquidPageRoute pushes FavoritesScreen with fluid Apple spring curve',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            favoritesStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        LiquidPageRoute(
                          builder: (_) => const FavoritesScreen(),
                        ),
                      );
                    },
                    child: const Text('Open Favorites'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Initial state: button visible
      expect(find.text('Open Favorites'), findsOneWidget);
      expect(find.byType(FavoritesScreen), findsNothing);

      // Tap to open favorites
      await tester.tap(find.text('Open Favorites'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // FavoritesScreen is transitioning in
      expect(find.byType(FavoritesScreen), findsOneWidget);

      // Finish transition
      await tester.pumpAndSettle();
      expect(find.text('Municipis favorits'), findsOneWidget);
      expect(find.text('Sense municipis favorits'), findsOneWidget);
    },
  );

  testWidgets(
    'FavoritesScreen displays favorite card with crystal pills and handles tap',
    (tester) async {
      final fakeFav = FavoriteLocation(
        id: 1,
        name: 'Barcelona',
        displayName: 'Barcelona, Barcelonès, Catalunya',
        latitude: 41.385,
        longitude: 2.173,
        note: 'Casa meva',
        createdAt: DateTime.utc(2026, 1, 1),
      );

      FavoriteLocation? poppedFav;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            favoritesStreamProvider.overrideWith(
              (ref) => Stream.value([fakeFav]),
            ),
            calculatePrecipitationUseCaseProvider.overrideWithValue(
              FakeCalculatePrecipitationUseCase(),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      poppedFav = await Navigator.of(context)
                          .push<FavoriteLocation?>(
                            LiquidPageRoute(
                              builder: (_) => const FavoritesScreen(),
                            ),
                          );
                    },
                    child: const Text('Go to Favorites'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Go to Favorites'));
      await tester.pumpAndSettle();

      // Verify favorite card contents and crystal pills
      expect(find.text('Barcelona'), findsOneWidget);
      expect(find.text('Barcelona, Barcelonès, Catalunya'), findsOneWidget);
      expect(find.text('Casa meva'), findsOneWidget);
      expect(find.byType(CupertinoCrystalPill), findsWidgets);

      // Tap the card to select favorite
      await tester.tap(find.text('Barcelona'));
      await tester.pumpAndSettle();

      // Screen should have popped and returned the selected favorite
      expect(find.byType(FavoritesScreen), findsNothing);
      expect(poppedFav?.name, equals('Barcelona'));
    },
  );
}
