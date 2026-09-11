import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../data/datasources/database/app_database.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/search_providers.dart';

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  final Map<int, Future<PrecipPointResult?>> _precipFutures = {};
  bool _isLocating = false;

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
        backgroundColor: const Color(0xF21E2530),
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
          borderRadius: BorderRadius.circular(12),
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
        _showToast("El permís d'ubicació està blocat als ajustos del dispositiu.");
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
      final resolved = await searchUseCase.reverseGeocode(pos.latitude, pos.longitude);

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
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xF0181F28),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Colors.white24, width: 0.8),
        ),
        title: Text(
          'Nota per a ${fav.name}',
          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: textCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'Ex: Casa, feina, segona residència...',
            hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.06),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.white24),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF0084FF)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel·la', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0084FF),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              await controller.updateFavoriteNote(fav, textCtrl.text.trim().isEmpty ? null : textCtrl.text.trim());
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Desa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final controller = ref.read(favoritesControllerProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF101418),
      appBar: AppBar(
        backgroundColor: const Color(0xD8151C24),
        elevation: 0,
        centerTitle: false,
        title: const Text(
          'Favorits',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
        actions: [
          IconButton(
            icon: _isLocating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white70,
                    ),
                  )
                : const Icon(Icons.my_location_rounded, color: Colors.white70),
            tooltip: 'Afegir ubicació actual',
            onPressed: _isLocating ? null : _addCurrentLocationAsFavorite,
          ),
        ],
      ),
      body: favoritesAsync.when(
        data: (favorites) {
          if (favorites.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star_border_rounded,
                      color: Colors.white24,
                      size: 48,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Sense municipis preferits',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Afegeix municipis des del cercador o desa la teva posició actual per seguir la pluja en directe.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _isLocating ? null : _addCurrentLocationAsFavorite,
                      icon: _isLocating
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                            )
                          : const Icon(Icons.my_location_rounded, size: 16),
                      label: Text(
                        _isLocating ? 'Obtenint ubicació...' : 'Afegir ubicació actual',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            itemCount: favorites.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final fav = favorites[index];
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
                        backgroundColor: const Color(0xF21E2530),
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
                          borderRadius: BorderRadius.circular(12),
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
            },
          );
        },
        loading: () => const Center(
          child: CircularProgressIndicator(color: Color(0xFF0084FF)),
        ),
        error: (e, _) => Center(
          child: Text('Error: $e', style: const TextStyle(color: Colors.redAccent)),
        ),
      ),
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

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xEB181F28),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 0.8),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0x1F0084FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.location_on_rounded,
                          color: Color(0xFF5BA7FF),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              favorite.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              favorite.displayName,
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (favorite.note != null && favorite.note!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  favorite.note!,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_note_rounded, size: 20, color: Colors.white54),
                        tooltip: 'Edita nota',
                        onPressed: onEditNote,
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.redAccent),
                        tooltip: 'Elimina',
                        onPressed: onDelete,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(color: Colors.white12, height: 1),
                  const SizedBox(height: 10),

                  // Live weather summary & coordinates row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Coordinates
                      Text(
                        '${favorite.latitude.toStringAsFixed(3)}° N, ${favorite.longitude.toStringAsFixed(3)}° E',
                        style: const TextStyle(color: Colors.white38, fontSize: 11),
                      ),

                      // Live Precipitation Status
                      FutureBuilder<PrecipPointResult?>(
                        future: precipFuture,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.waiting) {
                            return const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: Color(0xFF0084FF),
                              ),
                            );
                          }
                          final result = snapshot.data;
                          if (result == null) {
                            return const Text(
                              'Sense dades',
                              style: TextStyle(color: Colors.white38, fontSize: 11),
                            );
                          }

                          final total = result.totalMm;
                          final hasRain = total > 0.05;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: hasRain ? const Color(0x330084FF) : const Color(0x1FFFFFFF),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: hasRain ? const Color(0x800084FF) : Colors.white12,
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  hasRain ? '💧 ${total.toStringAsFixed(1)} mm/h' : '☁️ 0.0 mm',
                                  style: TextStyle(
                                    color: hasRain ? const Color(0xFF70B9FF) : Colors.white60,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.chevron_right_rounded, size: 14, color: Colors.white38),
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
        ),
      ),
    );
  }
}
