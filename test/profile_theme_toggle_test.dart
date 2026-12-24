import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/services/theme_service.dart';
import 'package:fyptest/widgets/campus_ui.dart';
import 'package:fyptest/widgets/khidma_design.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'profile_marketplace_polish_test.dart'
    show initializePolishBackend, polishWidgets;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final dark in [false, true]) {
    testWidgets(
      'Profile menu resolves its own surface and text despite inherited white tile styles: dark=$dark',
      (tester) async {
        final palette = KhidmaPalette(dark: dark);
        final theme = (dark ? KhidmaTheme.dark() : KhidmaTheme.light())
            .copyWith(
              listTileTheme: const ListTileThemeData(
                tileColor: Colors.white,
                textColor: Colors.white,
              ),
            );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: CampusGroup(
                children: [
                  ListTile(
                    title: Text('My Activity'),
                    subtitle: Text('Activity and purchases on this account'),
                  ),
                ],
              ),
            ),
          ),
        );
        final tile = tester.element(find.byType(ListTile));
        final resolved = ListTileTheme.of(tile);
        expect(resolved.tileColor, palette.card);
        expect(resolved.titleTextStyle!.color, palette.ink);
        expect(resolved.subtitleTextStyle!.color, palette.mutedInk);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text('My Activity'),
        );
        expect(paragraph.text.style!.color, palette.ink);
        final material = tester.widget<Material>(
          find
              .ancestor(
                of: find.byType(ListTile),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, palette.card);
        final ratio =
            (palette.ink.computeLuminance() + .05) /
            (palette.card.computeLuminance() + .05);
        expect(ratio > 1 ? ratio : 1 / ratio, greaterThan(4.5));
      },
    );
  }

  group('Full Profile appearance', () {
    setUpAll(() async {
      await initializePolishBackend(
        realtimeOptions: RealtimeClientOptions(
          // This suite exercises REST-backed profile UI, without a live socket.
          transport: (_, _) =>
              throw const SocketException('Offline UI fixture'),
          timeout: const Duration(milliseconds: 100),
          disconnectOnEmptyChannelsAfter: Duration.zero,
          connectionCloseTimeout: const Duration(milliseconds: 1),
        ),
      );
    });
    tearDownAll(() => Supabase.instance.dispose());

    for (final narrow in [false, true]) {
      polishWidgets(
        'Theme icon sits at the far right and toggles actual menu cards both ways: narrow=$narrow',
        (tester) async {
          if (narrow) {
            tester.view.physicalSize = const Size(320, 740);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
          }
          SharedPreferences.setMockInitialValues({
            ThemeService.preferenceKey: 'light',
          });
          await tester.runAsync(ThemeService.instance.load);
          await tester.pumpWidget(
            ListenableBuilder(
              listenable: ThemeService.instance,
              builder: (context, _) => MaterialApp(
                theme: KhidmaTheme.light(),
                darkTheme: KhidmaTheme.dark(),
                themeMode: ThemeService.instance.mode,
                home: const ProfilePage(),
              ),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pumpAndSettle();
          expect(find.text('Amir'), findsOneWidget);
          expect(find.byType(ThemeToggleButton), findsOneWidget);
          expect(find.text('Appearance'), findsNothing);
          expect(find.text('Settings'), findsNothing);
          expect(find.byType(PopupMenuButton<ThemeMode>), findsNothing);
          final appBar = tester.getRect(find.byType(AppBar));
          final icon = tester.getRect(find.byType(ThemeToggleButton));
          expect(
            appBar.right - icon.right,
            KhidmaLayout.pageInset,
          );

          for (final dark in [true, false]) {
            await tester.tap(
              find.byTooltip(
                dark ? 'Switch to dark mode' : 'Switch to light mode',
              ),
            );
            await tester.pumpAndSettle();
            final palette = KhidmaPalette(dark: dark);
            expect(
              ThemeService.instance.mode,
              dark ? ThemeMode.dark : ThemeMode.light,
            );
            expect(find.text('Amir'), findsOneWidget);
            await tester.scrollUntilVisible(
              find.text('My Activity'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            final menus = find.byType(CampusGroup);
            expect(menus, findsWidgets);
            for (final element in menus.evaluate()) {
              final surface = tester.widget<Material>(
                find
                    .descendant(
                      of: find.byWidget(element.widget),
                      matching: find.byType(Material),
                    )
                    .first,
              );
              expect(surface.color, palette.card);
            }
            final text = tester.renderObject<RenderParagraph>(
              find.text('My Activity'),
            );
            expect(text.text.style!.color, palette.ink);
            expect(
              (await SharedPreferences.getInstance()).getString(
                ThemeService.preferenceKey,
              ),
              dark ? 'dark' : 'light',
            );
            expect(tester.takeException(), isNull);
            tester
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position
                .jumpTo(0);
            await tester.pumpAndSettle();
          }
        },
      );
    }
  });
}
