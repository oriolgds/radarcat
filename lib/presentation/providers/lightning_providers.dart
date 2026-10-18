import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/datasources/meteocat_lightning_datasource.dart';
import '../../domain/entities/xdde_lightning.dart';

/// Provider for Meteocat lightning remote data source.
final lightningDataSourceProvider =
    Provider<MeteocatLightningRemoteDataSource>((ref) {
  return MeteocatLightningRemoteDataSource();
});

/// Auto-refreshing provider for real-time XDDE lightning strikes.
/// Polls fresh strikes every 60 seconds while watched.
final realtimeLightningProvider =
    StreamProvider.autoDispose<List<XddeLightningStrike>>((ref) async* {
  final ds = ref.watch(lightningDataSourceProvider);

  // Yield initial observations immediately
  yield await ds.fetchRealtimeStrikes();

  // Periodic refresh every 60s while active
  final periodicStream = Stream.periodic(const Duration(seconds: 60));
  await for (final _ in periodicStream) {
    yield await ds.fetchRealtimeStrikes(forceRefresh: true);
  }
});
