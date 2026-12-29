import 'package:supabase_flutter/supabase_flutter.dart';

import 'profile_marketplace_polish_test.dart' show initializePolishBackend;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/pages/social_page.dart';
import 'package:fyptest/widgets/driver_job_hint.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/profile_identity_header.dart';

import 'community_profiles_test.dart' show ProfileCampus;
import 'profile_listings_test.dart' show Inventory;
import 'social_reputation_test.dart' show SocialFixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());
  const capture = bool.fromEnvironment('CAPTURE_PROFILE_UI');
  setUpAll(() async {
    if (!capture) return;
    final fonts = Platform.environment['KHIDMA_PREVIEW_FONT_DIR']!;
    for (final (family, file) in [
      ('Roboto', 'Roboto-Regular.ttf'),
      ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(
            File('$fonts/$file').readAsBytes().then(ByteData.sublistView),
          ))
          .load();
    }
  });
  for (final own in [false, true]) {
    for (final large in [false, true]) {
      testWidgets(
        '${own ? 'Own' : 'Public'} profile combines identity, stats and actions at ${large ? 'large' : 'normal'} text',
        (tester) async {
          final campus = ProfileCampus();
          final inventory = Inventory();
          final social = SocialFixture();
          final imageKey = GlobalKey();
          tester.view.physicalSize = Size(large ? 320 : 390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var edits = 0;
          final page = own
              ? Scaffold(
                  appBar: AppBar(title: const Text('My profile')),
                  body: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      ProfileIdentityCard(
                        name: 'Aina',
                        email: 'aina@example.invalid',
                        isDriver: large,
                        avatarUrl: null,
                        onTapAvatar: () {},
                        onEdit: () => edits++,
                        userId: 'me',
                        social: social,
                      ),
                    ],
                  ),
                )
              : PublicProfilePage(
                  userId: 'friend',
                  service: campus,
                  socialService: social,
                  marketplaceService: inventory,
                );
          var theme = large ? KhidmaTheme.dark() : KhidmaTheme.light();
          if (capture) {
            theme = theme.copyWith(
              textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
              appBarTheme: theme.appBarTheme.copyWith(
                titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(
                  fontFamily: 'Roboto',
                ),
              ),
              filledButtonTheme: FilledButtonThemeData(
                style: theme.filledButtonTheme.style?.copyWith(
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(
                      fontFamily: 'Roboto',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: theme.outlinedButtonTheme.style?.copyWith(
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(
                      fontFamily: 'Roboto',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            );
          }
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
                child: RepaintBoundary(key: imageKey, child: child!),
              ),
              home: page,
            ),
          );
          await tester.pumpAndSettle();
          final header = find.byType(ProfileIdentityHeader);
          expect(header, findsOneWidget);
          expect(find.text('Student'), findsNothing);
          expect(find.text('Student · Driver approved'), findsNothing);
          expect(
            find.descendant(of: header, matching: find.byTooltip('Driver')),
            own && !large ? findsNothing : findsOneWidget,
          );
          expect(find.text('Followers'), findsOneWidget);
          expect(find.text('Following'), findsOneWidget);
          expect(
            find.descendant(of: header, matching: find.text('Aina')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: header, matching: find.text('Followers')),
            findsOneWidget,
          );
          expect(find.text('Invite to group'), findsNothing);
          expect(find.text('Stay in touch'), findsNothing);
          expect(tester.takeException(), isNull);
          if (capture) {
            final boundary =
                imageKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 2);
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '${Platform.environment['KHIDMA_PREVIEW_DIR']!}/${own ? 'own' : 'public'}-${large ? 'large' : 'normal'}.png',
              ).writeAsBytes(data!.buffer.asUint8List());
              image.dispose();
            });
          }
          if (own) {
            await tester.ensureVisible(find.text('Edit profile'));
            await tester.tap(find.text('Edit profile'));
            expect(edits, 1);
          } else {
            expect(
              find.descendant(of: header, matching: find.text('Message')),
              findsOneWidget,
            );
            expect(
              find.descendant(of: header, matching: find.text('Follow')),
              findsOneWidget,
            );
          }
          await tester.ensureVisible(find.text('Followers'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Followers'));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<SocialPeoplePage>(find.byType(SocialPeoplePage))
                .owner,
            own ? 'me' : 'friend',
          );
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          await campus.changes.close();
          await inventory.changes.close();
          await social.updates.events.close();
        },
      );
    }
  }
  testWidgets(
    'Home job hint appears only for real jobs and disappears as they clear or fail',
    (tester) async {
      final sources = List.generate(
        5,
        (_) => StreamController<int>.broadcast(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DriverJobHint(
                  counts: sources.map((s) => s.stream).toList(),
                  onOpenJobs: () {},
                ),
                const Text('Home services'),
              ],
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(DriverJobHint)).height, 0);
      for (final s in sources) {
        s.add(0);
      }
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(DriverJobHint)).height, 0);
      sources[0].add(2);
      await tester.pumpAndSettle();
      expect(find.text('2 private ride requests'), findsOneWidget);
      sources[0].add(0);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(DriverJobHint)).height, 0);
      sources[3].add(1);
      await tester.pumpAndSettle();
      expect(find.text('Your ongoing jobs'), findsOneWidget);
      expect(find.text('1 delivery'), findsOneWidget);
      sources[3].addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(DriverJobHint)).height, 0);
      expect(find.text('No new job requests'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      for (final s in sources) {
        await s.close();
      }
    },
  );
}
