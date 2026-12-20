import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/navigation/main_navigation.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/widgets/app_mode_host.dart';
import 'package:fyptest/widgets/app_overlay.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'app_mode_test.dart' show reply, updatedUser;
import 'carpool_service_test.dart' show clientFor;

void main() {
  for (final approved in [false, true]) {
    testWidgets(
      'Profile tap opens Profile and hold ${approved ? 'opens persona choices and switches both ways' : 'keeps an unapproved account in Normal mode'}',
      (tester) async {
        final client = (await tester.runAsync(
          () => clientFor((request) async {
            if (request.method == 'GET') {
              return reply(request, {'role': approved ? 2 : 1});
            }
            if (request.method == 'PUT') {
              return reply(request, updatedUser(request));
            }
            return reply(request, <Object>[]);
          }),
        ))!;
        addTearDown(client.dispose);
        final mode = AppModeService(client: client);
        addTearDown(mode.dispose);
        await tester.runAsync(mode.load);
        var selected = 0, taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: KhidmaTheme.light(),
            navigatorKey: appNavigatorKey,
            builder: (context, child) =>
                AppModeHost(service: mode, child: child!),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Text('Tab $selected'),
                bottomNavigationBar: MainNavigationBar(
                  isDriver: mode.isDriverMode,
                  selectedIndex: selected,
                  onSelected: (index) => setState(() {
                    selected = index;
                    taps++;
                  }),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Holding the unselected icon must not also select Profile.
        await tester.longPress(find.byIcon(Icons.person_outline).hitTestable());
        await tester.pumpAndSettle();
        expect(taps, 0);
        expect(
          find.text('Your account'),
          approved ? findsOneWidget : findsNothing,
        );
        if (approved) {
          await tester.tap(find.text('Job'));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pumpAndSettle();
          expect(mode.isDriverMode, true);
          expect(find.text('Your account'), findsNothing);
        }
        await tester.tap(find.byKey(const ValueKey('profile-navigation')));
        await tester.pumpAndSettle();
        expect(selected, 4);
        expect(taps, 1);
        expect(find.text('Tab 4'), findsOneWidget);
        // The same hold gesture also works on the selected Profile icon.
        await tester.longPress(find.byIcon(Icons.person).hitTestable());
        await tester.pumpAndSettle();
        expect(taps, 1);
        if (approved) {
          expect(find.text('Your account'), findsOneWidget);
          await tester.tap(find.text('Normal'));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pumpAndSettle();
          expect(mode.mode, AppMode.normal);
        } else {
          expect(find.text('Your account'), findsNothing);
          expect(mode.mode, AppMode.normal);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
