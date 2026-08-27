import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/search_providers.dart';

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
    _textController.text = location.shortName;
    ref.read(searchProvider.notifier).selectSuggestion(location);
    _focusNode.unfocus();

    if (location.boundingBox != null && location.boundingBox!.length == 4) {
      final b = location.boundingBox!;
      final bounds = LatLngBounds(
        LatLng(b[0], b[2]),
        LatLng(b[1], b[3]),
      );
      widget.mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(50),
          maxZoom: 14,
        ),
      );
    } else {
      widget.mapController.move(
        LatLng(location.lat, location.lon),
        13.0,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(searchProvider);
    final searchNotifier = ref.read(searchProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xDC181F28),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white24, width: 0.8),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const Icon(Icons.search_rounded, color: Colors.white70, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      focusNode: _focusNode,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      cursorColor: const Color(0xFF0084FF),
                      decoration: const InputDecoration(
                        hintText: 'Cerca una localitat o lloc...',
                        hintStyle: TextStyle(color: Colors.white38, fontSize: 13.5),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                      onChanged: (val) => searchNotifier.onQueryChanged(val),
                    ),
                  ),
                  if (searchState.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF0084FF),
                        ),
                      ),
                    )
                  else if (_textController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear_rounded, color: Colors.white54, size: 20),
                      onPressed: () {
                        _textController.clear();
                        searchNotifier.clearSearch();
                      },
                    ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),

        // Suggestions Dropdown
        if (searchState.suggestions.isNotEmpty) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                constraints: const BoxConstraints(maxHeight: 250),
                decoration: BoxDecoration(
                  color: const Color(0xF0181F28),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white24, width: 0.8),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black45,
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  shrinkWrap: true,
                  itemCount: searchState.suggestions.length,
                  separatorBuilder: (context, index) => const Divider(
                    height: 1,
                    color: Colors.white10,
                  ),
                  itemBuilder: (context, index) {
                    final item = searchState.suggestions[index];
                    return ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.location_on_outlined,
                        color: Color(0xFF0084FF),
                        size: 20,
                      ),
                      title: Text(
                        item.displayName,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _onSelectLocation(item),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
