import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../domain/entities/app_entities.dart';
import '../../domain/usecases/calculate_precipitation_usecase.dart';

final calculatePrecipitationUseCaseProvider =
    Provider<CalculatePrecipitationUseCase>((ref) {
  return CalculatePrecipitationUseCase();
});

class PointPrecipitationState {
  final bool isLoading;
  final LatLng? tappedPoint;
  final PrecipPointResult? result;
  final String? errorMessage;

  const PointPrecipitationState({
    this.isLoading = false,
    this.tappedPoint,
    this.result,
    this.errorMessage,
  });

  PointPrecipitationState copyWith({
    bool? isLoading,
    LatLng? tappedPoint,
    PrecipPointResult? result,
    String? errorMessage,
  }) {
    return PointPrecipitationState(
      isLoading: isLoading ?? this.isLoading,
      tappedPoint: tappedPoint ?? this.tappedPoint,
      result: result ?? this.result,
      errorMessage: errorMessage,
    );
  }
}

class PointPrecipitationNotifier extends StateNotifier<PointPrecipitationState> {
  final Ref _ref;

  PointPrecipitationNotifier(this._ref) : super(const PointPrecipitationState());

  Future<void> calculateForPoint(LatLng point) async {
    state = PointPrecipitationState(
      isLoading: true,
      tappedPoint: point,
    );

    try {
      final useCase = _ref.read(calculatePrecipitationUseCaseProvider);
      final res = await useCase.execute(point);
      state = state.copyWith(
        isLoading: false,
        result: res,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  void clear() {
    state = const PointPrecipitationState();
  }
}

final pointPrecipitationProvider =
    StateNotifierProvider<PointPrecipitationNotifier, PointPrecipitationState>(
        (ref) {
  return PointPrecipitationNotifier(ref);
});
