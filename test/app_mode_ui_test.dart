import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/widgets/app_mode_host.dart';
import 'package:fyptest/widgets/app_overlay.dart';
import 'package:fyptest/widgets/driver_work_panel.dart';

import 'app_mode_test.dart' show reply, updatedUser;
import 'carpool_service_test.dart' show clientFor;

void main() {
  testWidgets(
    'account menu switches mode from pushed pages without a global bar',
    (tester) async {
      final client = (await tester.runAsync(
        () => clientFor((request) async {
          if (request.method == 'GET') return reply(request, {'role': 2});
          if (request.method == 'PUT') {
            return reply(request, updatedUser(request));
          }
          return reply(request, <Object>[]);
        }),
      ))!;
      addTearDown(client.dispose);
      final service = AppModeService(client: client);
      addTearDown(service.dispose);
      await tester.runAsync(service.load);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: appNavigatorKey,
          builder: (context, child) =>
              AppModeHost(service: service, child: child!),
          home: ListenableBuilder(
            listenable: service,
            builder: (context, _) => Scaffold(
              appBar: AppBar(actions: const [AccountModeButton()]),
              body: Column(
                children: [
                  Text(service.isDriverMode ? 'Work home' : 'Campus home'),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(actions: const [AccountModeButton()]),
                          body: const Text('Nested checkout'),
                        ),
                      ),
                    ),
                    child: const Text('Open details'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Normal'), findsNothing);
      expect(find.text('One account'), findsNothing);
      await tester.tap(find.text('Open details'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nested checkout'), findsOneWidget);
      await tester.tap(find.byTooltip('Account & mode'));
      await tester.pumpAndSettle();
      expect(find.text('Your account'), findsOneWidget);
      await tester.tap(find.text('Job'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(service.mode, AppMode.driver);
      expect(find.text('Nested checkout'), findsNothing);
      expect(find.text('Work home'), findsOneWidget);
      expect(appNavigatorKey.currentState!.canPop(), false);
      await tester.tap(find.byTooltip('Account & mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Normal'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Campus home'), findsOneWidget);
      expect(service.canDrive, true);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'switch and work panel fit a narrow phone at text scale $scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final selections = <AppMode>[];
        var jobsOpened = false;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 740),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: ModeSwitcher(
                          mode: AppMode.normal,
                          onChanged: selections.add,
                        ),
                      ),
                      DriverWorkPanel(
                        onJobs: () => jobsOpened = true,
                        onEarnings: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Job'));
        expect(selections, [AppMode.driver]);
        await tester.ensureVisible(find.text('Find available jobs'));
        await tester.tap(find.text('Find available jobs'));
        expect(jobsOpened, true);
        expect(find.text('Book a ride'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
