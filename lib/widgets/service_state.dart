import 'package:flutter/material.dart';

import 'khidma_design.dart';
import 'page_refresh.dart';

class ServiceState extends StatelessWidget {
  const ServiceState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title, message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => RefreshContent(
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: context.khidma.softGreen,
                child: Icon(icon, color: context.khidma.primary, size: 26),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
              ),
              if (onAction != null && actionLabel != null) ...[
                const SizedBox(height: 16),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Also shown when a service opens from Explore outside the tab bar.
class ServiceBackButton extends StatelessWidget {
  const ServiceBackButton({super.key});
  @override
  Widget build(BuildContext context) => Navigator.canPop(context)
      ? Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton.filledTonal(
            tooltip: 'Back',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        )
      : const SizedBox.shrink();
}

/// Keeps subscriptions stable across rebuilds and offers explicit recovery.
class RecoverableStreamBuilder<T> extends StatefulWidget {
  const RecoverableStreamBuilder({
    super.key,
    required this.createStream,
    required this.builder,
    this.errorMessage = 'Check your connection and try again.',
  });
  final Stream<T> Function() createStream;
  final AsyncWidgetBuilder<T> builder;
  final String errorMessage;
  @override
  State<RecoverableStreamBuilder<T>> createState() =>
      _RecoverableStreamBuilderState<T>();
}

class _RecoverableStreamBuilderState<T>
    extends State<RecoverableStreamBuilder<T>> {
  int _generation = 0;
  @override
  Widget build(BuildContext context) => RefreshStreamBuilder<T>(
    streamKey: _generation,
    createStream: widget.createStream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ServiceState(
          icon: Icons.wifi_off_rounded,
          title: 'Unable to load',
          message: widget.errorMessage,
          actionLabel: 'Try again',
          onAction: () => setState(() => _generation++),
        );
      }
      return widget.builder(context, snapshot);
    },
  );
}
