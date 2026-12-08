import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:radarcat/presentation/widgets/cupertino_glass.dart';

void main() {
  testWidgets('reset gem appears when value differs from default', (
    tester,
  ) async {
    var resetCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CupertinoLiquidSlider(
                value: 0.5,
                defaultValue: 0.25,
                onChanged: (_) {},
                onReset: () => resetCount++,
                displayValueFormatter: (v) => '${(v * 100).round()}%',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('slider-reset')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('slider-reset')));
    await tester.pumpAndSettle();
    expect(resetCount, 1);
  });

  testWidgets('gem hidden when value equals default', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CupertinoLiquidSlider(
            value: 0.25,
            defaultValue: 0.25,
            onChanged: (_) {},
            onReset: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('slider-reset')), findsNothing);
  });
}
