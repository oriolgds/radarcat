import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:radarcat/core/services/meteocons_cache_service.dart';
import 'package:radarcat/core/utils/weather_symbol_helper.dart';
import 'package:radarcat/presentation/widgets/apple_weather_icon.dart';

void main() {
  group('WeatherSymbolHelper Meteocons mapping', () {
    test('maps all Meteocat sky codes and day/night variants to Meteocons v3 slugs', () {
      expect(WeatherSymbolHelper.getMeteoconSlug('1'), equals('clear-day'));
      expect(WeatherSymbolHelper.getMeteoconSlug('1n'), equals('clear-night'));
      expect(
        WeatherSymbolHelper.getMeteoconSlug('1', forceNight: true),
        equals('clear-night'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('2'),
        equals('partly-cloudy-day'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('2', forceNight: true),
        equals('partly-cloudy-night'),
      );
      expect(WeatherSymbolHelper.getMeteoconSlug('4'), equals('overcast-day'));
      expect(WeatherSymbolHelper.getMeteoconSlug('5'), equals('cloudy'));
      expect(
        WeatherSymbolHelper.getMeteoconSlug('6'),
        equals('partly-cloudy-day-drizzle'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('7'),
        equals('partly-cloudy-day-rain'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('8'),
        equals('extreme-day-rain'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('9'),
        equals('thunderstorms-day-rain'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('10'),
        equals('thunderstorms-extreme-rain'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('11'),
        equals('partly-cloudy-day-snow'),
      );
      expect(
        WeatherSymbolHelper.getMeteoconSlug('12'),
        equals('extreme-day-snow'),
      );
      expect(WeatherSymbolHelper.getMeteoconSlug('13'), equals('fog-day'));
      expect(WeatherSymbolHelper.getMeteoconSlug('14'), equals('mist'));
      expect(WeatherSymbolHelper.getMeteoconSlug('20'), equals('overcast-day'));
      expect(WeatherSymbolHelper.getMeteoconSlug('22'), equals('partly-cloudy-day-sleet'));
      expect(WeatherSymbolHelper.getMeteoconSlug('24'), equals('partly-cloudy-day-hail'));
      expect(WeatherSymbolHelper.getMeteoconSlug('28'), equals('haze-day'));
      expect(WeatherSymbolHelper.getMeteoconSlug('32'), equals('extreme-rain'));

      expect(
        WeatherSymbolHelper.getMeteoconUrl('13'),
        equals('https://cdn.meteocons.com/3.0.0-next.10/lottie/fill/fog-day.json'),
      );
    });
  });

  group('MeteoconsCacheService & AppleWeatherIcon', () {
    final minimalLottie = Uint8List.fromList(
      utf8.encode(
        '{"v":"5.9.0","fr":60,"ip":0,"op":60,"w":128,"h":128,"nm":"icon","ddd":0,"assets":[],"layers":[]}',
      ),
    );

    setUp(() {
      MeteoconsCacheService.instance.clearCacheForTest();
    });

    tearDown(() {
      MeteoconsCacheService.instance.clearCacheForTest();
    });

    test('deduplicates concurrent fetches and caches bytes in memory', () async {
      var fetchCount = 0;
      MeteoconsCacheService.instance.testFetcher = (url) async {
        fetchCount++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return minimalLottie;
      };

      final results = await Future.wait([
        MeteoconsCacheService.instance.loadLottie('fog-day'),
        MeteoconsCacheService.instance.loadLottie('fog-day'),
        MeteoconsCacheService.instance.loadLottie('fog-day'),
      ]);

      expect(fetchCount, equals(1));
      expect(results[0], equals(minimalLottie));
      expect(MeteoconsCacheService.instance.getCachedSync('fog-day'), equals(minimalLottie));

      // Subsequent call hits memory cache without fetching
      final cached = await MeteoconsCacheService.instance.loadLottie('fog-day');
      expect(cached, equals(minimalLottie));
      expect(fetchCount, equals(1));
    });

    testWidgets('AppleWeatherIcon renders Lottie when cached and fallback when unavailable', (tester) async {
      MeteoconsCacheService.instance.seedMemoryCache('clear-day', minimalLottie);
      MeteoconsCacheService.instance.testFetcher = (_) async => null;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                AppleWeatherIcon(code: '1', size: 28),
                AppleWeatherIcon(code: '13', size: 28),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(Lottie), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });
}
