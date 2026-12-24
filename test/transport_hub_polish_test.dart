import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/pages/transport_hub_page.dart';
import 'package:fyptest/widgets/transport_popular_places.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'destination_journey_test.dart' show Pool, Places, Matches, upcoming;
import 'profile_marketplace_polish_test.dart'
    show initializePolishBackend, polishWidgets;
import 'transport_dashboard_content_test.dart' show PopularPlacesFixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializePolishBackend();
    final fonts = Platform.environment['KHIDMA_MOBILE_PREVIEW_FONTS'];
    if (fonts != null) {
      for (final font in [
        ('Roboto', 'Roboto-Regular.ttf'),
        ('MaterialIcons', 'MaterialIcons-Regular.otf'),
      ]) {
        final loader = FontLoader(font.$1)
          ..addFont(
            File('$fonts/${font.$2}').readAsBytes().then(ByteData.sublistView),
          );
        await loader.load();
      }
    }
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> capture(WidgetTester tester, String name) async {
    final directory = Platform.environment['KHIDMA_MOBILE_PREVIEW_DIR'];
    if (directory == null) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('transport-preview')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File('$directory/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> revealFareHeader(WidgetTester tester) async {
    final title = find.text('Fare estimate');
    for (
      var attempt = 0;
      attempt < 12 && title.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      final y = title.evaluate().isEmpty ? 1000.0 : tester.getCenter(title).dy;
      await tester.drag(
        find.byType(Scrollable).first,
        Offset(0, y < 80 ? 160 : -160),
      );
      await tester.pumpAndSettle();
    }
    expect(title.hitTestable(), findsOneWidget);
  }

  for (final large in [false, true]) {
    polishWidgets(
      'Transport prioritises destination search, keeps service actions compact and preserves the fare tool: large=$large',
      (tester) async {
        tester.view.physicalSize = Size(large ? 320 : 390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var theme = large ? KhidmaTheme.dark() : KhidmaTheme.light();
        if (Platform.environment['KHIDMA_MOBILE_PREVIEW_FONTS'] != null) {
          theme = theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
            appBarTheme: theme.appBarTheme.copyWith(
              titleTextStyle: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            textButtonTheme: TextButtonThemeData(
              style: theme.textButtonTheme.style?.copyWith(
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700),
                ),
              ),
            ),
          );
        }
        final service = Pool()
          ..source = () => Stream.value([
            upcoming('Bus station', minutes: 45),
            upcoming('Town centre', minutes: 90),
          ]);
        var privateRides = 0, pools = 0, deliveries = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
              child: child!,
            ),
            home: RepaintBoundary(
              key: const ValueKey('transport-preview'),
              child: TransportHubPage(
                carpoolService: service,
                placesService: Places(),
                matchService: Matches((_) async => []),
                onSolo: (_) => privateRides++,
                onCarpool: () => pools++,
                onDelivery: () => deliveries++,
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Where to?')).dy,
          lessThan(tester.getTopLeft(find.text('Choose a service')).dy),
        );
        if (!large) {
          expect(
            tester.getSize(find.byType(TransportServiceOptions)).height,
            lessThan(220),
          );
        }
        await capture(tester, large ? 'transport-large' : 'transport');
        for (final title in ['Private Ride', 'Carpool', 'Delivery']) {
          await tester.ensureVisible(find.text(title));
          await tester.pumpAndSettle();
          await tester.tap(find.text(title));
        }
        expect([privateRides, pools, deliveries], [1, 1, 1]);
        await revealFareHeader(tester);
        expect(find.byType(Slider), findsNothing);
        await tester.tap(find.text('Fare estimate'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(Slider));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Slider), const Offset(70, 0));
        await tester.pumpAndSettle();
        final value = tester.widget<Slider>(find.byType(Slider)).value;
        expect(value, greaterThan(3));
        await revealFareHeader(tester);
        await tester.tap(find.text('Fare estimate').hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(Slider), findsNothing);
        await revealFareHeader(tester);
        await tester.tap(find.text('Fare estimate').hitTestable());
        await tester.pumpAndSettle();
        expect(tester.widget<Slider>(find.byType(Slider)).value, value);
        expect(tester.takeException(), isNull);
      },
    );
  }

  polishWidgets(
    'popular destinations can be expanded and still pass exact saved coordinates',
    (tester) async {
      SelectedLocation? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: TransportPopularPlaces(
                collapsible: true,
                service: PopularPlacesFixture(),
                onSelect: (place) => selected = place,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bus station'), findsNothing);
      await tester.tap(find.text('Popular destinations'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bus station'));
      expect(selected?.name, 'Bus station');
      expect(selected?.latitude, 2.23);
      expect(selected?.longitude, 102.45);
      expect(tester.takeException(), isNull);
    },
  );
}
