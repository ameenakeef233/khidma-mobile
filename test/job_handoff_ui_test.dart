import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/job_handoff_service.dart';
import 'package:fyptest/widgets/job_handoff_chat_card.dart';
import 'package:fyptest/widgets/job_handoff_widgets.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/pages/community_page.dart';

import 'carpool_service_test.dart' show clientFor;

class FixtureHandoffs extends JobHandoffService {
  FixtureHandoffs(
    SupabaseClient client, {
    this.incoming = true,
    this.driver = true,
  }) : super(client: client);
  final bool incoming, driver;
  String status = 'pending';
  final actions = <String>[];
  final offers = <String>[];
  @override
  String get userId => 'me';
  @override
  bool get inDriverMode => driver;
  @override
  Stream<List<JobHandoff>> watchMine() => Stream.value([
    JobHandoff(
      id: 'offer',
      kind: 'transport',
      jobId: 'job',
      fromDriverId: incoming ? 'other' : 'me',
      toDriverId: incoming ? 'me' : 'other',
      pickup: 'Campus',
      destination: 'Town',
      fare: 8,
      status: status,
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      fromName: 'Aisyah',
      toName: 'Adam',
    ),
  ]);
  @override
  Future<String> respond(String id, String action) async {
    actions.add(action);
    status = action == 'accept'
        ? 'accepted'
        : action == 'cancel'
        ? 'cancelled'
        : 'declined';
    return status;
  }

  @override
  Future<List<Map<String, dynamic>>> candidates(
    String kind,
    String jobId,
  ) async => [
    {'id': 'driver-a', 'name': 'Aisyah', 'is_active': true},
    {'id': 'driver-b', 'name': 'Adam', 'is_active': false},
  ];
  @override
  Future<String> offer(String kind, String jobId, String toDriverId) async {
    offers.add(toDriverId);
    return 'offer';
  }
}

void main() {
  late SupabaseClient client;
  setUp(() async {
    client = await clientFor(
      (_) async => throw StateError('No network expected'),
    );
  });
  tearDown(() async => client.dispose());
  testWidgets(
    'receiving driver explicitly accepts; original responsibility is explained',
    (tester) async {
      final service = FixtureHandoffs(client);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: Scaffold(
            body: JobHandoffChatCard(
              offer: (await service.watchMine().first).single,
              service: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Accept to take responsibility'),
        findsOneWidget,
      );
      expect(service.actions, isEmpty);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(service.actions, ['accept']);
      expect(find.text('Accepted'), findsOneWidget);
      expect(find.text('Open assigned job'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('normal mode disables taking over and still allows decline', (
    tester,
  ) async {
    final service = FixtureHandoffs(client, driver: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JobHandoffChatCard(
            offer: (await service.watchMine().first).single,
            service: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Accept'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(service.actions, ['decline']);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('driver selection does not send until explicitly confirmed', (
    tester,
  ) async {
    final service = FixtureHandoffs(client);
    String? chat;
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: Scaffold(
          body: JobHandoffButton(
            kind: 'transport',
            jobId: 'job',
            service: service,
            onOpenChat: (id, name) => chat = id,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Hand over to another driver'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Send handover request'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Aisyah'));
    await tester.pump();
    expect(service.offers, isEmpty);
    await tester.tap(find.text('Send handover request'));
    await tester.pumpAndSettle();
    expect(service.offers, ['driver-a']);
    expect(chat, 'driver-a');
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('picker and driver-change notice fit narrow large-text screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FixtureHandoffs(client);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const DriverChangedNotice(),
                JobHandoffButton(
                  kind: 'transport',
                  jobId: 'job',
                  service: service,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Hand over to another driver'));
    await tester.tap(find.text('Hand over to another driver'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byType(TextField),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('outgoing handover can be cancelled directly in its chat card', (
    tester,
  ) async {
    final service = FixtureHandoffs(client, incoming: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JobHandoffChatCard(
            offer: (await service.watchMine().first).single,
            service: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Accept'), findsNothing);
    expect(find.textContaining('You keep this job until'), findsOneWidget);
    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();
    expect(service.actions, ['cancel']);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Cancel request'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'handover payload renders actionable card inside the personal chat message',
    (tester) async {
      final service = FixtureHandoffs(client);
      final message = <String, dynamic>{
        'sender_id': 'other',
        'handoff': {
          'id': 'offer',
          'job_kind': 'transport',
          'job_id': 'job',
          'from_driver_id': 'other',
          'to_driver_id': 'me',
          'pickup_name': 'Campus',
          'destination_name': 'Town',
          'fare': 8,
          'status': 'pending',
          'expires_at': DateTime.now()
              .add(const Duration(minutes: 10))
              .toIso8601String(),
        },
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CampusMessage(
                message: message,
                mine: false,
                circle: false,
                handoffService: service,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JobHandoffChatCard), findsOneWidget);
      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();
      expect(service.actions, ['decline']);
      expect(find.text('Rejected'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('handover chat card fits narrow screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FixtureHandoffs(client);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: JobHandoffChatCard(
              offer: (await service.watchMine().first).single,
              service: service,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reject'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
