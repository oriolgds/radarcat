import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';

void main() {
  group('Synchronized LiquidPageRoute & SecondaryAnimation', () {
    testWidgets(
      'forward and reverse LiquidPageRoute transitions synchronize incoming and outgoing pages',
      (tester) async {
        double? outgoingSecondaryValue;
        double? incomingPrimaryValue;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                final secAnim = ModalRoute.of(context)?.secondaryAnimation;
                return Scaffold(
                  body: AnimatedBuilder(
                    animation: secAnim ?? kAlwaysDismissedAnimation,
                    builder: (context, child) {
                      outgoingSecondaryValue = secAnim?.value;
                      return Center(
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              LiquidPageRoute(
                                direction: AxisDirection.left,
                                builder: (ctx) {
                                  final anim = ModalRoute.of(ctx)?.animation;
                                  return Scaffold(
                                    body: AnimatedBuilder(
                                      animation: anim ?? kAlwaysCompleteAnimation,
                                      builder: (ctx, _) {
                                        incomingPrimaryValue = anim?.value;
                                        return Center(
                                          child: ElevatedButton(
                                            onPressed: () =>
                                                Navigator.of(ctx).maybePop(),
                                            child: const Text('Radar'),
                                          ),
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                          child: const Text('Predicció'),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        );

        // Initial state: Radar is active, secondaryAnimation is 0.0
        expect(find.text('Predicció'), findsOneWidget);
        expect(outgoingSecondaryValue, 0.0);

        // Tap Predicció to start forward transition
        await tester.tap(find.text('Predicció'));
        await tester.pump();

        // Mid-transition (220ms of 440ms)
        await tester.pump(const Duration(milliseconds: 220));
        expect(incomingPrimaryValue, isNotNull);
        expect(incomingPrimaryValue!, greaterThan(0.0));
        expect(incomingPrimaryValue!, lessThan(1.0));

        // Finish forward transition
        await tester.pumpAndSettle();
        expect(find.text('Radar'), findsOneWidget);
        expect(incomingPrimaryValue, 1.0);

        // Tap Radar to start reverse transition
        await tester.tap(find.text('Radar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        expect(incomingPrimaryValue!, greaterThan(0.0));
        expect(incomingPrimaryValue!, lessThan(1.0));

        // Finish reverse transition
        await tester.pumpAndSettle();
        expect(find.text('Predicció'), findsOneWidget);
        expect(incomingPrimaryValue!, lessThan(0.1));
      },
    );

    testWidgets(
      'LiquidPageRoute respects MediaQuery.disableAnimations',
      (tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          LiquidPageRoute(
                            builder: (_) => const Scaffold(
                              body: Center(child: Text('PredictionPage')),
                            ),
                          ),
                        );
                      },
                      child: const Text('Go'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Go'));
        await tester.pumpAndSettle();
        expect(find.text('PredictionPage'), findsOneWidget);
      },
    );
  });
}
