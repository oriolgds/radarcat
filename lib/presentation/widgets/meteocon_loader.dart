import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../core/services/meteocons_cache_service.dart';
import '../../core/utils/weather_symbol_helper.dart';
import 'apple_weather_icon.dart';

/// Liquid crystal loading-state icon: a single animated Meteocons v3.0 glyph
/// presented inside a sculpted glass capsule with specular rim lighting and a
/// subtle charging pulse ring.
///
/// Design fixes vs. the previous version:
/// - **No entry flicker**: the slug is chosen once in `initState` and held for
///   the widget's lifetime. The Lottie animation fades in smoothly when bytes
///   arrive instead of popping in and swapping the icon.
/// - **No random-per-entry switching**: the same slug is stable across the
///   session, so entering the prediction screen always shows the same crystal.
/// - **Apple Liquid Crystal UI**: glass capsule backdrop (`0x30182438`),
///   specular top/left rim gradient, subtle chromatic aberration hint via
///   border glow, and an organic breathing pulse ring around the icon.
class MeteoconLoader extends StatefulWidget {
  final double size;

  const MeteoconLoader({super.key, this.size = 96});

  /// Last slug chosen (test introspection).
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

class _MeteoconLoaderState extends State<MeteoconLoader>
    with SingleTickerProviderStateMixin {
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

  late final String _slug;
  Uint8List? _lottieBytes;
  bool _lottieReady = false;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _slug = _pickExclusive();
    _lottieBytes = MeteoconsCacheService.instance.getCachedSync(_slug);
    _lottieReady = _lottieBytes != null;
    if (_lottieBytes == null) {
      final target = _slug;
      MeteoconsCacheService.instance.loadLottie(target).then((bytes) {
        if (!mounted) return;
        setState(() {
          _lottieBytes = bytes;
          _lottieReady = true;
        });
      });
    }

    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    final reduced =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
            .disableAnimations;
    if (!reduced) _pulse.repeat(reverse: true);
  }

  /// Picks a slug via exclusive rotation: no icon repeats until the whole pool
  /// has been shown, and never twice in a row across a cycle boundary. The
  /// chosen slug is held for the widget's lifetime — no per-entry randomness,
  /// so entering the screen always shows the same crystal.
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
        candidates.isEmpty ? _pool.first.$1 : candidates[0];
    _prevSlug = _lastSlug;
    _lastSlug = slug;
    _shownThisCycle.add(slug);
    return slug;
  }

  AppleWeatherType get _fallbackType =>
      _pool.firstWhere((e) => e.$1 == _slug, orElse: () => _pool.first).$2;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bytes = _lottieBytes;

    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // ─── Outer glass capsule ────────────────────────────────────────
            Container(
              width: widget.size,
              height: widget.size,
              decoration: ShapeDecoration(
                shape: const CircleBorder(),
                color: const Color(0x30182438),
                shadows: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.30),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
            ),

            // ─── Specular rim: top / left brilliant highlight ───────────────
            Container(
              width: widget.size,
              height: widget.size,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0x4DFFFFFF),
                    Color(0x1AFFFFFF),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.35, 0.7],
                ),
              ),
            ),

            // ─── Bottom / right ambient occlusion falloff ───────────────────
            Container(
              width: widget.size,
              height: widget.size,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.bottomRight,
                  end: Alignment.topLeft,
                  colors: [
                    Color(0x33000000),
                    Color(0x0D000000),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.45, 0.8],
                ),
              ),
            ),

            // ─── Breathing charging pulse ring behind the icon ──────────────
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) {
                final pulseAlpha =
                    (0.18 + 0.12 * _pulse.value).clamp(0.0, 1.0);
                final pulseSize = widget.size * (1.0 + 0.08 * _pulse.value);
                return Opacity(
                  opacity: pulseAlpha,
                  child: Container(
                    width: pulseSize,
                    height: pulseSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                  ),
                );
              },
            ),

            // ─── The Meteocon icon: vector fallback → smooth Lottie fade-in ─
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: bytes != null && _lottieReady
                  ? Lottie.memory(
                      bytes,
                      key: const ValueKey('meteocon-loader-lottie'),
                      width: widget.size * 0.62,
                      height: widget.size * 0.62,
                      fit: BoxFit.contain,
                      repeat: true,
                      animate: !reducedMotion,
                      errorBuilder: (context, error, stackTrace) =>
                          _fallback(),
                    )
                  : _fallback(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallback() {
    return CustomPaint(
      size: Size(widget.size * 0.62, widget.size * 0.62),
      painter: AppleWeatherIconPainter(type: _fallbackType),
    );
  }
}
