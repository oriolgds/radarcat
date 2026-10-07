import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../data/datasources/database/app_database.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/search_providers.dart';
import '../widgets/cupertino_glass.dart';

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen>
    with SingleTickerProviderStateMixin {
  final Map<int, Future<PrecipPointResult?>> _precipFutures = {};
  bool _isLocating = false;
  late final AnimationController _entranceController;
  late final Animation<double> _entranceFade;
  late final Animation<Offset> _headerSlide;
  late final Animation<Offset> _listSlide;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _entranceFade = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOut,
    );
    _headerSlide =
        Tween<Offset>(
          begin: const Offset(0.0, -0.06),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Cubic(0.16, 1.0, 0.3, 1.0),
          ),
        );
    _listSlide = Tween<Offset>(begin: const Offset(0.0, 0.04), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Cubic(0.16, 1.0, 0.3, 1.0),
          ),
        );
    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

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

  void _showToast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xF218202A),
        content: Text(
          msg,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.white24, width: 0.8),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _addCurrentLocationAsFavorite() async {
    if (_isLocating) return;
    setState(() => _isLocating = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showToast('El servei de localització (GPS) està desactivat.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showToast("Permís d'ubicació denegat.");
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showToast(
          "El permís d'ubicació està blocat als ajustos del dispositiu.",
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
        _showToast("No s'ha pogut obtenir la posició GPS.");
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

      _showToast('Afegit "${resolved.name}" als preferits');
    } catch (_) {
      _showToast("Error en obtenir la ubicació actual.");
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _showEditNoteDialog(FavoriteLocation fav) {
    final textCtrl = TextEditingController(text: fav.note ?? '');
    final controller = ref.read(favoritesControllerProvider);

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Center(
        child: SingleChildScrollView(
          child: CupertinoGlassContainer(
            width: min(MediaQuery.of(ctx).size.width * 0.88, 380.0),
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
                            color: const Color(0xFF60A5FA).withValues(alpha: 0.5),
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
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                        width: 0.8,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: TextField(
                      controller: textCtrl,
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
                        onTap: () => Navigator.of(ctx).pop(),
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
                        onTap: () async {
                          await controller.updateFavoriteNote(
                            fav,
                            textCtrl.text.trim().isEmpty
                                ? null
                                : textCtrl.text.trim(),
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                        child: Container(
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
                          child: const Text(
                            'Desa',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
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
      ),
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
                    SlideTransition(
                      position: _headerSlide,
                      child: FadeTransition(
                        opacity: _entranceFade,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                          child: CupertinoGlassContainer(
                            height: 58,
                            borderRadius: 18,
                            blurSigma: 24,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            backgroundColor: const Color(0x40162232),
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
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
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
                                BouncyPressable(
                                  scaleDown: 0.92,
                                  onTap: _isLocating
                                      ? null
                                      : _addCurrentLocationAsFavorite,
                                  child: Container(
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
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF007AFF)
                                              .withValues(alpha: 0.35),
                                          blurRadius: 10,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Center(
                                      child: _isLocating
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Color(0xFF60A5FA),
                                              ),
                                            )
                                          : const Icon(
                                              CupertinoIcons.location_fill,
                                              color: Color(0xFF60A5FA),
                                              size: 18,
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 2. Favorites List or Empty State
                    Expanded(
                      child: SlideTransition(
                        position: _listSlide,
                        child: FadeTransition(
                          opacity: _entranceFade,
                          child: favoritesAsync.when(
                            data: (favorites) {
                              if (favorites.isEmpty) {
                                return Center(
                                  child: SingleChildScrollView(
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.all(24),
                                    child: CupertinoGlassContainer(
                                      width: min(
                                        MediaQuery.of(context).size.width * 0.9,
                                        440.0,
                                      ),
                                      borderRadius: 24,
                                      blurSigma: 24,
                                      backgroundColor: const Color(0x35182436),
                                      borderColor: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 26,
                                        vertical: 32,
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 64,
                                            height: 64,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: const Color(0xFFF5A623)
                                                  .withValues(alpha: 0.18),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: const Color(0xFFF5A623)
                                                      .withValues(alpha: 0.35),
                                                  blurRadius: 18,
                                                  spreadRadius: 2,
                                                ),
                                              ],
                                            ),
                                            child: const Center(
                                              child: Icon(
                                                CupertinoIcons.star_fill,
                                                size: 32,
                                                color: Color(0xFFF5A623),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 18),
                                          const Text(
                                            'Sense municipis favorits',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'Afegeix municipis des del cercador o desa la teva posició actual per seguir la pluja en directe.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13.5,
                                              height: 1.45,
                                            ),
                                          ),
                                          const SizedBox(height: 24),
                                          BouncyPressable(
                                            scaleDown: 0.94,
                                            onTap: _isLocating
                                                ? null
                                                : _addCurrentLocationAsFavorite,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 20,
                                                    vertical: 12,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF007AFF),
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: const Color(
                                                      0xFF007AFF,
                                                    ).withValues(alpha: 0.4),
                                                    blurRadius: 12,
                                                    offset: const Offset(0, 3),
                                                  ),
                                                ],
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (_isLocating) ...[
                                                    const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: Colors.white,
                                                          ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    const Flexible(
                                                      child: Text(
                                                        'Obtenint ubicació...',
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ] else ...[
                                                    const Icon(
                                                      CupertinoIcons
                                                          .location_fill,
                                                      size: 16,
                                                      color: Colors.white,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    const Flexible(
                                                      child: Text(
                                                        'Afegir la meva ubicació',
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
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
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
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
                                                physics:
                                                    const BouncingScrollPhysics(),
                                                padding: const EdgeInsets.fromLTRB(
                                                  16,
                                                  4,
                                                  16,
                                                  24,
                                                ),
                                                gridDelegate:
                                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                                      maxCrossAxisExtent: 460,
                                                      mainAxisExtent: 156,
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
                                                  );
                                                },
                                              )
                                            : ListView.separated(
                                                physics:
                                                    const BouncingScrollPhysics(),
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
                              child: CircularProgressIndicator(
                                color: Color(0xFF007AFF),
                              ),
                            ),
                            error: (e, _) => Center(
                              child: Text(
                                'Error: $e',
                                style: const TextStyle(color: Colors.redAccent),
                              ),
                            ),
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

  Widget _buildFavoriteCard(
    BuildContext context,
    FavoriteLocation fav,
    FavoritesController controller,
  ) {
    return _FavoriteItemCard(
      favorite: fav,
      precipFuture: _getPrecipForFavorite(fav),
      onTap: () {
        // Navigate back to map, centering on point and opening precip sheet
        Navigator.of(context).pop(fav);
      },
      onEditNote: () => _showEditNoteDialog(fav),
      onDelete: () async {
        await controller.removeFavorite(fav.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xF218202A),
              content: Text(
                'Punt "${fav.name}" eliminat',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Colors.white24, width: 0.8),
              ),
              action: SnackBarAction(
                label: 'Desfés',
                textColor: const Color(0xFF5BA7FF),
                onPressed: () {
                  controller.addFavorite(
                    name: fav.name,
                    displayName: fav.displayName,
                    latitude: fav.latitude,
                    longitude: fav.longitude,
                    note: fav.note,
                  );
                },
              ),
            ),
          );
        }
      },
    );
  }
}

class _FavoriteItemCard extends StatelessWidget {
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

  void _showContextMenu(BuildContext context) {
    HapticFeedback.mediumImpact();
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(
          favorite.name,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        message: Text(
          favorite.displayName,
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(ctx).pop();
              onTap();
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
              onEditNote();
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(CupertinoIcons.pencil, size: 18),
                const SizedBox(width: 8),
                Text(
                  favorite.note != null && favorite.note!.isNotEmpty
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
              onDelete();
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
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.16),
              ),
              child: Icon(icon, color: iconColor, size: 18),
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
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.16),
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(favorite.id),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.28,
        DismissDirection.endToStart: 0.28,
      },
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          HapticFeedback.lightImpact();
          onEditNote();
          return false;
        } else if (direction == DismissDirection.endToStart) {
          HapticFeedback.mediumImpact();
          return true;
        }
        return false;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          onDelete();
        }
      },
      background: _buildSwipeAction(
        alignment: Alignment.centerLeft,
        icon: CupertinoIcons.pencil,
        label: favorite.note != null && favorite.note!.isNotEmpty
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
      child: BouncyPressable(
        scaleDown: 0.98,
        onTap: onTap,
        onLongPress: () => _showContextMenu(context),
        child: CupertinoGlassContainer(
          borderRadius: 20,
          blurSigma: 24,
          backgroundColor: const Color(0x35182436),
          borderColor: Colors.white.withValues(alpha: 0.18),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sculpted Liquid Crystal Location Gem Badge
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0x40007AFF),
                          Color(0x180051B3),
                        ],
                      ),
                      border: Border.all(
                        color: const Color(0x8060A5FA),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF007AFF).withValues(alpha: 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(
                        CupertinoIcons.location_fill,
                        color: Color(0xFF60A5FA),
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Name, details and note pill
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          favorite.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          favorite.displayName,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (favorite.note != null &&
                            favorite.note!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          CupertinoCrystalPill(
                            onTap: onEditNote,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                            borderColor:
                                Colors.white.withValues(alpha: 0.14),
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
                                    favorite.note!,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11.5,
                                      fontStyle: FontStyle.italic,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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

                  // Trailing subtle crystal navigation arrow
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.06),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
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
                    backgroundColor: Colors.white.withValues(alpha: 0.05),
                    borderColor: Colors.white.withValues(alpha: 0.09),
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
                          '${favorite.latitude.toStringAsFixed(3)}° N, ${favorite.longitude.toStringAsFixed(3)}° E',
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
                  FutureBuilder<PrecipPointResult?>(
                    future: precipFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState ==
                          ConnectionState.waiting) {
                        return CupertinoCrystalPill(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          backgroundColor:
                              Colors.white.withValues(alpha: 0.06),
                          borderColor:
                              Colors.white.withValues(alpha: 0.1),
                          borderRadius: 8,
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 10,
                                height: 10,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: Color(0xFF60A5FA),
                                ),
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          backgroundColor:
                              Colors.white.withValues(alpha: 0.06),
                          borderColor:
                              Colors.white.withValues(alpha: 0.1),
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

                      return CupertinoCrystalPill(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        backgroundColor: hasRain
                            ? const Color(0xFF007AFF)
                                .withValues(alpha: 0.22)
                            : Colors.white.withValues(alpha: 0.08),
                        borderColor: hasRain
                            ? const Color(0xFF007AFF)
                                .withValues(alpha: 0.6)
                            : Colors.white.withValues(alpha: 0.12),
                        glowColor: hasRain
                            ? const Color(0xFF007AFF)
                            : null,
                        borderRadius: 10,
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
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatIntensity(double mm) {
    if (mm < 2.0) return 'feble';
    if (mm < 15.0) return 'moderada';
    return 'forta';
  }
}
