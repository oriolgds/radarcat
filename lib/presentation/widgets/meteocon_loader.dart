import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../core/services/meteocons_cache_service.dart';
import '../../core/utils/weather_symbol_helper.dart';
import 'apple_weather_icon.dart';

/// Loading-state icon: a random animated Meteocons v3.0 glyph.
///
/// The picker rotates through the pool exclusively: every load shows a
/// different icon, the whole pool is exhausted before any icon repeats, and
/// the same icon never appears twice in a row across a cycle boundary. Falls
/// back to the static multi-layer vector while the Lottie bytes download
/// (or offline), so the loader is never blank.
class MeteoconLoader extends StatefulWidget {
  final double size;

  const MeteoconLoader({super.key, this.size = 96});

  /// Last slug chosen by the exclusive rotation (test introspection).
  @visibleForTesting
  static String? get debugLastSlug => _MeteoconLoaderState._lastSlug;

  /// Clears the session-wide rotation state (test isolation).
  @visibleForTesting
  static void debugResetRotation() {
    _MeteoconLoaderState._shownThisCycle.clear();
    _MeteoconLoaderState._lastSlug = null;
    _MeteoconLoaderState._prevSlug = null;
  }

  @override
  State<MeteoconLoader> createState() => _MeteoconLoaderState();
}

class _MeteoconLoaderState extends State<MeteoconLoader> {
  /// (slug, static-vector fallback type) pool of verified Meteocons
  /// v3.0.0-next.10 slugs.
  static const _pool = <(String, AppleWeatherType)>[
    ('clear-day', AppleWeatherType.sunny),
    ('clear-night', AppleWeatherType.nightClear),
    ('partly-cloudy-day', AppleWeatherType.partlyCloudy),
    ('partly-cloudy-night', AppleWeatherType.nightPartlyCloudy),
    ('overcast-day', AppleWeatherType.cloudy),
    ('cloudy', AppleWeatherType.cloudy),
    ('partly-cloudy-day-drizzle', AppleWeatherType.rainy),
    ('partly-cloudy-day-rain', AppleWeatherType.rainy),
    ('rain', AppleWeatherType.rainy),
    ('drizzle', AppleWeatherType.rainy),
    ('extreme-day-rain', AppleWeatherType.heavyRain),
    ('extreme-rain', AppleWeatherType.heavyRain),
    ('thunderstorms-day', AppleWeatherType.thunderstorm),
    ('thunderstorms-day-rain', AppleWeatherType.thunderstorm),
    ('partly-cloudy-day-snow', AppleWeatherType.snowy),
    ('extreme-snow', AppleWeatherType.snowy),
    ('fog-day', AppleWeatherType.foggy),
    ('mist', AppleWeatherType.foggy),
  ];

  /// Session-wide exclusive rotation state, shared by every instance.
  static final Set<String> _shownThisCycle = {};
  static String? _lastSlug;
  static String? _prevSlug;

  late String _slug;
  Uint8List? _lottieBytes;

  @override
  void initState() {
    super.initState();
    _slug = _pickExclusive();
    _lottieBytes = MeteoconsCacheService.instance.getCachedSync(_slug);
    if (_lottieBytes == null) {
      final target = _slug;
      MeteoconsCacheService.instance.loadLottie(target).then((bytes) {
        if (mounted && bytes != null) {
          setState(() => _lottieBytes = bytes);
        }
      });
    }
  }

  /// Picks a random slug that has not been shown in the current exclusive
  /// cycle: an icon never repeats until every other icon has been shown,
  /// and never twice in a row (the last two shown carry over the cycle
  /// boundary so the rotation never doubles back on itself).
  String _pickExclusive() {
    if (_shownThisCycle.length >= _pool.length) {
      _shownThisCycle
        ..clear()
        ..addAll({?_lastSlug, ?_prevSlug});
    }
    final candidates = _pool
        .map((e) => e.$1)
        .where((s) => !_shownThisCycle.contains(s) && s != _lastSlug)
        .toList();
    final slug =
        candidates[math.Random().nextInt(candidates.length)];
    _prevSlug = _lastSlug;
    _lastSlug = slug;
    _shownThisCycle.add(slug);
    return slug;
  }

  AppleWeatherType get _fallbackType =>
      _pool.firstWhere((e) => e.$1 == _slug, orElse: () => _pool.first).$2;

  @override
  Widget build(BuildContext context) {
    final reducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bytes = _lottieBytes;

    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: bytes != null
            ? Lottie.memory(
                bytes,
                key: ValueKey('meteocon-loader-$_slug'),
                width: widget.size,
                height: widget.size,
                fit: BoxFit.contain,
                repeat: true,
                animate: !reducedMotion,
                errorBuilder: (context, error, stackTrace) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() {
    return CustomPaint(
      size: Size(widget.size, widget.size),
      painter: AppleWeatherIconPainter(type: _fallbackType),
    );
  }
}
