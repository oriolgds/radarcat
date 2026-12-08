import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:lottie/lottie.dart';

import '../../core/services/meteocons_cache_service.dart';
import '../../core/utils/weather_symbol_helper.dart';

/// Animated weather icon powered by Meteocons v3.0 Lottie animations loaded from CDN and cached,
/// with instant multi-layer vector fallback (`AppleWeatherIconPainter`) while loading or offline.
class AppleWeatherIcon extends StatefulWidget {
  final dynamic code;
  final bool? isNight;
  final double size;

  /// Whether the Lottie animation loops forever. Dense lists (hourly rows,
  /// map markers) should pass `false` — each looping ticker keeps a per-frame
  /// animation tick alive, and dozens of them stalled the forecast screen
  /// (plan §4.2). One-shot icons play once and rest on their final frame.
  final bool loop;

  const AppleWeatherIcon({
    super.key,
    required this.code,
    this.isNight,
    this.size = 24.0,
    this.loop = true,
  });

  @override
  State<AppleWeatherIcon> createState() => _AppleWeatherIconState();
}

class _AppleWeatherIconState extends State<AppleWeatherIcon> {
  late String _slug;
  Uint8List? _lottieBytes;

  @override
  void initState() {
    super.initState();
    _resolveAndLoad();
  }

  @override
  void didUpdateWidget(covariant AppleWeatherIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSlug = WeatherSymbolHelper.getMeteoconSlug(
      widget.code,
      forceNight: widget.isNight,
    );
    if (nextSlug != _slug) {
      _resolveAndLoad();
    }
  }

  void _resolveAndLoad() {
    _slug = WeatherSymbolHelper.getMeteoconSlug(
      widget.code,
      forceNight: widget.isNight,
    );
    _lottieBytes = MeteoconsCacheService.instance.getCachedSync(_slug);
    if (_lottieBytes == null) {
      final targetSlug = _slug;
      MeteoconsCacheService.instance.loadLottie(targetSlug).then((bytes) {
        if (!mounted || targetSlug != _slug || bytes == null) return;
        setState(() {
          _lottieBytes = bytes;
        });
      });
    }
  }

  Widget _buildFallbackPainter() {
    return CustomPaint(
      size: Size(widget.size, widget.size),
      painter: AppleWeatherIconPainter(
        type: WeatherSymbolHelper.resolveWeatherType(
          widget.code,
          forceNight: widget.isNight,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isReducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bytes = _lottieBytes;

    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: bytes != null
            ? Lottie.memory(
                bytes,
                key: ValueKey('meteocon_$_slug'),
                width: widget.size,
                height: widget.size,
                fit: BoxFit.contain,
                repeat: widget.loop,
                animate: !isReducedMotion,
                errorBuilder: (context, error, stackTrace) =>
                    _buildFallbackPainter(),
              )
            : _buildFallbackPainter(),
      ),
    );
  }
}

/// CustomPainter rendering multi-layer volumetric Apple Weather iconography.
class AppleWeatherIconPainter extends CustomPainter {
  final AppleWeatherType type;

  const AppleWeatherIconPainter({required this.type});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    switch (type) {
      case AppleWeatherType.sunny:
        _drawSun(canvas, Offset(w * 0.50, h * 0.50), w * 0.24, drawRays: true);
        break;

      case AppleWeatherType.partlyCloudy:
        // 1. Sun peeks out from top-left behind the cloud WITHOUT rays
        _drawSun(canvas, Offset(w * 0.36, h * 0.35), w * 0.22, drawRays: false);
        // 2. Volumetric pearlescent cloud in foreground with soft drop shadow
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.08, h * 0.32, w * 0.86, h * 0.58),
        );
        break;

      case AppleWeatherType.cloudy:
        // Background cooler slate cloud
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.22, h * 0.18, w * 0.72, h * 0.50),
          topColor: const Color(0xFFCBD5E1),
          bottomColor: const Color(0xFF94A3B8),
          drawShadow: false,
        );
        // Foreground pearlescent cloud
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.06, h * 0.34, w * 0.86, h * 0.58),
        );
        break;

      case AppleWeatherType.rainy:
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.56),
          topColor: const Color(0xFFF1F5F9),
          bottomColor: const Color(0xFFBACAD6),
        );
        _drawRainDrops(canvas, size, count: 3, color: const Color(0xFF5AC8FA));
        break;

      case AppleWeatherType.heavyRain:
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.56),
          topColor: const Color(0xFFCBD5E1),
          bottomColor: const Color(0xFF64748B),
        );
        _drawRainDrops(canvas, size, count: 4, color: const Color(0xFF007AFF));
        break;

      case AppleWeatherType.thunderstorm:
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.56),
          topColor: const Color(0xFF94A3B8),
          bottomColor: const Color(0xFF475569),
        );
        _drawLightning(canvas, size);
        _drawRainDrops(canvas, size, count: 2, color: const Color(0xFF5AC8FA));
        break;

      case AppleWeatherType.snowy:
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.56),
          topColor: const Color(0xFFFFFFFF),
          bottomColor: const Color(0xFFE2E8F0),
        );
        _drawSnowflakes(canvas, size);
        break;

      case AppleWeatherType.foggy:
        _drawFog(canvas, size);
        break;

      case AppleWeatherType.nightClear:
        _drawMoon(canvas, Offset(w * 0.50, h * 0.50), w * 0.32);
        break;

      case AppleWeatherType.nightPartlyCloudy:
        _drawMoon(canvas, Offset(w * 0.35, h * 0.34), w * 0.22);
        _drawCloud(
          canvas,
          Rect.fromLTWH(w * 0.08, h * 0.32, w * 0.86, h * 0.58),
          topColor: const Color(0xFFE2E8F0),
          bottomColor: const Color(0xFFBACAD6),
        );
        break;
    }
  }

  // ─── 1. Solar Sphere with Warm Gradient & 8 Rounded Rays ─────────────────────

  void _drawSun(
    Canvas canvas,
    Offset center,
    double radius, {
    required bool drawRays,
  }) {
    // Atmospheric solar halo
    final glowPaint = Paint()
      ..color = const Color(0xFFFFB800).withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.55);
    canvas.drawCircle(center, radius * 1.25, glowPaint);

    // 8 Clean rounded radial rays (only for clear sun)
    if (drawRays) {
      final rayPaint = Paint()
        ..color = const Color(0xFFFF9D00)
        ..strokeWidth = radius * 0.28
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final innerR = radius * 1.28;
      final outerR = radius * 1.68;
      for (int i = 0; i < 8; i++) {
        final angle = i * math.pi / 4;
        final cosA = math.cos(angle);
        final sinA = math.sin(angle);
        canvas.drawLine(
          Offset(center.dx + innerR * cosA, center.dy + innerR * sinA),
          Offset(center.dx + outerR * cosA, center.dy + outerR * sinA),
          rayPaint,
        );
      }
    }

    // Solar sphere with authentic Apple warm gradient (#FFE620 to #FF9500)
    final sunPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.35, -0.35),
        colors: [Color(0xFFFFEE55), Color(0xFFFFB800), Color(0xFFFF7A00)],
        stops: [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, sunPaint);
  }

  // ─── 2. Volumetric Pearlescent Apple Cloud ───────────────────────────────────

  void _drawCloud(
    Canvas canvas,
    Rect rect, {
    Color topColor = const Color(0xFFFFFFFF),
    Color bottomColor = const Color(0xFFD6E6F5),
    bool drawShadow = true,
  }) {
    final w = rect.width;
    final h = rect.height;
    final l = rect.left;
    final t = rect.top;

    // Geometric composite cloud outline
    final p1 = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(l + w * 0.05, t + h * 0.45, w * 0.90, h * 0.50),
          Radius.circular(h * 0.25),
        ),
      );
    final p2 = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(l + w * 0.28, t + h * 0.56),
          radius: h * 0.32,
        ),
      );
    final p3 = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(l + w * 0.54, t + h * 0.40),
          radius: h * 0.40,
        ),
      );
    final p4 = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(l + w * 0.76, t + h * 0.58),
          radius: h * 0.28,
        ),
      );

    final cloudPath = Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.union, p1, p2),
      Path.combine(PathOperation.union, p3, p4),
    );

    // Soft ambient drop shadow underneath
    if (drawShadow) {
      final shadowPaint = Paint()
        ..color = const Color(0xFF0A1828).withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.12);
      canvas.drawPath(cloudPath.shift(Offset(0, h * 0.08)), shadowPaint);
    }

    // Volumetric gradient fill
    final cloudPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(rect);
    canvas.drawPath(cloudPath, cloudPaint);

    // Top specular rim highlight
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.04)
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.85),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.45],
      ).createShader(rect);
    canvas.drawPath(cloudPath, rimPaint);
  }

  // ─── 3. Luminous Crescent Moon ──────────────────────────────────────────────

  void _drawMoon(Canvas canvas, Offset center, double radius) {
    // Lunar atmospheric glow
    final glowPaint = Paint()
      ..color = const Color(0xFF818CF8).withValues(alpha: 0.30)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.50);
    canvas.drawCircle(center, radius * 1.15, glowPaint);

    // Crescent moon path
    final outer = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    final inner = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(center.dx + radius * 0.52, center.dy - radius * 0.14),
          radius: radius * 0.88,
        ),
      );
    final crescent = Path.combine(PathOperation.difference, outer, inner);

    final moonPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: const [Color(0xFFF8FAFC), Color(0xFFA5B4FC)],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawPath(crescent, moonPaint);
  }

  // ─── 4. Rain Streaks ────────────────────────────────────────────────────────

  void _drawRainDrops(
    Canvas canvas,
    Size size, {
    int count = 3,
    Color color = const Color(0xFF5AC8FA),
  }) {
    final dropPaint = Paint()
      ..color = color
      ..strokeWidth = size.width * 0.065
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final dropLength = size.height * 0.16;
    final dx = math.sin(18 * math.pi / 180) * dropLength;
    final dy = math.cos(18 * math.pi / 180) * dropLength;

    final xOffsets = count == 4 ? [0.24, 0.42, 0.60, 0.78] : [0.30, 0.52, 0.74];
    for (int i = 0; i < xOffsets.length; i++) {
      final startX = size.width * xOffsets[i];
      final startY = size.height * (0.75 + (i % 2 == 1 ? 0.04 : 0.0));
      canvas.drawLine(
        Offset(startX, startY),
        Offset(startX - dx, startY + dy),
        dropPaint,
      );
    }
  }

  // ─── 5. Electric Lightning Bolt ─────────────────────────────────────────────

  void _drawLightning(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path();
    path.moveTo(w * 0.52, h * 0.50);
    path.lineTo(w * 0.42, h * 0.72);
    path.lineTo(w * 0.52, h * 0.72);
    path.lineTo(w * 0.45, h * 0.96);
    path.lineTo(w * 0.62, h * 0.67);
    path.lineTo(w * 0.52, h * 0.67);
    path.close();

    // Vibrant electric glow
    final glowPaint = Paint()
      ..color = const Color(0xFFFFCC00).withValues(alpha: 0.50)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.08);
    canvas.drawPath(path, glowPaint);

    final boltPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF380), Color(0xFFFFCC00), Color(0xFFFF9500)],
      ).createShader(Rect.fromLTWH(w * 0.40, h * 0.50, w * 0.25, h * 0.48));
    canvas.drawPath(path, boltPaint);
  }

  // ─── 6. Snow Crystals ───────────────────────────────────────────────────────

  void _drawSnowflakes(Canvas canvas, Size size) {
    final flakePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.90)
      ..style = PaintingStyle.fill;
    final radius = size.width * 0.045;
    canvas.drawCircle(
      Offset(size.width * 0.32, size.height * 0.82),
      radius,
      flakePaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.52, size.height * 0.88),
      radius * 1.1,
      flakePaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.72, size.height * 0.82),
      radius,
      flakePaint,
    );
  }

  // ─── 7. Fog Mist Bars ───────────────────────────────────────────────────────

  void _drawFog(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final barHeight = h * 0.12;
    final radius = Radius.circular(barHeight / 2);

    final bars = [
      (Rect.fromLTWH(w * 0.10, h * 0.32, w * 0.80, barHeight), 0.75),
      (Rect.fromLTWH(w * 0.05, h * 0.50, w * 0.90, barHeight), 0.90),
      (Rect.fromLTWH(w * 0.15, h * 0.68, w * 0.70, barHeight), 0.70),
    ];
    for (final (rect, alpha) in bars) {
      final barPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: alpha * 0.60),
            const Color(0xFFCBD5E1).withValues(alpha: alpha),
            Colors.white.withValues(alpha: alpha * 0.60),
          ],
        ).createShader(rect);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), barPaint);
    }
  }

  @override
  bool shouldRepaint(covariant AppleWeatherIconPainter oldDelegate) {
    return oldDelegate.type != type;
  }
}
