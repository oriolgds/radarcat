import '../../data/models/radar_frame.dart';
import '../../data/repositories/radar_repository_impl.dart';
import '../entities/app_entities.dart';

class FetchTimelineUseCase {
  final RadarRepository _repository;

  FetchTimelineUseCase(this._repository);

  Future<List<RadarFrame>> call(
    RadarMode mode, {
    bool includePrediction = true,
  }) {
    return _repository.fetchTimeline(
      mode,
      includePrediction: includePrediction,
    );
  }
}
