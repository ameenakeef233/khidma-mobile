import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../services/campus_service.dart';
import '../services/navigation_attention_service.dart';

/// Acknowledge content only after it appears in the active route and viewport.
/// The backend remembers item IDs permanently; payment alerts are excluded.
class AttentionViewed extends StatefulWidget {
  const AttentionViewed({
    super.key,
    required this.kind,
    required this.id,
    required this.child,
    this.service,
  });
  final String kind, id;
  final Widget child;
  final NavigationAttentionService? service;
  @override
  State<AttentionViewed> createState() => _AttentionViewedState();
}

class _AttentionViewedState extends State<AttentionViewed> {
  bool saving = false, seen = false, scheduled = false;
  final _positions = <ScrollPosition>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final position in _positions) {
      position.removeListener(_schedule);
    }
    _positions.clear();
    context.visitAncestorElements((element) {
      if (element is StatefulElement && element.state is ScrollableState) {
        _positions.add((element.state as ScrollableState).position);
      }
      return true;
    });
    for (final position in _positions) {
      position.addListener(_schedule);
    }
  }

  @override
  void didUpdateWidget(covariant AttentionViewed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind || oldWidget.id != widget.id) {
      seen = false;
    }
  }

  @override
  void dispose() {
    for (final position in _positions) {
      position.removeListener(_schedule);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Establish dependencies so returning to this route/tab checks visibility.
    TickerMode.valuesOf(context).enabled;
    ModalRoute.of(context)?.isCurrent;
    _schedule();
    return widget.child;
  }

  void _schedule() {
    if (scheduled || saving || seen || !mounted || widget.kind.isEmpty) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (mounted) _acknowledge();
    });
  }

  Future<void> _acknowledge() async {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final bounds = box.localToGlobal(Offset.zero) & box.size;
    var viewport = Offset.zero & MediaQuery.sizeOf(context);
    context.visitAncestorElements((element) {
      if (element is RenderObjectElement) {
        final render = element.renderObject;
        if (render is RenderAbstractViewport && render is RenderBox) {
          final viewportBox = render as RenderBox;
          if (viewportBox.hasSize) {
            viewport = viewport.intersect(
              viewportBox.localToGlobal(Offset.zero) & viewportBox.size,
            );
          }
        }
      }
      return true;
    });
    if (viewport.isEmpty || !bounds.overlaps(viewport)) return;
    if (seen ||
        saving ||
        !(CampusService.enabled || widget.service != null) ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    saving = true;
    final kind = widget.kind, id = widget.id;
    try {
      await (widget.service ?? NavigationAttentionService()).markSeen(kind, [
        id,
      ]);
      if (mounted && kind == widget.kind && id == widget.id) seen = true;
    } catch (_) {
      // A failed acknowledgement leaves the alert unread for a future visit.
    } finally {
      saving = false;
    }
  }
}
