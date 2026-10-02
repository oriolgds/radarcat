import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../domain/entities/app_entities.dart';
import '../../domain/usecases/search_location_usecase.dart';

final searchLocationUseCaseProvider = Provider<SearchLocationUseCase>((ref) {
  return SearchLocationUseCase();
});

class SearchState {
  final String query;
  final List<SearchLocation> suggestions;
  final bool isLoading;
  final List<SearchLocation> pinnedMarkers;
  final SearchLocation? tempMarker;

  const SearchState({
    this.query = '',
    this.suggestions = const [],
    this.isLoading = false,
    this.pinnedMarkers = const [],
    this.tempMarker,
  });

  SearchState copyWith({
    String? query,
    List<SearchLocation>? suggestions,
    bool? isLoading,
    List<SearchLocation>? pinnedMarkers,
    SearchLocation? tempMarker,
    bool clearTempMarker = false,
  }) {
    return SearchState(
      query: query ?? this.query,
      suggestions: suggestions ?? this.suggestions,
      isLoading: isLoading ?? this.isLoading,
      pinnedMarkers: pinnedMarkers ?? this.pinnedMarkers,
      tempMarker: clearTempMarker ? null : (tempMarker ?? this.tempMarker),
    );
  }
}

class SearchNotifier extends StateNotifier<SearchState> {
  final Ref _ref;
  Timer? _debounceTimer;

  SearchNotifier(this._ref) : super(const SearchState());

  void onQueryChanged(String query) {
    _debounceTimer?.cancel();
    state = state.copyWith(query: query);

    if (query.trim().length < 2) {
      state = state.copyWith(suggestions: [], isLoading: false);
      return;
    }

    state = state.copyWith(isLoading: true);
    _debounceTimer = Timer(const Duration(milliseconds: 100), () async {
      try {
        final useCase = _ref.read(searchLocationUseCaseProvider);
        final results = await useCase(query);
        state = state.copyWith(suggestions: results, isLoading: false);
      } catch (_) {
        state = state.copyWith(suggestions: [], isLoading: false);
      }
    });
  }

  void clearSearch() {
    _debounceTimer?.cancel();
    state = state.copyWith(query: '', suggestions: [], isLoading: false);
  }

  void selectSuggestion(SearchLocation location) {
    state = state.copyWith(
      query: location.shortName,
      suggestions: [],
      tempMarker: location.copyWith(isPinned: false),
    );
  }

  void togglePinMarker(SearchLocation marker) {
    final isPinned = marker.isPinned;
    final updated = marker.copyWith(isPinned: !isPinned);

    if (!isPinned) {
      // Pinning: add to pinnedMarkers and remove from tempMarker if same
      final newPinned = List<SearchLocation>.from(state.pinnedMarkers)
        ..add(updated);
      final newTemp =
          (state.tempMarker?.lat == marker.lat &&
              state.tempMarker?.lon == marker.lon)
          ? null
          : state.tempMarker;
      state = state.copyWith(
        pinnedMarkers: newPinned,
        tempMarker: newTemp,
        clearTempMarker: newTemp == null,
      );
    } else {
      // Unpinning: remove from pinned and set as tempMarker
      final newPinned = state.pinnedMarkers
          .where((m) => !(m.lat == marker.lat && m.lon == marker.lon))
          .toList();
      state = state.copyWith(pinnedMarkers: newPinned, tempMarker: updated);
    }
  }

  void removeMarker(SearchLocation marker) {
    final newPinned = state.pinnedMarkers
        .where((m) => !(m.lat == marker.lat && m.lon == marker.lon))
        .toList();
    final isTemp =
        state.tempMarker?.lat == marker.lat &&
        state.tempMarker?.lon == marker.lon;

    state = state.copyWith(pinnedMarkers: newPinned, clearTempMarker: isTemp);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}

final searchProvider = StateNotifierProvider<SearchNotifier, SearchState>((
  ref,
) {
  return SearchNotifier(ref);
});
