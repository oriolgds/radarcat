import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/presentation/screens/social_media_screen.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (methodCall) async {
      return null;
    });
  });

  Widget buildTestApp() {
    return const MaterialApp(
      home: SocialMediaScreen(),
    );
  }

  testWidgets('SocialMediaScreen renders header, hero card, and official channels', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    // Verify Title
    expect(find.text('Comunitat & Xarxes'), findsOneWidget);

    // Verify Telegram Hero Card is prominent
    expect(find.text('CANAL PRINCIPAL'), findsOneWidget);
    expect(find.text('Actiu 24/7'), findsOneWidget);
    expect(find.text('Bot de RadarCAT'), findsOneWidget);
    expect(find.text(SocialMediaScreen.telegramBotHandle), findsOneWidget);
    expect(find.text('Obrir Bot a Telegram'), findsOneWidget);
    expect(find.text(SocialMediaScreen.telegramBotShortUrl), findsWidgets);

    // Verify Step Flow
    expect(find.text('Fes una fotografia o vídeo'), findsOneWidget);
    expect(find.text('Envia-la directament al bot'), findsOneWidget);
    expect(find.text('La publiquem a les xarxes'), findsOneWidget);

    // Verify Social Networks Section
    expect(find.text('XARXES SOCIALS OFICIALS'), findsOneWidget);
    expect(find.text('Instagram'), findsOneWidget);
    expect(find.text(SocialMediaScreen.instagramHandle), findsOneWidget);
    expect(find.text('X (Twitter)'), findsOneWidget);
    expect(find.text(SocialMediaScreen.twitterHandle), findsOneWidget);

    // Verify Collaboration guidelines
    expect(find.text('COM COL·LABORAR'), findsOneWidget);
    expect(find.text('Indica municipi o comarca'), findsOneWidget);
    expect(find.text('Hora aproximada'), findsOneWidget);
    expect(find.text('Autor i menció'), findsOneWidget);
    expect(find.text('Seguretat davant de tot'), findsOneWidget);
  });

  testWidgets('Tapping copy button copies short link and shows feedback', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    // Tap top bar link copy button
    final linkButton = find.byIcon(CupertinoIcons.link);
    expect(linkButton, findsOneWidget);

    await tester.tap(linkButton);
    await tester.idle();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Glass toast notification is triggered (the Material SnackBar was
    // replaced by GlassToast in the liquid-crystal polish).
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('copiat al porta-retalls'), findsOneWidget);

    // Let the toast hold + auto-dismiss so no timer is left pending.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('LiquidPageRoute pushes SocialMediaScreen smoothly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    LiquidPageRoute(
                      builder: (_) => const SocialMediaScreen(),
                    ),
                  );
                },
                child: const Text('Open Social Media'),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Open Social Media'), findsOneWidget);
    await tester.tap(find.text('Open Social Media'));
    await tester.pumpAndSettle();

    expect(find.text('Comunitat & Xarxes'), findsOneWidget);
    expect(find.text('Bot de RadarCAT'), findsOneWidget);
  });
}
