import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/app_entities.dart';
import '../providers/precipitation_providers.dart';
import '../providers/search_providers.dart';
import 'cupertino_glass.dart';

class SearchBarWidget extends ConsumerStatefulWidget {
  final MapController mapController;

  const SearchBarWidget({super.key, required this.mapController});

  @override
  ConsumerState<SearchBarWidget> createState() => _SearchBarWidgetState();
}

class _SearchBarWidgetState extends ConsumerState<SearchBarWidget> {
  late final TextEditingController _textController;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onSelectLocation(SearchLocation location) {
    HapticFeedback.lightImpact();
    _textController.text = location.shortName;
    ref.read(searchProvider.notifier).selectSuggestion(location);
    _focusNode.unfocus();

    if (location.boundingBox != null && location.boundingBox!.length == 4) {
      final b = location.boundingBox!;
      final bounds = LatLngBounds(LatLng(b[0], b[2]), LatLng(b[1], b[3]));
      widget.mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(50),
          maxZoom: 14,
        ),
      );
    } else {
      widget.mapController.move(LatLng(location.lat, location.lon), 13.0);
    }

    // Automatically calculate live precipitation analysis for the searched city
    ref
        .read(pointPrecipitationProvider.notifier)
        .calculateForPoint(
          LatLng(location.lat, location.lon),
          locationName: location.shortName,
        );
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(searchProvider);
    final searchNotifier = ref.read(searchProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CupertinoGlassContainer(
          height: 48,
          borderRadius: 24,
          blurSigma: 20,
          backgroundGradient: kAppleCardBackgroundGradient,
          borderGradient: kAppleCardBorderGradient,
          child: Row(
            children: [
              const SizedBox(width: 14),
              const Icon(
                CupertinoIcons.search,
                color: Colors.white70,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _textController,
                  focusNode: _focusNode,
                  style: const TextStyle(color: Colors.white, fontSize: 14.5),
                  cursorColor: const Color(0xFF007AFF),
                  decoration: const InputDecoration(
                    hintText: 'Cerca una localitat o lloc...',
                    hintStyle: TextStyle(color: Colors.white38, fontSize: 14),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                  onChanged: (val) => searchNotifier.onQueryChanged(val),
                ),
              ),
              if (searchState.isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Color(0xFF60A5FA),
                    ),
                  ),
                )
              else if (_textController.text.isNotEmpty)
                IconButton(
                  icon: const Icon(
                    CupertinoIcons.clear_circled_solid,
                    color: Colors.white60,
                    size: 18,
                  ),
                  splashRadius: 20,
                  onPressed: () {
                    _textController.clear();
                    searchNotifier.clearSearch();
                    ref.read(pointPrecipitationProvider.notifier).clear();
                  },
                ),
              const SizedBox(width: 6),
            ],
          ),
        ),

        // Suggestions Dropdown
        if (searchState.suggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          CupertinoGlassContainer(
            borderRadius: 20,
            blurSigma: 20,
            backgroundGradient: kAppleCardBackgroundGradient,
            borderGradient: kAppleCardBorderGradient,
            constraints: const BoxConstraints(maxHeight: 260),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              itemCount: searchState.suggestions.length,
              separatorBuilder: (context, index) => Divider(
                height: 0.5,
                thickness: 0.5,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              itemBuilder: (context, index) {
                final item = searchState.suggestions[index];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  leading: const CupertinoCrystalPill(
                    padding: EdgeInsets.all(6),
                    borderRadius: 8,
                    backgroundColor: Color(0x33007AFF),
                    borderColor: Color(0x66007AFF),
                    child: Icon(
                      CupertinoIcons.location_fill,
                      color: Color(0xFF60A5FA),
                      size: 15,
                    ),
                  ),
                  title: Text(
                    item.displayName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _onSelectLocation(item),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
