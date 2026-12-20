import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/widgets/page_refresh.dart';
import 'package:fyptest/widgets/service_state.dart';

void main() {
  Future<void> pull(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 420));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  for (final state in ['short', 'empty', 'error']) {
    testWidgets(
      'pull refresh re-queries a $state page and waits for the result',
      (tester) async {
        final reads = <StreamController<List<String>>>[];
        final search = TextEditingController(text: 'chosen filter');

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PageRefresh(
                child: RecoverableStreamBuilder<List<String>>(
                  createStream: () {
                    final c = StreamController<List<String>>();
                    reads.add(c);
                    return c.stream;
                  },
                  builder: (context, s) {
                    if (!s.hasData) {
                      return const RefreshContent(
                        child: Center(child: Text('Loading')),
                      );
                    }
                    if (s.data!.isEmpty) {
                      return const ServiceState(
                        icon: Icons.inbox_outlined,
                        title: 'Nothing yet',
                        message: 'Pull to check again.',
                      );
                    }
                    return ListView(
                      children: [
                        TextField(controller: search),
                        for (final text in s.data!) Text(text),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        if (state == 'error') {
          reads.first.addError(StateError('offline'));
        } else {
          reads.first.add(state == 'empty' ? [] : ['Old result']);
        }
        await tester.pumpAndSettle();
        await pull(tester);
        expect(reads, hasLength(2));
        expect(find.byType(RefreshProgressIndicator), findsOneWidget);
        reads.last.add(['New result']);
        await tester.pumpAndSettle();
        expect(find.text('New result'), findsOneWidget);
        expect(search.text, 'chosen filter');
        expect(find.byType(RefreshProgressIndicator), findsNothing);
        await tester.pumpWidget(const SizedBox());
        for (final c in reads) {
          unawaited(c.close());
        }
        search.dispose();
        await tester.pump();
      },
    );
  }
  testWidgets(
    'one page refresh waits for every section and ignores the previous stream',
    (tester) async {
      final reads = <List<StreamController<int>>>[[], []];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PageRefresh(
              child: ListView(
                children: [
                  for (var i = 0; i < 2; i++)
                    RecoverableStreamBuilder<int>(
                      createStream: () {
                        final c = StreamController<int>();
                        reads[i].add(c);
                        return c.stream;
                      },
                      builder: (_, s) => Text('section $i: ${s.data}'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      for (final group in reads) {
        group.first.add(1);
      }
      await tester.pumpAndSettle();
      var finished = false;
      final future = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh()
          .then((_) => finished = true);
      // An event from the old subscription before the rebuild cannot finish the pull.
      for (final group in reads) {
        group.first.add(2);
      }
      await tester.pump();
      expect(finished, false);
      reads[0].last.add(3);
      await tester.pump();
      expect(finished, false);
      reads[1].last.add(4);
      await tester.pumpAndSettle();
      await future;
      expect(finished, true);
      expect(reads.map((g) => g.length), [2, 2]);
      expect(find.text('section 0: 3'), findsOneWidget);
      expect(find.text('section 1: 4'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      for (final group in reads) {
        for (final c in group) {
          unawaited(c.close());
        }
      }
    },
  );
  testWidgets('refresh failure can recover by button or a subsequent pull', (
    tester,
  ) async {
    final reads = <StreamController<int>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PageRefresh(
            child: RecoverableStreamBuilder<int>(
              createStream: () {
                final c = StreamController<int>();
                reads.add(c);
                return c.stream;
              },
              builder: (_, s) => ListView(children: [Text('value ${s.data}')]),
            ),
          ),
        ),
      ),
    );
    reads.first.add(1);
    await tester.pumpAndSettle();
    await pull(tester);
    reads.last.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to load'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    reads.last.add(2);
    await tester.pumpAndSettle();
    expect(find.text('value 2'), findsOneWidget);
    await pull(tester);
    reads.last.add(3);
    await tester.pumpAndSettle();
    expect(find.text('value 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    for (final c in reads) {
      unawaited(c.close());
    }
  });
  testWidgets(
    'leaving during refresh completes it and does not update disposed state',
    (tester) async {
      final reads = <StreamController<int>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PageRefresh(
              child: RefreshStreamBuilder<int>(
                createStream: () {
                  final c = StreamController<int>();
                  reads.add(c);
                  return c.stream;
                },
                builder: (_, s) => ListView(children: [Text('${s.data}')]),
              ),
            ),
          ),
        ),
      );
      reads.first.add(1);
      await tester.pumpAndSettle();
      final future = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await future;
      expect(tester.takeException(), isNull);
      for (final c in reads) {
        unawaited(c.close());
      }
    },
  );
  testWidgets(
    'a timed-out refresh shows retry and recovers when the response arrives',
    (tester) async {
      final reads = <StreamController<int>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PageRefresh(
              child: RecoverableStreamBuilder<int>(
                createStream: () {
                  final c = StreamController<int>();
                  reads.add(c);
                  return c.stream;
                },
                builder: (_, s) =>
                    ListView(children: [Text('value ${s.data}')]),
              ),
            ),
          ),
        ),
      );
      reads.first.add(1);
      await tester.pumpAndSettle();
      final future = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pump();
      await tester.pump(const Duration(seconds: 21));
      await future;
      await tester.pump();
      expect(find.text('Unable to load'), findsOneWidget);
      reads.last.add(2);
      await tester.pumpAndSettle();
      expect(find.text('value 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      for (final c in reads) {
        unawaited(c.close());
      }
    },
  );
  testWidgets('a stream ending without a response offers recovery', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PageRefresh(
            child: RecoverableStreamBuilder<int>(
              createStream: () => const Stream<int>.empty(),
              builder: (_, s) => const Text('Waiting'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to load'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
  testWidgets(
    'hidden sections do not reload and nested sections share one indicator',
    (tester) async {
      var visible = 0, hidden = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PageRefresh(
              child: ListView(
                children: [
                  PageRefresh(
                    child: RefreshStreamBuilder<int>(
                      createStream: () {
                        visible++;
                        return Stream.value(visible);
                      },
                      builder: (_, s) => Text('${s.data}'),
                    ),
                  ),
                  TickerMode(
                    enabled: false,
                    child: RefreshStreamBuilder<int>(
                      pauseWhenHidden: true,
                      createStream: () {
                        hidden++;
                        return Stream.value(hidden);
                      },
                      builder: (_, s) => Text('hidden ${s.data}'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RefreshIndicator), findsOneWidget);
      await pull(tester);
      await tester.pumpAndSettle();
      expect(visible, 2);
      expect(hidden, 0);
    },
  );
}
