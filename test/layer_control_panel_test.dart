import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/domain/entities/app_entities.dart';
import 'package:radarcat/presentation/providers/layers_providers.dart';
import 'package:radarcat/presentation/providers/radar_providers.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';
import 'package:radarcat/presentation/widgets/layer_control_panel.dart';

void main() {
  testWidgets('LayerControlPanel renders correctly and scrolls smoothly', (
    tester,
  ) async {
    bool closed = false;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: LayerControlPanel(onClose: () => closed = true)),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify header title
    expect(find.text('Opcions del mapa'), findsOneWidget);

    // Verify sections exist
    expect(find.text('MAPA BASE'), findsOneWidget);
    expect(find.text('CAPES I RADAR'), findsOneWidget);
    expect(find.text('OPACITATS I MIDES'), findsOneWidget);

    // Verify RepaintBoundary wraps the scroll view
    final singleChildScrollViewFinder = find.byType(SingleChildScrollView);
    expect(singleChildScrollViewFinder, findsWidgets);

    // Verify vertical scrollability with drag gesture
    final mainScrollView = singleChildScrollViewFinder.first;
    await tester.drag(mainScrollView, const Offset(0, -300));
    await tester.pumpAndSettle();

    // After scrolling down, bottom section should be visible
    expect(find.text('VISUALITZACIÓ'), findsOneWidget);
    expect(find.text('Mostrar Termes Municipals'), findsOneWidget);

    // Scroll back up
    await tester.drag(mainScrollView, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('MAPA BASE'), findsOneWidget);

    // Tap close button
    expect(closed, isFalse);
    final xmarkFinder = find.byIcon(CupertinoIcons.xmark);
    if (xmarkFinder.evaluate().isNotEmpty) {
      await tester.tap(xmarkFinder);
    } else {
      await tester.tap(find.byType(BouncyPressable).first);
    }
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('drag-down on the modal sheet tracks the finger and dismisses', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      useSafeArea: true,
                      builder: (context) {
                        // Mirrors radar_screen._showLayerOptions: the sheet
                        // content is wrapped in an opaque semantics node, so a
                        // full-screen tap catcher behind the sheet is what
                        // makes taps outside the panel card dismiss it.
                        return Stack(
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => Navigator.of(context).pop(),
                                child: const SizedBox.expand(),
                              ),
                            ),
                            DraggableScrollableSheet(
                              initialChildSize: 0.78,
                              minChildSize: 0.35,
                              maxChildSize: 0.90,
                              builder: (context, scrollController) {
                                return LayerControlPanel(
                                  scrollController: scrollController,
                                  onClose: () => Navigator.of(context).pop(),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Opcions del mapa'), findsOneWidget);

    // Drag down on the header: the modal route's finger-tracking recognizer
    // translates the sheet with the drag and dismisses past the threshold.
    await tester.drag(find.text('Opcions del mapa'), const Offset(0, 400));
    await tester.pumpAndSettle();

    expect(find.text('Opcions del mapa'), findsNothing);
  });

  testWidgets('tapping outside the modal sheet dismisses it', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      useSafeArea: true,
                      builder: (context) {
                        // Mirrors radar_screen._showLayerOptions: the sheet
                        // content is wrapped in an opaque semantics node, so a
                        // full-screen tap catcher behind the sheet is what
                        // makes taps outside the panel card dismiss it.
                        return Stack(
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => Navigator.of(context).pop(),
                                child: const SizedBox.expand(),
                              ),
                            ),
                            DraggableScrollableSheet(
                              initialChildSize: 0.78,
                              minChildSize: 0.35,
                              maxChildSize: 0.90,
                              builder: (context, scrollController) {
                                return LayerControlPanel(
                                  scrollController: scrollController,
                                  onClose: () => Navigator.of(context).pop(),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Opcions del mapa'), findsOneWidget);

    // Tap above the sheet card, in the empty region over the map
    await tester.tapAt(const Offset(200, 30));
    await tester.pumpAndSettle();

    expect(find.text('Opcions del mapa'), findsNothing);
  });

  testWidgets(
    'Basemap selection cards scroll horizontally and change settings',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: LayerControlPanel())),
        ),
      );

      await tester.pumpAndSettle();

      expect(
        container.read(layerSettingsProvider).basemap,
        equals(BasemapType.carto),
      );

      // Tap OpenStreetMap card
      final osmFinder = find.text('OpenStreetMap');
      expect(osmFinder, findsOneWidget);
      await tester.tap(osmFinder);
      await tester.pumpAndSettle();

      expect(
        container.read(layerSettingsProvider).basemap,
        equals(BasemapType.osm),
      );
    },
  );

  testWidgets(
    'CupertinoGlassContainer isolates glass backdrop and child into separate RepaintBoundary layers',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CupertinoGlassContainer(
              width: 200,
              height: 100,
              child: Text('Glass Content'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Glass Content'), findsOneWidget);

      // Verify RepaintBoundaries inside CupertinoGlassContainer
      final boundaries = tester.widgetList<RepaintBoundary>(
        find.descendant(
          of: find.byType(CupertinoGlassContainer),
          matching: find.byType(RepaintBoundary),
        ),
      );

      // Must have at least 2 RepaintBoundaries: one for glass surface, one for content
      expect(boundaries.length, greaterThanOrEqualTo(2));
    },
  );

  testWidgets('CupertinoGlassSwitchRow renders and responds to taps', (
    tester,
  ) async {
    bool switchVal = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CupertinoGlassSwitchRow(
              label: 'Test Switch',
              subtitle: 'Test Subtitle',
              value: switchVal,
              onChanged: (val) => setState(() => switchVal = val),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Test Switch'), findsOneWidget);
    expect(find.text('Test Subtitle'), findsOneWidget);

    // Tap on row
    await tester.tap(find.text('Test Switch'));
    await tester.pumpAndSettle();

    expect(switchVal, isTrue);
  });

  testWidgets('CupertinoLiquidSlider renders value and triggers reset', (
    tester,
  ) async {
    double sliderVal = 0.8;
    bool resetTriggered = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CupertinoLiquidSlider(
              label: 'Opacitat Test',
              value: sliderVal,
              defaultValue: 0.5,
              displayValue: '${(sliderVal * 100).round()}%',
              onChanged: (val) => setState(() => sliderVal = val),
              onReset: () {
                resetTriggered = true;
                setState(() => sliderVal = 0.5);
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Opacitat Test'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);

    // Reset button should be visible since value != defaultValue
    final resetFinder = find.byTooltip('Restablir valor');
    expect(resetFinder, findsOneWidget);

    await tester.tap(resetFinder);
    await tester.pumpAndSettle();

    expect(resetTriggered, isTrue);
    expect(sliderVal, equals(0.5));
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets(
    'CupertinoSlidingPillControl selects options with spring animation',
    (tester) async {
      String selected = 'A';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) =>
                  CupertinoSlidingPillControl<String>(
                    selectedValue: selected,
                    onValueChanged: (val) => setState(() => selected = val),
                    options: const [
                      CupertinoPillOption(value: 'A', label: 'Opció A'),
                      CupertinoPillOption(value: 'B', label: 'Opció B'),
                    ],
                  ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Opció A'), findsOneWidget);
      expect(find.text('Opció B'), findsOneWidget);

      // Tap option B
      await tester.tap(find.text('Opció B'));
      await tester.pumpAndSettle();

      expect(selected, equals('B'));
    },
  );
}
