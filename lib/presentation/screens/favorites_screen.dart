import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
// latlong2 also exports a `Path`; alias the UI one for the radar painters.
import 'dart:ui' as ui show Path;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_glass_theme.dart';
import '../../data/datasources/database/app_database.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/search_providers.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/glass_feedback.dart';

/// Motion gate shared by every new loop/entrance on this screen: honor the
/// OS reduced-motion setting, and stay static under the test binding so
/// `pumpAndSettle` remains deterministic.
bool get _motionAllowed =>
    !WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
        .disableAnimations &&
    !WidgetsBinding.instance.runtimeType.toString().contains('Test');

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  final Map<int, Future<PrecipPointResult?>> _precipFutures = {};
  final Set<int> _entranceShownIds = {};
  bool _isLocating = false;
  int _gpsPulse = 0;

  Future<PrecipPointResult?> _getPrecipForFavorite(FavoriteLocation fav) {
    if (!_precipFutures.containsKey(fav.id)) {
      final useCase = ref.read(calculatePrecipitationUseCaseProvider);
      _precipFutures[fav.id] = useCase
          .execute(LatLng(fav.latitude, fav.longitude))
          .then<PrecipPointResult?>((res) => res)
          .catchError((_) => null);
    }
    return _precipFutures[fav.id]!;
  }

  void _showToast(
    String msg, {
    GlassToastVariant variant = GlassToastVariant.info,
  }) {
    if (!mounted) return;
    GlassToast.show(context, message: msg, variant: variant);
  }

  Future<void> _addCurrentLocationAsFavorite() async {
    if (_isLocating) return;
    setState(() => _isLocating = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showToast(
          'El servei de localització (GPS) està desactivat.',
          variant: GlassToastVariant.warning,
        );
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showToast(
            "Permís d'ubicació denegat.",
            variant: GlassToastVariant.warning,
          );
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showToast(
          "El permís d'ubicació està blocat als ajustos del dispositiu.",
          variant: GlassToastVariant.warning,
        );
        return;
      }

      ref.invalidate(locationPermissionProvider);

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }

      if (pos == null) {
        _showToast(
          "No s'ha pogut obtenir la posició GPS.",
          variant: GlassToastVariant.error,
        );
        return;
      }

      // Reverse geocode to get the actual city/municipality name in Catalonia
      final searchUseCase = ref.read(searchLocationUseCaseProvider);
      final resolved = await searchUseCase.reverseGeocode(
        pos.latitude,
        pos.longitude,
      );

      final controller = ref.read(favoritesControllerProvider);
      await controller.addFavorite(
        name: resolved.name,
        displayName: resolved.displayName,
        latitude: pos.latitude,
        longitude: pos.longitude,
      );

      // Favorite add (plan §5): medium impact, with the success pattern
      // spoken by the success toast that follows.
      AppGlassTheme.hapticImpact();
      if (mounted) setState(() => _gpsPulse++);
      _showToast('Afegit "${resolved.name}" als preferits',
          variant: GlassToastVariant.success);
    } catch (_) {
      _showToast(
        "Error en obtenir la ubicació actual.",
        variant: GlassToastVariant.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _showEditNoteDialog(FavoriteLocation fav) {
    final controller = ref.read(favoritesControllerProvider);

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Editar nota',
      barrierColor: Colors.black54,
      transitionDuration: _motionAllowed
          ? const Duration(milliseconds: 320)
          : Duration.zero,
      pageBuilder: (dialogCtx, animation, secondaryAnimation) =>
          _EditNoteDialog(favorite: fav, controller: controller),
      transitionBuilder: (dialogCtx, animation, secondaryAnimation, child) {
        final scale = Tween<double>(begin: 0.92, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: AppGlassTheme.spring),
        );
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: ScaleTransition(scale: scale, child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final controller = ref.read(favoritesControllerProvider);
    final isWide = MediaQuery.of(context).size.width >= 720;

    return Scaffold(
      backgroundColor: const Color(0xFF0E1520),
      body: Stack(
        children: [
          // Static radar-scope underlayer: range rings + topographic
          // contours, painted once (zero per-frame cost).
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _ScopeBackdropPainter()),
              ),
            ),
          ),
          // Slow crystal sweep beam across the scope (12 s / revolution),
          // isolated so it never repaints the content layered above it.
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(child: _SweepBackdrop()),
            ),
          ),
          // Background soft ambient GPU radial gradients (No blur overhead)
          Positioned(
            top: -80,
            right: -80,
            child: IgnorePointer(
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF007AFF).withValues(alpha: 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            left: -60,
            child: IgnorePointer(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFF5A623).withValues(alpha: 0.10),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Main Scrollable Content
          SafeArea(
            child: Column(
              children: [
                // 1. Cupertino Frosted Glass Navigation Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: CupertinoGlassContainer(
                    height: 58,
                    borderRadius: 18,
                    blurSigma: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    backgroundColor: const Color(0x60162232),
                    borderColor: Colors.white.withValues(alpha: 0.18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Back Button
                        BouncyPressable(
                          scaleDown: 0.92,
                          onTap: () => Navigator.of(context).pop(),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.08),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                                width: 0.8,
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                CupertinoIcons.chevron_back,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),

                        // Title
                        const Text(
                          'Municipis favorits',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),

                        // Add Current GPS Location Button
                        _SuccessRingPulse(
                          trigger: _gpsPulse,
                          child: AnimatedOpacity(
                            duration: AppGlassTheme.durMicro,
                            opacity: _isLocating ? 0.55 : 1.0,
                            child: BouncyPressable(
                              scaleDown: 0.92,
                              onTap: _isLocating
                                  ? null
                                  : _addCurrentLocationAsFavorite,
                              child: AnimatedContainer(
                                duration: AppGlassTheme.durMicro,
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0x55007AFF),
                                      Color(0x220051B3),
                                    ],
                                  ),
                                  border: Border.all(
                                    color: const Color(0x9960A5FA),
                                    width: 0.8,
                                  ),
                                  boxShadow: _isLocating
                                      ? const []
                                      : [
                                          BoxShadow(
                                            color: const Color(0xFF007AFF)
                                                .withValues(alpha: 0.35),
                                            blurRadius: 10,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                ),
                                child: Center(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    child: _isLocating
                                        ? const LiquidProgressRing(
                                            key: ValueKey('gps-locating'),
                                            size: 16,
                                            strokeWidth: 2,
                                            color: Color(0xFF60A5FA),
                                          )
                                        : const Icon(
                                            key: ValueKey('gps-idle'),
                                            CupertinoIcons.location_fill,
                                            color: Color(0xFF60A5FA),
                                            size: 18,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 2. Favorites List or Empty State
                Expanded(
                  child: favoritesAsync.when(
                    data: (favorites) {
                      if (favorites.isEmpty) {
                        return _buildEmptyState();
                      }

                      // Responsive Grid for Landscape / Wide screens vs Single Column List
                      return Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isWide ? 960 : 680,
                          ),
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  2,
                                  16,
                                  6,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      CupertinoIcons.hand_draw,
                                      size: 13,
                                      color: Colors.white.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Llisca per editar o eliminar',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.40,
                                        ),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: -0.1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: isWide
                                    ? GridView.builder(
                                        physics: const BouncingScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          4,
                                          16,
                                          24,
                                        ),
                                        gridDelegate:
                                            const SliverGridDelegateWithMaxCrossAxisExtent(
                                              maxCrossAxisExtent: 460,
                                              mainAxisExtent: 240,
                                              crossAxisSpacing: 12,
                                              mainAxisSpacing: 12,
                                            ),
                                        itemCount: favorites.length,
                                        itemBuilder: (context, index) {
                                          final fav = favorites[index];
                                          return _buildFavoriteCard(
                                            context,
                                            fav,
                                            controller,
                                            index,
                                          );
                                        },
                                      )
                                    : ListView.separated(
                                        physics: const BouncingScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          4,
                                          16,
                                          24,
                                        ),
                                        itemCount: favorites.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(height: 12),
                                        itemBuilder: (context, index) {
                                          final fav = favorites[index];
                                          return _buildFavoriteCard(
                                            context,
                                            fav,
                                            controller,
                                            index,
                                          );
                                        },
                                      ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    loading: () => const Center(
                      child: _FavoritesSkeleton(),
                    ),
                    error: (e, _) => Center(
                      child: _GlassErrorCard(
                        title: "No s'han pogut carregar els preferits",
                        detail: '$e',
                        onRetry: () async {
                          ref.invalidate(favoritesStreamProvider);
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: CupertinoGlassContainer(
          width: min(MediaQuery.of(context).size.width * 0.9, 440.0),
          borderRadius: 24,
          blurSigma: 0,
          backgroundColor: const Color(0x60182436),
          borderColor: Colors.white.withValues(alpha: 0.16),
          padding: const EdgeInsets.symmetric(
            horizontal: 26,
            vertical: 32,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Staggered entrance (60 ms steps); the crystal radar lens
              // sweeps inside its own RepaintBoundary.
              _StaggeredEntrance(
                index: 0,
                stepMs: 60,
                child: const RepaintBoundary(child: _RadarLens()),
              ),
              const SizedBox(height: 22),
              _StaggeredEntrance(
                index: 1,
                stepMs: 60,
                child: const Text(
                  'Sense municipis favorits',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _StaggeredEntrance(
                index: 2,
                stepMs: 60,
                child: const Text(
                  'Afegeix municipis des del cercador o desa la teva posició actual per seguir la pluja en directe.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _StaggeredEntrance(
                index: 3,
                stepMs: 60,
                child: BouncyPressable(
                  scaleDown: 0.94,
                  onTap: _isLocating ? null : _addCurrentLocationAsFavorite,
                  child: AnimatedContainer(
                    duration: AppGlassTheme.durMicro,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF0A84FF),
                          Color(0xFF0060DF),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: _isLocating
                          ? const []
                          : [
                              BoxShadow(
                                color: const Color(0xFF007AFF)
                                    .withValues(alpha: 0.45),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                              BoxShadow(
                                color: const Color(0xFF00C7FF)
                                    .withValues(alpha: 0.18),
                                blurRadius: 30,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: Stack(
                      children: [
                        FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: _isLocating
                                ? const LiquidProgressRing(
                                    key: ValueKey('cta-locating'),
                                    size: 16,
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  )
                                : const Icon(
                                    key: ValueKey('cta-idle'),
                                    CupertinoIcons.location_fill,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                          ),
                          const SizedBox(width: 8),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: Text(
                              _isLocating
                                  ? 'Obtenint ubicació...'
                                  : 'Afegir la meva ubicació',
                              key: ValueKey(_isLocating),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                        ),
                        const Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: SpecularBorderPainter(
                                borderRadius: 16,
                                borderWidth: 1,
                                gradient: kAppleCardBorderGradient,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFavoriteCard(
    BuildContext context,
    FavoriteLocation fav,
    FavoritesController controller,
    int index,
  ) {
    final animateEntrance = !_entranceShownIds.contains(fav.id);
    _entranceShownIds.add(fav.id);

    return _StaggeredEntrance(
      index: index,
      enabled: animateEntrance,
      child: _FavoriteItemCard(
        favorite: fav,
        precipFuture: _getPrecipForFavorite(fav),
        onTap: () {
          // Navigate back to map, centering on point and opening precip sheet
          Navigator.of(context).pop(fav);
        },
        onEditNote: () => _showEditNoteDialog(fav),
        onDelete: () async {
          // Forget the entrance so the undo restore fades back in.
          if (mounted) setState(() => _entranceShownIds.remove(fav.id));
          await controller.removeFavorite(fav.id);
          if (context.mounted) {
            GlassToast.show(
              context,
              message: 'Punt "${fav.name}" eliminat',
              variant: GlassToastVariant.info,
              icon: CupertinoIcons.trash_fill,
              actionLabel: 'Desfés',
              onAction: () {
                controller.addFavorite(
                  name: fav.name,
                  displayName: fav.displayName,
                  latitude: fav.latitude,
                  longitude: fav.longitude,
                  note: fav.note,
                );
              },
            );
          }
        },
      ),
    );
  }
}

class _EditNoteDialog extends StatefulWidget {
  final FavoriteLocation favorite;
  final FavoritesController controller;

  const _EditNoteDialog({required this.favorite, required this.controller});

  @override
  State<_EditNoteDialog> createState() => _EditNoteDialogState();
}

class _EditNoteDialogState extends State<_EditNoteDialog> {
  late final TextEditingController _textCtrl;
  late final FocusNode _focusNode;
  bool _hasFocus = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.favorite.note ?? '');
    _focusNode = FocusNode();
    _hasFocus = _focusNode.hasFocus;
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted && _hasFocus != _focusNode.hasFocus) {
      setState(() => _hasFocus = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await widget.controller.updateFavoriteNote(
        widget.favorite,
        _textCtrl.text.trim().isEmpty ? null : _textCtrl.text.trim(),
      );
      AppGlassTheme.hapticImpact();
    } catch (_) {
      AppGlassTheme.hapticError();
    } finally {
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final fav = widget.favorite;

    return Center(
      child: SingleChildScrollView(
        child: CupertinoGlassContainer(
          width: min(MediaQuery.of(context).size.width * 0.88, 380.0),
          borderRadius: 24.0,
          blurSigma: 28.0,
          backgroundColor: const Color(0x75162232),
          borderColor: Colors.white.withValues(alpha: 0.22),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Material(
            color: Colors.transparent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF60A5FA)
                              .withValues(alpha: 0.5),
                          width: 0.8,
                        ),
                      ),
                      child: const Icon(
                        CupertinoIcons.pencil,
                        size: 18,
                        color: Color(0xFF60A5FA),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Nota per a ${fav.name}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Focus glow: the crystal field answers the caret with the
                // Apple blue rim (plan 4.8 edit-dialog row).
                AnimatedContainer(
                  duration: AppGlassTheme.durMicro,
                  curve: AppGlassTheme.spring,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _hasFocus
                          ? const Color(0x80007AFF)
                          : Colors.white.withValues(alpha: 0.14),
                      width: 0.8,
                    ),
                    boxShadow: _hasFocus
                        ? [
                            BoxShadow(
                              color: const Color(0x80007AFF)
                                  .withValues(alpha: 0.30),
                              blurRadius: 8,
                            ),
                          ]
                        : const [],
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: TextField(
                    controller: _textCtrl,
                    focusNode: _focusNode,
                    autofocus: true,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                    ),
                    maxLines: 3,
                    cursorColor: const Color(0xFF007AFF),
                    decoration: const InputDecoration(
                      hintText: 'Ex: Casa, feina, segona residència...',
                      hintStyle: TextStyle(
                        color: Colors.white38,
                        fontSize: 13.5,
                      ),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    BouncyPressable(
                      scaleDown: 0.94,
                      enabled: !_isSaving,
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: const Text(
                          'Cancel·la',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    BouncyPressable(
                      scaleDown: 0.94,
                      enabled: !_isSaving,
                      onTap: _save,
                      child: AnimatedContainer(
                        duration: AppGlassTheme.durMicro,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF007AFF),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF007AFF)
                                  .withValues(alpha: 0.4),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: SizedBox(
                          height: 18,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: _isSaving
                                ? const LiquidProgressRing(
                                    key: ValueKey('save-busy'),
                                    size: 14,
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  )
                                : const Text(
                                    key: ValueKey('save-idle'),
                                    'Desa',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FavoriteItemCard extends StatefulWidget {
  final FavoriteLocation favorite;
  final Future<PrecipPointResult?> precipFuture;
  final VoidCallback onTap;
  final VoidCallback onEditNote;
  final VoidCallback onDelete;

  const _FavoriteItemCard({
    required this.favorite,
    required this.precipFuture,
    required this.onTap,
    required this.onEditNote,
    required this.onDelete,
  });

  @override
  State<_FavoriteItemCard> createState() => _FavoriteItemCardState();
}

class _FavoriteItemCardState extends State<_FavoriteItemCard> {
  final ValueNotifier<double> _swipeProgress = ValueNotifier<double>(0.0);
  bool _pressed = false;
  bool _deleteFlash = false;
  double _dragDx = 0.0;

  @override
  void dispose() {
    _swipeProgress.dispose();
    super.dispose();
  }

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  void _showContextMenu(BuildContext context) {
    // Haptics are spoken by BouncyPressable's built-in long-press
    // mediumImpact — never double-fire here.
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(
          widget.favorite.name,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        message: Text(
          widget.favorite.displayName,
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.onTap();
            },
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.map_pin_ellipse, size: 18),
                SizedBox(width: 8),
                Text('Centrar al mapa'),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.onEditNote();
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(CupertinoIcons.pencil, size: 18),
                const SizedBox(width: 8),
                Text(
                  widget.favorite.note != null &&
                          widget.favorite.note!.isNotEmpty
                      ? 'Editar nota'
                      : 'Afegir nota',
                ),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.onDelete();
            },
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.trash, size: 18),
                SizedBox(width: 8),
                Text('Eliminar de favorits'),
              ],
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel·la'),
        ),
      ),
    );
  }

  Widget _buildSwipeAction({
    required Alignment alignment,
    required IconData icon,
    required String label,
    required List<Color> gradientColors,
    required Color borderColor,
    required Color iconColor,
  }) {
    final isLeft = alignment == Alignment.centerLeft;
    return Container(
      clipBehavior: Clip.antiAlias,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: isLeft ? Alignment.centerLeft : Alignment.centerRight,
          end: isLeft ? Alignment.centerRight : Alignment.centerLeft,
          colors: gradientColors,
        ),
        border: Border.all(color: borderColor, width: 0.9),
        boxShadow: [
          BoxShadow(
            color: gradientColors.first.withValues(alpha: 0.25),
            blurRadius: 14,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLeft) ...[
            _SwipeActionIcon(
              progress: _swipeProgress,
              icon: icon,
              iconColor: iconColor,
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
                letterSpacing: -0.2,
              ),
            ),
          ] else ...[
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(width: 10),
            _SwipeActionIcon(
              progress: _swipeProgress,
              icon: icon,
              iconColor: iconColor,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fav = widget.favorite;

    return Dismissible(
      key: ValueKey(fav.id),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.28,
        DismissDirection.endToStart: 0.28,
      },
      confirmDismiss: (direction) async {
        // Threshold crossing (the 0.28 reveal) speaks with the selection
        // tick — once per crossing, both directions.
        AppGlassTheme.hapticSelect();
        if (direction == DismissDirection.startToEnd) {
          widget.onEditNote();
          return false;
        }
        // Delete: 120 ms red tint flash so the removal reads as an outcome,
        // not a teleport (plan 4.8 swipe row).
        if (_motionAllowed) {
          setState(() => _deleteFlash = true);
          await Future<void>.delayed(const Duration(milliseconds: 120));
        }
        return true;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          widget.onDelete();
        }
      },
      background: _buildSwipeAction(
        alignment: Alignment.centerLeft,
        icon: CupertinoIcons.pencil,
        label: fav.note != null && fav.note!.isNotEmpty
            ? 'Editar nota'
            : 'Afegir nota',
        gradientColors: [
          const Color(0xFF007AFF).withValues(alpha: 0.50),
          const Color(0xFF007AFF).withValues(alpha: 0.10),
        ],
        borderColor: const Color(0xFF60A5FA).withValues(alpha: 0.40),
        iconColor: const Color(0xFF90CAF9),
      ),
      secondaryBackground: _buildSwipeAction(
        alignment: Alignment.centerRight,
        icon: CupertinoIcons.trash_fill,
        label: 'Eliminar',
        gradientColors: [
          const Color(0xFFFF3B30).withValues(alpha: 0.50),
          const Color(0xFFFF3B30).withValues(alpha: 0.10),
        ],
        borderColor: const Color(0xFFFF6961).withValues(alpha: 0.40),
        iconColor: const Color(0xFFFFB4AB),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final revealWidth = constraints.maxWidth * 0.28;
          return Listener(
            onPointerDown: (_) {
              _dragDx = 0.0;
              _setPressed(true);
            },
            onPointerMove: (event) {
              _dragDx += event.delta.dx;
              final fraction =
                  (_dragDx.abs() / revealWidth).clamp(0.0, 1.0);
              if ((fraction - _swipeProgress.value).abs() > 0.01) {
                _swipeProgress.value = fraction;
              }
            },
            onPointerUp: (_) {
              _swipeProgress.value = 0.0;
              _setPressed(false);
            },
            onPointerCancel: (_) {
              _swipeProgress.value = 0.0;
              _setPressed(false);
            },
            child: BouncyPressable(
              scaleDown: 0.96,
              onTap: widget.onTap,
              onLongPress: () => _showContextMenu(context),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0x32182436),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    // Directional specular top-left highlight sheen
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.10),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Specular rim: directional light replaces the solid
                    // border stroke (AGENTS.md §2.2).
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: const SpecularBorderPainter(
                            borderRadius: 20,
                            borderWidth: 0.9,
                            gradient: kAppleCardBorderGradient,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Crystal monogram gem: the municipality's
                              // initial set in a squircle with a stable
                              // identity hue per name.
                              _MonogramGem(name: fav.name),
                              const SizedBox(width: 14),

                              // Name, details and note pill
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      fav.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      fav.displayName,
                                      style: const TextStyle(
                                        color: Colors.white60,
                                        fontSize: 12.5,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (fav.note != null &&
                                        fav.note!.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      CupertinoCrystalPill(
                                        onTap: widget.onEditNote,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        backgroundColor: Colors.white
                                            .withValues(alpha: 0.08),
                                        borderColor: Colors.white
                                            .withValues(alpha: 0.14),
                                        borderRadius: 8,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              CupertinoIcons.tag_fill,
                                              size: 11,
                                              color: Color(0xFF60A5FA),
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                fav.note!,
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 11.5,
                                                  fontStyle:
                                                      FontStyle.italic,
                                                ),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            const Icon(
                                              CupertinoIcons.pencil,
                                              size: 10,
                                              color: Colors.white38,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              // Trailing subtle crystal navigation arrow;
                              // slides 2 px toward the route on press.
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                curve: AppGlassTheme.spring,
                                transform: Matrix4.translationValues(
                                  _pressed ? 2.0 : 0.0,
                                  0,
                                  0,
                                ),
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white
                                      .withValues(alpha: 0.06),
                                  border: Border.all(
                                    color: Colors.white
                                        .withValues(alpha: 0.10),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Center(
                                  child: Icon(
                                    CupertinoIcons.chevron_forward,
                                    color: Colors.white38,
                                    size: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 12),
                          // Subtle specular gradient separator
                          Container(
                            height: 0.6,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white24,
                                  Colors.white10,
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Hourly precipitation conduit: the next hours'
                          // rain traced as a whisper-thin bar chart.
                          _PrecipSparkline(future: widget.precipFuture),
                          const SizedBox(height: 10),

                          // Live Weather Status Capsule & Coordinates Row
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // Coordinates pill badge
                              CupertinoCrystalPill(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                backgroundColor: Colors.white
                                    .withValues(alpha: 0.05),
                                borderColor: Colors.white
                                    .withValues(alpha: 0.09),
                                borderRadius: 8,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      CupertinoIcons.compass,
                                      size: 12,
                                      color: Colors.white38,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${fav.latitude.toStringAsFixed(3)}° N, ${fav.longitude.toStringAsFixed(3)}° E',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        letterSpacing: 0.1,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Live Precipitation Status
                              _PrecipStatusPill(future: widget.precipFuture),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // 120 ms red tint flash fired from confirmDismiss right
                    // before the delete removes the card.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          curve: Curves.easeOut,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: const Color(0xFFFF3B30).withValues(
                              alpha: _deleteFlash ? 0.30 : 0.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Swipe-action gem that scales with the drag fraction toward the 0.28
/// reveal threshold (plan 4.8 swipe row).
class _SwipeActionIcon extends StatelessWidget {
  final ValueNotifier<double> progress;
  final IconData icon;
  final Color iconColor;

  const _SwipeActionIcon({
    required this.progress,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (context, fraction, _) {
        final scale = 0.75 + 0.45 * fraction;
        return Transform.scale(
          scale: scale,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.16),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
        );
      },
    );
  }
}

/// Live precipitation status capsule. Every state swap is animated
/// (AnimatedSwitcher 240 ms) and the rain/dry tint morphs over 280 ms; a
/// one-shot hapticTap speaks the moment rain starts.
class _PrecipStatusPill extends StatefulWidget {
  final Future<PrecipPointResult?> future;

  const _PrecipStatusPill({required this.future});

  @override
  State<_PrecipStatusPill> createState() => _PrecipStatusPillState();
}

class _PrecipStatusPillState extends State<_PrecipStatusPill> {
  bool? _lastHadRain;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PrecipPointResult?>(
      future: widget.future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return CupertinoCrystalPill(
            key: const ValueKey('precip-loading'),
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 3,
            ),
            backgroundColor: Colors.white.withValues(alpha: 0.06),
            borderColor: Colors.white.withValues(alpha: 0.1),
            borderRadius: 8,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LiquidProgressRing(
                  size: 10,
                  strokeWidth: 1.5,
                  color: Color(0xFF60A5FA),
                ),
                SizedBox(width: 6),
                Text(
                  'Comprovant...',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          );
        }

        final result = snapshot.data;
        if (result == null) {
          return CupertinoCrystalPill(
            key: const ValueKey('precip-nodata'),
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 3,
            ),
            backgroundColor: Colors.white.withValues(alpha: 0.06),
            borderColor: Colors.white.withValues(alpha: 0.1),
            borderRadius: 8,
            child: const Text(
              'Sense dades',
              style: TextStyle(
                color: Colors.white38,
                fontSize: 11,
              ),
            ),
          );
        }

        final total = result.totalMm;
        final hasRain = total > 0.05;

        // One-shot tick when rain starts (only on a false→true transition,
        // never on the first data frame itself).
        if (_lastHadRain == false && hasRain) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            AppGlassTheme.hapticTap();
          });
        }
        _lastHadRain = hasRain;

        final bg = hasRain
            ? const Color(0xFF007AFF).withValues(alpha: 0.22)
            : Colors.white.withValues(alpha: 0.08);
        final border = hasRain
            ? const Color(0xFF007AFF).withValues(alpha: 0.6)
            : Colors.white.withValues(alpha: 0.12);

        return AnimatedContainer(
          key: ValueKey('precip-$hasRain'),
          duration: const Duration(milliseconds: 280),
          curve: AppGlassTheme.spring,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: hasRain
                ? [
                    BoxShadow(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.40),
                      blurRadius: 10,
                      spreadRadius: 1,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : const [],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  curve: AppGlassTheme.spring,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(color: bg),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasRain
                            ? CupertinoIcons.drop_fill
                            : CupertinoIcons.cloud_sun_fill,
                        size: 13,
                        color: hasRain
                            ? const Color(0xFF60A5FA)
                            : Colors.white60,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        hasRain
                            ? '${total.toStringAsFixed(1)} mm/h • ${_formatIntensity(total)}'
                            : 'Sense pluja • 0.0 mm',
                        style: TextStyle(
                          color: hasRain
                              ? const Color(0xFF90CAF9)
                              : Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        CupertinoIcons.chevron_forward,
                        size: 12,
                        color: Colors.white38,
                      ),
                    ],
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: SpecularBorderPainter(
                        borderRadius: 10,
                        borderWidth: 0.8,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            border,
                            border.withValues(alpha: 0.05),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatIntensity(double mm) {
    if (mm < 2.0) return 'feble';
    if (mm < 15.0) return 'moderada';
    return 'forta';
  }
}

// ─── Shared micro-widgets (screen-local) ─────────────────────────────────────

/// Staggered fade + slide entrance for list/section items. Fires once,
/// delayed by `index * stepMs` capped at `capMs`; instant under reduced
/// motion (or the test binding).
class _StaggeredEntrance extends StatefulWidget {
  final int index;
  final int stepMs;
  final bool enabled;
  final Widget child;

  const _StaggeredEntrance({
    required this.index,
    required this.child,
    this.stepMs = 40,
    this.enabled = true,
  });

  @override
  State<_StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<_StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    if (!widget.enabled || !_motionAllowed) {
      _controller.value = 1.0;
      return;
    }
    final delay = Duration(
      milliseconds: min(widget.index * widget.stepMs, 240),
    );
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.045),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: _controller, curve: AppGlassTheme.spring),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Loading state: three crystal card placeholders with a 1,200 ms breathing
/// tint instead of a bare Material spinner (plan 4.8 + V7).
class _FavoritesSkeleton extends StatefulWidget {
  const _FavoritesSkeleton();

  @override
  State<_FavoritesSkeleton> createState() => _FavoritesSkeletonState();
}

class _FavoritesSkeletonState extends State<_FavoritesSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathe;

  @override
  void initState() {
    super.initState();
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    if (_motionAllowed) {
      _breathe.repeat(reverse: true);
    } else {
      _breathe.value = 0.5;
    }
  }

  @override
  void dispose() {
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = min(MediaQuery.of(context).size.width * 0.92, 680.0);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration:
          _motionAllowed ? const Duration(milliseconds: 300) : Duration.zero,
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _breathe,
                      builder: (context, _) =>
                          _SkeletonCard(breathe: _breathe.value),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  final double breathe;

  const _SkeletonCard({required this.breathe});

  @override
  Widget build(BuildContext context) {
    final cardTint =
        const Color(0xFF182436).withValues(alpha: 0.16 + 0.10 * breathe);
    final barTint = Colors.white.withValues(alpha: 0.06 + 0.05 * breathe);
    final gemTint =
        const Color(0xFF007AFF).withValues(alpha: 0.14 + 0.08 * breathe);

    return Container(
      height: 128,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10 + 0.05 * breathe),
          width: 0.9,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: gemTint,
              border: Border.all(
                color: const Color(0x8060A5FA)
                    .withValues(alpha: 0.5 + 0.3 * breathe),
                width: 0.8,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SkeletonBar(width: 0.5, height: 14, tint: barTint),
                const SizedBox(height: 8),
                _SkeletonBar(width: 0.8, height: 11, tint: barTint),
                const Spacer(),
                Container(
                  width: 96,
                  height: 20,
                  decoration: BoxDecoration(
                    color: barTint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  final double width;
  final double height;
  final Color tint;

  const _SkeletonBar({
    required this.width,
    required this.height,
    required this.tint,
  });

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: width,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );
  }
}

/// V9: glass error card with "Reintentar" pill, medium-impact haptic,
/// ±6 px ×3 icon shake (300 ms) and label↔spinner swap while refetching.
class _GlassErrorCard extends StatefulWidget {
  final String title;
  final String? detail;
  final Future<void> Function() onRetry;

  const _GlassErrorCard({
    required this.title,
    required this.onRetry,
    this.detail,
  });

  @override
  State<_GlassErrorCard> createState() => _GlassErrorCardState();
}

class _GlassErrorCardState extends State<_GlassErrorCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake;
  bool _isRetrying = false;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    AppGlassTheme.hapticImpact();
    setState(() => _isRetrying = true);
    if (_motionAllowed) _shake.forward(from: 0);
    try {
      await widget.onRetry();
    } catch (_) {
      AppGlassTheme.hapticError();
    }
    if (mounted) setState(() => _isRetrying = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: CupertinoGlassContainer(
        borderRadius: 24,
        blurSigma: 18,
        backgroundColor: const Color(0x5C1E2938),
        borderColor: Colors.white.withValues(alpha: 0.16),
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _shake,
                builder: (context, child) {
                  final t = _shake.value;
                  final dx =
                      _motionAllowed ? 6 * sin(3 * 2 * pi * t) * (1 - t) : 0.0;
                  return Transform.translate(
                    offset: Offset(dx, 0),
                    child: child,
                  );
                },
                child: const Icon(
                  CupertinoIcons.exclamationmark_circle_fill,
                  color: Color(0xFFFF453A),
                  size: 40,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (widget.detail != null && widget.detail!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                widget.detail!,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 16),
            BouncyPressable(
              scaleDown: 0.94,
              enableHaptic: false,
              onTap: _handleRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF007AFF),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.45),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: SizedBox(
                  height: 18,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _isRetrying
                        ? const LiquidProgressRing(
                            key: ValueKey('retry-busy'),
                            size: 14,
                            strokeWidth: 2,
                            color: Colors.white,
                          )
                        : const Text(
                            key: ValueKey('retry-idle'),
                            'Reintentar',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One-shot green ring pulse (600 ms) fired around the add-GPS button when
/// the favorite lands.
class _SuccessRingPulse extends StatefulWidget {
  final int trigger;
  final Widget child;

  const _SuccessRingPulse({required this.trigger, required this.child});

  @override
  State<_SuccessRingPulse> createState() => _SuccessRingPulseState();
}

class _SuccessRingPulseState extends State<_SuccessRingPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late int _lastTrigger;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _lastTrigger = widget.trigger;
  }

  @override
  void didUpdateWidget(covariant _SuccessRingPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != _lastTrigger) {
      _lastTrigger = widget.trigger;
      if (_motionAllowed) _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final t = _controller.value;
                  if (t == 0.0 || t == 1.0) return const SizedBox.shrink();
                  final eased = Curves.easeOut.transform(t);
                  return Transform.scale(
                    scale: 1.0 + 0.6 * eased,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF34C759)
                              .withValues(alpha: 0.85 * (1 - t)),
                          width: 2,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Crystal radar backdrops & lens (screen-local painters) ──────────────────

/// Static "scope" underlayer painted once: radar range rings radiating from
/// the lower-left corner and faint topographic contour blobs drifting in
/// from the top-right, like the map's relief glowing beneath the crystal.
class _ScopeBackdropPainter extends CustomPainter {
  const _ScopeBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final center = Offset(size.width * 0.10, size.height * 0.96);

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.030);
    final spoke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.020);

    const step = 120.0;
    final maxR = size.longestSide * 1.1;
    for (var r = step; r <= maxR; r += step) {
      canvas.drawCircle(center, r, ring);
    }
    for (var i = 0; i < 8; i++) {
      final a = i * pi / 4;
      canvas.drawLine(
        center,
        center + Offset(cos(a), sin(a)) * maxR,
        spoke,
      );
    }

    final topo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF60A5FA).withValues(alpha: 0.045);
    const topoCenter = Offset(0, 0);
    for (var i = 0; i < 4; i++) {
      canvas.drawPath(
        _contourBlob(
          topoCenter,
          60.0 + i * 55.0,
          0.16,
          i * 1.7,
        ).shift(Offset(size.width * 0.92, size.height * 0.08)),
        topo,
      );
    }
  }

  ui.Path _contourBlob(Offset c, double r, double wobble, double phase) {
    final path = ui.Path();
    const steps = 56;
    for (var i = 0; i <= steps; i++) {
      final a = i / steps * 2 * pi;
      final rr = r *
          (1 +
              wobble * sin(3 * a + phase) +
              wobble * 0.6 * sin(5 * a - phase * 1.3));
      final p = Offset(c.dx + rr * cos(a), c.dy + rr * sin(a));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _ScopeBackdropPainter oldDelegate) => false;
}

/// The 12 s sweep beam over the static scope, kept to a whisper (max alpha
/// 0.15 blue at the core) so it reads as depth, not decoration.
class _SweepBackdrop extends StatefulWidget {
  const _SweepBackdrop();

  @override
  State<_SweepBackdrop> createState() => _SweepBackdropState();
}

class _SweepBackdropState extends State<_SweepBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep;

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 12000),
    );
    if (_motionAllowed) {
      _sweep.repeat();
    } else {
      _sweep.value = 0.2;
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _sweep,
      builder: (context, _) =>
          CustomPaint(painter: _SweepBackdropPainter(t: _sweep.value)),
    );
  }
}

class _SweepBackdropPainter extends CustomPainter {
  final double t;

  const _SweepBackdropPainter({required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final center = Offset(size.width * 0.10, size.height * 0.96);
    final radius = size.longestSide * 1.1;
    final beam = t * 2 * pi;

    final sweep = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * pi,
        colors: const [
          Color(0x00007AFF),
          Color(0x00007AFF),
          Color(0x0F007AFF),
          Color(0x26007AFF),
        ],
        stops: const [0, 0.78, 0.93, 1.0],
        transform: GradientRotation(beam),
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, sweep);
  }

  @override
  bool shouldRepaint(covariant _SweepBackdropPainter oldDelegate) =>
      oldDelegate.t != t;
}

/// Empty-state hero: a crystal radar lens. A slow beam circles a frosted
/// scope; precipitation blips bloom as it passes; a golden star blip — your
/// next favorite — pulses each time the beam finds it. One controller, one
/// RepaintBoundary, frozen under reduced motion / tests.
class _RadarLens extends StatefulWidget {
  const _RadarLens();

  @override
  State<_RadarLens> createState() => _RadarLensState();
}

class _RadarLensState extends State<_RadarLens>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep;

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    );
    if (_motionAllowed) {
      _sweep.repeat();
    } else {
      _sweep.value = 0.3;
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 176,
      height: 176,
      child: AnimatedBuilder(
        animation: _sweep,
        builder: (context, _) =>
            CustomPaint(painter: _RadarLensPainter(t: _sweep.value)),
      ),
    );
  }
}

class _RadarLensPainter extends CustomPainter {
  final double t;

  _RadarLensPainter({required this.t});

  /// Blip polar positions as (angle rad, radius fraction of lens).
  static const _blips = <(double, double)>[
    (0.8, 0.52),
    (2.4, 0.60),
    (4.4, 0.40),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final lensR = r - 7;

    // Outer crystal ring: specular top-left, occluded bottom-right.
    final ringRect = Rect.fromCircle(center: c, radius: r - 1);
    canvas.drawCircle(
      c,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x8CFFFFFF), Color(0x14FFFFFF)],
        ).createShader(ringRect),
    );

    // Frosted lens body (static translucency — no backdrop sampling).
    canvas.drawCircle(c, lensR, Paint()..color = const Color(0x261A2636));

    // Range rings + cardinal ticks.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.10);
    for (final f in const [0.35, 0.62, 0.86]) {
      canvas.drawCircle(c, lensR * f, ring);
    }
    final tick = Paint()
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.22);
    for (var i = 0; i < 4; i++) {
      final a = i * pi / 2;
      final dir = Offset(cos(a), sin(a));
      canvas.drawLine(
        c + dir * (lensR * 0.86),
        c + dir * (lensR * 0.86 - 5),
        tick,
      );
    }

    // Sweep wedge + beam edge.
    final beam = t * 2 * pi;
    final sweep = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * pi,
        colors: const [
          Color(0x00007AFF),
          Color(0x00007AFF),
          Color(0x2E007AFF),
          Color(0x55007AFF),
        ],
        stops: const [0, 0.76, 0.94, 1.0],
        transform: GradientRotation(beam),
      ).createShader(Rect.fromCircle(center: c, radius: lensR));
    canvas.drawCircle(c, lensR, sweep);
    canvas.drawLine(
      c,
      c + Offset(cos(beam), sin(beam)) * lensR,
      Paint()
        ..strokeWidth = 1.2
        ..color = const Color(0xFF60A5FA).withValues(alpha: 0.55),
    );

    // Precipitation blips bloom as the beam passes, then decay.
    for (final (angle, frac) in _blips) {
      final pos = c + Offset(cos(angle), sin(angle)) * lensR * frac;
      final glow = _beamGlow(beam, angle, decay: 2.5);
      canvas.drawCircle(
        pos,
        2.4,
        Paint()
          ..color =
              const Color(0xFF90CAF9).withValues(alpha: 0.25 + 0.55 * glow),
      );
      if (glow > 0.03) {
        canvas.drawCircle(
          pos,
          5 + 3 * glow,
          Paint()
            ..color = const Color(0xFF60A5FA).withValues(alpha: 0.22 * glow),
        );
      }
    }

    // The star blip — your next favorite — pulses gold as the beam finds it.
    const starAngle = -0.55;
    const starFrac = 0.56;
    final starPos =
        c + Offset(cos(starAngle), sin(starAngle)) * lensR * starFrac;
    final starGlow = _beamGlow(beam, starAngle, decay: 1.6);
    final starR = 6.5 + 3.5 * starGlow;
    canvas.drawCircle(
      starPos,
      starR + 7,
      Paint()
        ..color =
            const Color(0xFFF5A623).withValues(alpha: 0.08 + 0.22 * starGlow),
    );
    canvas.drawPath(
      _sparkle(starPos, starR),
      Paint()
        ..color = Color.lerp(
          const Color(0xFFC77F1A),
          const Color(0xFFFFD37A),
          starGlow,
        )!,
    );
  }

  /// 1.0 the instant the beam sweeps over `angle`, decaying exponentially
  /// until the next pass.
  double _beamGlow(double beam, double angle, {required double decay}) {
    var d = (beam - angle) % (2 * pi);
    if (d < 0) d += 2 * pi;
    return exp(-d * decay);
  }

  /// Four-point Apple-style sparkle.
  ui.Path _sparkle(Offset c, double r) {
    final path = ui.Path();
    path.moveTo(c.dx, c.dy - r);
    path.quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy);
    path.quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r);
    path.quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy);
    path.quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r);
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _RadarLensPainter oldDelegate) =>
      oldDelegate.t != t;
}

/// Squircle monogram gem for a favorite: deterministic crystal tint derived
/// from the name so every entry owns a stable identity hue.
class _MonogramGem extends StatelessWidget {
  final String name;

  const _MonogramGem({required this.name});

  static const _palette = <(Color, Color, Color)>[
    // (top gradient, bottom gradient, letter tint)
    (Color(0x40007AFF), Color(0x180051B3), Color(0xFF60A5FA)), // azure
    (Color(0x4000C7FF), Color(0x18007A8F), Color(0xFF67D8F5)), // cyan
    (Color(0x405E5CE6), Color(0x1A2A2A8F), Color(0xFFA5A3F5)), // indigo
    (Color(0x40BF5AF2), Color(0x1A5C2A8F), Color(0xFFDFA9F8)), // violet
    (Color(0x4030B0C7), Color(0x1A145A66), Color(0xFF7FD4E3)), // teal
  ];

  static int _stableIndex(String s, int len) {
    var h = 0;
    for (final cu in s.codeUnits) {
      h = (h * 31 + cu) & 0x7fffffff;
    }
    return h % len;
  }

  @override
  Widget build(BuildContext context) {
    final (top, bottom, letter) =
        _palette[_stableIndex(name.trim().toLowerCase(), _palette.length)];
    final initial = name.trim().isEmpty ? '·' : name.trim()[0].toUpperCase();

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: bottom.withValues(alpha: 0.5),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: letter,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            height: 1.0,
          ),
        ),
      ),
    );
  }
}

/// Hourly precipitation conduit: the next hours' rain traced as a
/// whisper-thin bar chart, derived from the cumulative series. Dry hours
/// render as faint stubs so the conduit always reads; drawn once per data
/// frame inside a RepaintBoundary (AGENTS.md §4.2).
class _PrecipSparkline extends StatelessWidget {
  final Future<PrecipPointResult?> future;

  const _PrecipSparkline({required this.future});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PrecipPointResult?>(
      future: future,
      builder: (context, snapshot) {
        final series = snapshot.data?.series ?? const <PrecipPointSeries>[];
        return SizedBox(
          width: double.infinity,
          height: 26,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PrecipSparklinePainter(series: series),
            ),
          ),
        );
      },
    );
  }
}

class _PrecipSparklinePainter extends CustomPainter {
  final List<PrecipPointSeries> series;

  const _PrecipSparklinePainter({required this.series});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // Convert the cumulative series into per-step mm deltas.
    final deltas = <double>[];
    var prev = 0.0;
    for (final p in series.take(24)) {
      deltas.add(max(0.0, p.cumulativeMm - prev));
      prev = p.cumulativeMm;
    }

    // While loading (or with no data) draw an even stub track.
    final n = deltas.isEmpty ? 16 : max(deltas.length, 12);
    final maxMm = deltas.fold(0.0, max).clamp(0.5, double.infinity);

    const gap = 2.0;
    final barW = (size.width - (n - 1) * gap) / n;
    final stub = Paint()
      ..color = Colors.white.withValues(alpha: 0.07);

    for (var i = 0; i < n; i++) {
      final x = i * (barW + gap);
      final mm = i < deltas.length ? deltas[i] : 0.0;
      final rel = (mm / maxMm).clamp(0.0, 1.0);
      final h = mm <= 0.05
          ? 2.0
          : 2.0 + (size.height - 4.0) * sqrt(rel);
      final rainPaint = Paint()
        ..color = const Color(0xFF60A5FA)
            .withValues(alpha: 0.40 + 0.45 * rel);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - h, barW, h),
          const Radius.circular(1.5),
        ),
        mm <= 0.05 ? stub : rainPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PrecipSparklinePainter oldDelegate) =>
      !identical(oldDelegate.series, series);
}
