import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/core/constants/app_constants.dart';
import 'package:radarcat/data/datasources/meteocat_remote_datasource.dart';
import 'package:radarcat/data/repositories/radar_repository_impl.dart';
import 'package:radarcat/domain/entities/app_entities.dart';

class MockMeteocatRemoteDataSource extends MeteocatRemoteDataSource {
  final DateTime mockLatestDate;
  final DateTime? mockAdveccioBase;

  MockMeteocatRemoteDataSource({
    required this.mockLatestDate,
    this.mockAdveccioBase,
  });

  @override
  Future<DateTime?> findLatestAvailableTimestamp(RadarMode mode) async {
    return mockLatestDate;
  }

  @override
  Future<DateTime?> findLatestAvailableAdveccioTimestamp(
    DateTime latestRadar,
  ) async {
    return mockAdveccioBase;
  }
}

void main() {
  group('RadarRepositoryImpl', () {
    test(
      'fetchTimeline includes both observations and predictions for rain',
      () async {
        final latestRadar = DateTime.utc(2026, 9, 11, 18, 36);
        final adveccioBase = DateTime.utc(2026, 9, 11, 18, 36);

        final dataSource = MockMeteocatRemoteDataSource(
          mockLatestDate: latestRadar,
          mockAdveccioBase: adveccioBase,
        );
        final repo = RadarRepositoryImpl(dataSource: dataSource);

        final frames = await repo.fetchTimeline(
          RadarMode.rain,
          includePrediction: true,
        );

        expect(
          frames.length,
          equals(
            AppConstants.timelineLength + AppConstants.predictionFramesCount,
          ),
        );

        // First 27 frames are past observations
        final observations = frames.where((f) => !f.isPrediction).toList();
        expect(observations.length, equals(AppConstants.timelineLength));
        expect(observations.last.dateUtc, equals(latestRadar));

        // Next 10 frames are predictions
        final predictions = frames.where((f) => f.isPrediction).toList();
        expect(predictions.length, equals(AppConstants.predictionFramesCount));
        expect(
          predictions.first.dateUtc,
          equals(latestRadar.add(const Duration(minutes: 6))),
        );
        expect(
          predictions.last.dateUtc,
          equals(latestRadar.add(const Duration(minutes: 60))),
        );

        for (final p in predictions) {
          expect(p.predictionBaseDateUtc, equals(adveccioBase));
          expect(p.dateUtc.isAfter(latestRadar), isTrue);
          expect(p.rainTileUrlTemplate, contains('tiles/adveccio'));
        }
      },
    );

    test(
      'fetchTimeline excludes predictions when includePrediction is false',
      () async {
        final latestRadar = DateTime.utc(2026, 9, 11, 18, 36);
        final adveccioBase = DateTime.utc(2026, 9, 11, 18, 36);

        final dataSource = MockMeteocatRemoteDataSource(
          mockLatestDate: latestRadar,
          mockAdveccioBase: adveccioBase,
        );
        final repo = RadarRepositoryImpl(dataSource: dataSource);

        final frames = await repo.fetchTimeline(
          RadarMode.rain,
          includePrediction: false,
        );

        expect(frames.length, equals(AppConstants.timelineLength));
        expect(frames.every((f) => !f.isPrediction), isTrue);
      },
    );

    test('fetchTimeline excludes predictions for snow mode', () async {
      final latestRadar = DateTime.utc(2026, 9, 11, 18, 36);
      final adveccioBase = DateTime.utc(2026, 9, 11, 18, 36);

      final dataSource = MockMeteocatRemoteDataSource(
        mockLatestDate: latestRadar,
        mockAdveccioBase: adveccioBase,
      );
      final repo = RadarRepositoryImpl(dataSource: dataSource);

      final frames = await repo.fetchTimeline(
        RadarMode.snow,
        includePrediction: true,
      );

      expect(frames.length, equals(AppConstants.timelineLength));
      expect(frames.every((f) => !f.isPrediction), isTrue);
    });
  });
}
