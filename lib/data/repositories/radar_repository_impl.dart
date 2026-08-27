import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_entities.dart';
import '../datasources/meteocat_remote_datasource.dart';
import '../models/radar_frame.dart';

abstract class RadarRepository {
  Future<List<RadarFrame>> fetchTimeline(RadarMode mode);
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
  Future<List<RadarFrame>> fetchTimeline(RadarMode mode) async {
    final latestDate = await _dataSource.findLatestAvailableTimestamp(mode);
    if (latestDate == null) {
      return [];
    }

    final frames = <RadarFrame>[];
    for (var i = AppConstants.timelineLength - 1; i >= 0; i--) {
      final date = latestDate.subtract(Duration(minutes: i * AppConstants.intervalMinutes));
      frames.add(RadarFrame(date));
    }
    return frames;
  }
}
