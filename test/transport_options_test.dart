import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/pages/transport_hub_page.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

void main() {
  for (final width in [320.0, 390.0, 1000.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'all three Transport choices have equal prominence and work at width $width, text $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final opened = <String>[];
          await tester.pumpWidget(
            MaterialApp(
              theme: KhidmaTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: TransportServiceOptions(
                      onSolo: () => opened.add('solo'),
                      onCarpool: () => opened.add('carpool'),
                      onDelivery: () => opened.add('delivery'),
                    ),
                  ),
                ),
              ),
            ),
          );
          final sizes = [
            for (final name in ['solo', 'carpool', 'delivery'])
              tester.getSize(find.byKey(ValueKey('transport-$name'))),
          ];
          expect(sizes.map((size) => size.width).toSet(), hasLength(1));
          if (scale == 1 && width >= 390) {
            expect(sizes.map((size) => size.height).toSet(), hasLength(1));
          }
          for (final title in ['Private Ride', 'Carpool', 'Delivery']) {
            await tester.ensureVisible(find.text(title));
            await tester.pumpAndSettle();
            await tester.tap(find.text(title));
          }
          expect(opened, ['solo', 'carpool', 'delivery']);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
