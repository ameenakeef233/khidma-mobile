import 'dart:async';

import 'package:flutter/material.dart';

import '../services/marketplace_service.dart';
import 'app_overlay.dart';

class MarketplaceLikeControl extends StatefulWidget {
  const MarketplaceLikeControl({super.key, required this.listingId, this.compact = false});

  final String listingId;
  final bool compact;

  @override
  State<MarketplaceLikeControl> createState() => _MarketplaceLikeControlState();
}

class _MarketplaceLikeControlState extends State<MarketplaceLikeControl> {
  final _service = MarketplaceService();
  StreamSubscription<int>? _countSub;
  StreamSubscription<bool>? _likedSub;
  int _serverCount = 0;
  bool _serverLiked = false;
  bool _appliedLiked = false;
  int? _optimisticCount;
  bool? _desiredLiked;
  bool _working = false;
  bool _loadedCount = false;
  bool _loadedLiked = false;
  bool _streamFailed = false;
  bool get _ready => _loadedCount && _loadedLiked && !_streamFailed;

  void _streamError() {
    if (mounted) setState(() => _streamFailed = true);
  }

  bool get _liked => _desiredLiked ?? _serverLiked;
  int get _count => _optimisticCount ?? _serverCount;

  @override
  void initState() {
    super.initState();
    _countSub = _service.watchLikeCount(widget.listingId).listen((count) {
      if (!mounted) return;
      setState(() {
        _serverCount = count;
        _loadedCount = true;
        if (_optimisticCount == count) _optimisticCount = null;
      });
    }, onError: (Object error) => _streamError(), onDone: _streamError);
    _likedSub = _service.watchIsLikedByMe(widget.listingId).listen((liked) {
      if (!mounted) return;
      setState(() {
        _serverLiked = liked;
        _loadedLiked = true;
        if (_desiredLiked == null) _appliedLiked = liked;
        if (_desiredLiked == liked && !_working) {
          _appliedLiked = liked;
          _desiredLiked = null;
        }
      });
    }, onError: (Object error) => _streamError(), onDone: _streamError);
  }

  @override
  void dispose() {
    _countSub?.cancel();
    _likedSub?.cancel();
    super.dispose();
  }

  void _tap() {
    if (!_ready || _working) return;
    final next = !(_desiredLiked ?? _appliedLiked);
    setState(() {
      _desiredLiked = next;
      final visibleCount = _optimisticCount ?? _serverCount;
      _optimisticCount = (visibleCount + (next ? 1 : -1)).clamp(0, 2147483647).toInt();
    });
    _sync();
  }

  Future<void> _sync() async {
    if (_working) return;
    _working = true;
    try {
      bool applied = _appliedLiked;
      while (mounted && _desiredLiked != null && _desiredLiked != applied) {
        final target = _desiredLiked!;
        await _service.setLiked(widget.listingId, target);
        if (!mounted) return;
        applied = target;
        _appliedLiked = target;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _desiredLiked = _appliedLiked;
        _optimisticCount = null;
      });
      await AppOverlay.error('Unable to update like', 'Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _working = false;
          if (_desiredLiked == _serverLiked) _desiredLiked = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final liked = _liked;
    final count = _count;
    final pending = !_ready;
    final heart = AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
      child: Icon(
        liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        key: ValueKey(liked),
        size: widget.compact ? 15 : 22,
        color: liked ? Colors.redAccent : Colors.grey.shade700,
      ),
    );
    if (widget.compact) {
      return Material(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: _ready && !_working ? _tap : null,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [heart, const SizedBox(width: 3), Text(pending ? '—' : '$count', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))]),
          ),
        ),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(onPressed: _ready && !_working ? _tap : null, tooltip: liked ? 'Unlike' : 'Like', icon: heart),
      Text(pending ? '— like' : '$count like'),
    ]);
  }
}
