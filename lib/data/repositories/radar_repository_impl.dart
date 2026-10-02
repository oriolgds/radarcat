import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_entities.dart';
import '../datasources/meteocat_remote_datasource.dart';
import '../models/radar_frame.dart';

abstract class RadarRepository {
  Future<List<RadarFrame>> fetchTimeline(
    RadarMode mode, {
    bool includePrediction = true,
  });
  Future<DateTime?> checkLatestTimestamp(RadarMode mode);
}

class RadarRepositoryImpl implements RadarRepository {
  final MeteocatRemoteDataSource _dataSource;

  RadarRepositoryImpl({MeteocatRemoteDataSource? dataSource})
    : _dataSource = dataSource ?? MeteocatRemoteDataSource();

  @override
  Future<DateTime?> checkLatestTimestamp(RadarMode mode) async {
    return _dataSource.findLatestAvailableTimestamp(mode);
  }

  @override
  Future<List<RadarFrame>> fetchTimeline(
    RadarMode mode, {
    bool includePrediction = true,
  }) async {
    final latestDate = await _dataSource.findLatestAvailableTimestamp(mode);
    if (latestDate == null) {
      return [];
    }

    final frames = <RadarFrame>[];
    // Past observation frames
    for (var i = AppConstants.timelineLength - 1; i >= 0; i--) {
      final date = latestDate.subtract(
        Duration(minutes: i * AppConstants.intervalMinutes),
      );
      frames.add(RadarFrame(date));
    }

    // Future advection prediction frames (rain only, up to 1 hour = 10 intervals of 6 min)
    if (mode == RadarMode.rain && includePrediction) {
      final adveccioBase = await _dataSource
          .findLatestAvailableAdveccioTimestamp(latestDate);
      if (adveccioBase != null) {
        for (var i = 1; i <= AppConstants.predictionFramesCount; i++) {
          final targetDate = adveccioBase.add(
            Duration(minutes: i * AppConstants.intervalMinutes),
          );
          if (targetDate.isAfter(latestDate)) {
            frames.add(
              RadarFrame(
                targetDate,
                isPrediction: true,
                predictionBaseDateUtc: adveccioBase,
              ),
            );
          }
        }
      }
    }

    return frames;
  }
}
