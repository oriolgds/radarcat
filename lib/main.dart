import 'dart:io' show Platform;
import 'dart:ui';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'core/services/rain_alert/rain_alert_bootstrap.dart';
import 'core/theme/app_glass_theme.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/cache/tile_cache_manager.dart';
import 'presentation/providers/rain_live_update_providers.dart';
import 'presentation/screens/radar_screen.dart';
import 'presentation/widgets/rain_live_overlay.dart' show rainLiveNavigatorKey;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  // Set immersive dark UI overlay style; true edge-to-edge so crystal
  // surfaces extend beneath the status and navigation bars.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Unlock maximum display refresh rate on Android (90Hz / 120Hz / 144Hz)
  if (!kIsWeb && Platform.isAndroid) {
    try {
      await FlutterDisplayMode.setHighRefreshRate();
    } catch (_) {}
  }

  // Pre-warm Liquid Glass shader pipeline; the performance monitor helps
  // catch glass-related jank during development.
  try {
    await LiquidGlassWidgets.initialize(enablePerformanceMonitor: kDebugMode);
  } catch (_) {}

  // Prune expired tile cache in the background on startup
  TileCacheManager.instance.pruneOldCache().ignore();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Rain alert engine (Alerta de Pluja): schedules the WorkManager daily
  // gate when the experiment is enabled. Fire-and-forget — a failure here
  // must never block app startup.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    try {
      await bootstrapRainAlert();
    } catch (e, st) {
      FirebaseCrashlytics.instance.recordError(e, st, fatal: false);
    }
  }

  // In-app Live Update overlay takes the state when the app is foregrounded
  // (LIVE_UPDATE_PLAN.md §1.2); background checks keep using the system
  // notification. Must run before the first gate can present a state.
  registerRainLiveInAppHandler();

  FlutterError.onError = (errorDetails) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
  };
  // Pass all uncaught asynchronous errors that aren't handled by the Flutter framework to Crashlytics
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  runApp(
    LiquidGlassWidgets.wrap(
      adaptiveQuality: false,
      respectSystemAccessibility: true,
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: AppGlassTheme.themeData(),
      child: const ProviderScope(child: RadarCatApp()),
    ),
  );
}

class RadarCatApp extends StatelessWidget {
  const RadarCatApp({super.key});

  static final _scrollBehavior = MaterialScrollBehavior().copyWith(
    scrollbars: false,
    physics: const BouncingScrollPhysics(
      decelerationRate: ScrollDecelerationRate.fast,
    ),
    overscroll: false,
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RadarCAT',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      navigatorKey: rainLiveNavigatorKey,
      scrollBehavior: _scrollBehavior,
      home: const RadarScreen(),
    );
  }
}
