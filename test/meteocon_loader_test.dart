import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/presentation/widgets/apple_weather_icon.dart';
import 'package:radarcat/presentation/widgets/meteocon_loader.dart';

void main() {
  testWidgets(
    'MeteoconLoader renders the static vector fallback under the test env',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: MeteoconLoader(size: 48))),
        ),
      );
      await tester.pump();

      // FLUTTER_TEST returns no Lottie bytes, so the multi-layer static
      // painter must be on screen (never blank).
      final painters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<AppleWeatherIconPainter>();
      expect(painters, isNotEmpty);
    },
  );

  testWidgets(
    'Exclusive rotation: full pool before repeats, never twice in a row',
    (tester) async {
      MeteoconLoader.debugResetRotation();
      const poolSize = 18;

      final seen = <String>[];
      for (var i = 0; i < 40; i++) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('loader-$i'),
            home: const Scaffold(
              body: Center(child: MeteoconLoader(size: 32)),
            ),
          ),
        );
        await tester.pump();
        final slug = MeteoconLoader.debugLastSlug;
        expect(slug, isNotNull);
        seen.add(slug!);
      }

      // With a fresh rotation the first full pass is all unique.
      expect(seen.take(poolSize).toSet().length, poolSize);

      // No icon ever appears twice in a row.
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], isNot(equals(seen[i - 1])), reason: 'index $i');
      }

      // Exclusivity: a fresh rotation shows the whole pool before any
      // repeat; across reshuffles the boundary carry-over guarantees a
      // minimum spacing of 3 between two appearances of the same icon.
      final lastSeen = <String, int>{};
      for (var i = 0; i < seen.length; i++) {
        final prev = lastSeen[seen[i]];
        if (prev != null) {
          expect(i - prev, greaterThanOrEqualTo(3),
              reason: 'slug ${seen[i]} repeated too early at index $i');
        }
        lastSeen[seen[i]] = i;
      }
    },
  );
}
