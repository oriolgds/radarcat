import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/app_entities.dart';
import '../../domain/usecases/calculate_precipitation_usecase.dart';

import 'search_providers.dart';

final calculatePrecipitationUseCaseProvider =
    Provider<CalculatePrecipitationUseCase>((ref) {
      return CalculatePrecipitationUseCase();
    });

class PointPrecipitationState {
  final bool isLoading;
  final LatLng? tappedPoint;
  final String? locationName;
  final PrecipPointResult? result;
  final String? errorMessage;

  const PointPrecipitationState({
    this.isLoading = false,
    this.tappedPoint,
    this.locationName,
    this.result,
    this.errorMessage,
  });

  PointPrecipitationState copyWith({
    bool? isLoading,
    LatLng? tappedPoint,
    String? locationName,
    PrecipPointResult? result,
    String? errorMessage,
  }) {
    return PointPrecipitationState(
      isLoading: isLoading ?? this.isLoading,
      tappedPoint: tappedPoint ?? this.tappedPoint,
      locationName: locationName ?? this.locationName,
      result: result ?? this.result,
      errorMessage: errorMessage,
    );
  }
}

class PointPrecipitationNotifier
    extends StateNotifier<PointPrecipitationState> {
  final Ref _ref;

  PointPrecipitationNotifier(this._ref)
    : super(const PointPrecipitationState());

  Future<void> calculateForPoint(LatLng point, {String? locationName}) async {
    state = PointPrecipitationState(
      isLoading: true,
      tappedPoint: point,
      locationName: locationName,
    );

    if (locationName == null) {
      _resolveNameAsync(point);
    }

    try {
      final useCase = _ref.read(calculatePrecipitationUseCaseProvider);
      final res = await useCase.execute(point);
      state = state.copyWith(isLoading: false, result: res, errorMessage: null);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  void _resolveNameAsync(LatLng point) async {
    try {
      final searchUseCase = _ref.read(searchLocationUseCaseProvider);
      final res = await searchUseCase.reverseGeocode(
        point.latitude,
        point.longitude,
      );
      if (state.tappedPoint == point && state.locationName == null) {
        state = state.copyWith(locationName: res.name);
      }
    } catch (_) {}
  }

  void clear() {
    state = const PointPrecipitationState();
  }
}

final pointPrecipitationProvider =
    StateNotifierProvider<PointPrecipitationNotifier, PointPrecipitationState>((
      ref,
    ) {
      return PointPrecipitationNotifier(ref);
    });
