import 'dart:async';

import 'package:flutter/material.dart';

/// Shares one pull gesture across the data sections on a page.
class PageRefresh extends StatefulWidget {
  const PageRefresh({super.key, required this.child, this.onRefresh});
  final Widget child;
  final Future<void> Function()? onRefresh;

  static RefreshRegistry? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RefreshScope>()?.registry;

  @override
  State<PageRefresh> createState() => _PageRefreshState();
}

class _PageRefreshState extends State<PageRefresh> {
  final registry = RefreshRegistry();
  RefreshRegistry? _parent;
  VoidCallback? _unregister;
  Future<void> _refreshOwnData() async => widget.onRefresh?.call();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final parent = PageRefresh.maybeOf(context);
    if (parent != _parent) {
      _unregister?.call();
      _parent = parent;
      _unregister = parent?.register(_refreshOwnData);
    }
  }

  @override
  void dispose() {
    _unregister?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Sections such as an order list can also be used inside a larger page.
    if (PageRefresh.maybeOf(context) != null) return widget.child;
    return _RefreshScope(
      registry: registry,
      child: RefreshIndicator(
        notificationPredicate: (notification) =>
            notification.metrics.axis == Axis.vertical,
        onRefresh: () => registry.refresh(widget.onRefresh),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            physics: AlwaysScrollableScrollPhysics(
              parent: ScrollConfiguration.of(context).getScrollPhysics(context),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _RefreshScope extends InheritedWidget {
  const _RefreshScope({required this.registry, required super.child});
  final RefreshRegistry registry;
  @override
  bool updateShouldNotify(_RefreshScope oldWidget) =>
      oldWidget.registry != registry;
}

class RefreshRegistry {
  final _tasks = <Future<void> Function()>{};
  Future<void>? _running;
  VoidCallback register(Future<void> Function() refresh) {
    _tasks.add(refresh);
    return () => _tasks.remove(refresh);
  }

  Future<void> refresh([Future<void> Function()? pageTask]) {
    return _running ??= _refresh(pageTask).whenComplete(() => _running = null);
  }

  Future<void> _refresh(Future<void> Function()? pageTask) async {
    final tasks = [..._tasks];
    if (pageTask != null) tasks.add(pageTask);
    await Future.wait(
      tasks.map((task) async {
        try {
          await task().timeout(const Duration(seconds: 20));
        } catch (_) {
          // Each data section owns its visible error and retry state.
        }
      }),
    );
  }
}

/// Gives a full-page empty/error/loading state a pullable viewport. Embedded
/// states stay unscrollable and let their parent list handle the gesture.
class RefreshContent extends StatelessWidget {
  const RefreshContent({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.hasBoundedHeight
        ? CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
          )
        : child,
  );
}

/// Reconnects a read stream on pull and waits for its first response. The
/// builder stays mounted, so filters, search fields and draft input survive.
class RefreshStreamBuilder<T> extends StatefulWidget {
  const RefreshStreamBuilder({
    super.key,
    required this.createStream,
    required this.builder,
    this.streamKey,
    this.initialData,
    this.pauseWhenHidden = false,
  });
  final Stream<T> Function() createStream;
  final AsyncWidgetBuilder<T> builder;
  final Object? streamKey;
  final T? initialData;
  final bool pauseWhenHidden;
  @override
  State<RefreshStreamBuilder<T>> createState() =>
      _RefreshStreamBuilderState<T>();
}

class _RefreshStreamBuilderState<T> extends State<RefreshStreamBuilder<T>> {
  RefreshRegistry? _registry;
  VoidCallback? _unregister;
  Stream<T>? _stream;
  Completer<void>? _response;
  bool _active = false;
  Object? _refreshError;

  void _finish() {
    if (_response?.isCompleted == false) _response!.complete();
  }

  Stream<T> _connect() {
    _refreshError = null;
    var received = false;
    final response = _response;
    void responded() {
      if (response?.isCompleted == false) response!.complete();
      if (mounted && identical(response, _response) && _refreshError != null) {
        setState(() => _refreshError = null);
      }
    }

    try {
      return widget.createStream().transform(
        StreamTransformer<T, T>.fromHandlers(
          handleData: (data, sink) {
            received = true;
            responded();
            sink.add(data);
          },
          handleError: (Object error, StackTrace stack, sink) {
            received = true;
            responded();
            sink.addError(error, stack);
          },
          handleDone: (sink) {
            responded();
            if (!received) sink.addError(StateError('No response received.'));
            sink.close();
          },
        ),
      );
    } catch (error, stack) {
      responded();
      return Stream<T>.error(error, stack);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final registry = PageRefresh.maybeOf(context);
    if (registry != _registry) {
      _unregister?.call();
      _registry = registry;
      _unregister = registry?.register(_refresh);
    }
    final active =
        !widget.pauseWhenHidden || TickerMode.valuesOf(context).enabled;
    if (active != _active) {
      _active = active;
      _finish();
      _stream = active ? _connect() : null;
    }
  }

  @override
  void didUpdateWidget(covariant RefreshStreamBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamKey != widget.streamKey && _active) {
      _finish();
      _stream = _connect();
    }
  }

  Future<void> _refresh() async {
    if (!mounted || !_active || !TickerMode.valuesOf(context).enabled) return;
    _finish();
    final response = _response = Completer<void>();
    setState(() => _stream = _connect());
    await response.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        if (mounted && identical(_response, response)) {
          setState(
            () => _refreshError = TimeoutException(
              'Refresh timed out. Try again.',
            ),
          );
        }
      },
    );
  }

  @override
  void dispose() {
    _finish();
    _unregister?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_active
      ? const SizedBox.shrink()
      : StreamBuilder<T>(
          stream: _stream,
          initialData: widget.initialData,
          builder: (context, snapshot) => widget.builder(
            context,
            _refreshError == null
                ? snapshot
                : AsyncSnapshot<T>.withError(
                    ConnectionState.active,
                    _refreshError!,
                  ),
          ),
        );
}

/// Registers data owned by a stateful section without recreating its controls.
mixin PageRefreshParticipant<T extends StatefulWidget> on State<T> {
  RefreshRegistry? _refreshRegistry;
  VoidCallback? _removeRefresh;
  Future<void> refreshData();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final registry = PageRefresh.maybeOf(context);
    if (registry != _refreshRegistry) {
      _removeRefresh?.call();
      _refreshRegistry = registry;
      _removeRefresh = registry?.register(refreshData);
    }
  }

  @override
  void dispose() {
    _removeRefresh?.call();
    super.dispose();
  }
}
