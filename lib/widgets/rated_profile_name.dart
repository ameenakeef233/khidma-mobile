import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../pages/campus_resource_page.dart';
import '../services/campus_service.dart';
import '../services/social_service.dart';
import 'khidma_design.dart';
import 'community_identity.dart';

/// A profile tap stays separate from the surrounding ride or product action.
class RatedProfileName extends StatefulWidget {
  const RatedProfileName({
    super.key,
    required this.userId,
    required this.role,
    this.name,
    this.reputation,
    this.onOpen,
    this.service,
    this.compact = false,
    this.showRating = true,
  });
  final String userId, role;
  final String? name;
  final Map<String, dynamic>? reputation;
  final VoidCallback? onOpen;
  final SocialService? service;
  final bool compact, showRating;
  @override
  State<RatedProfileName> createState() => _RatedProfileNameState();
}

class _RatedProfileNameState extends State<RatedProfileName> {
  Future<Map<String, dynamic>>? future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant RatedProfileName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.role != widget.role ||
        oldWidget.reputation != widget.reputation)
      _load();
  }

  void _load() {
    future =
        widget.reputation == null &&
            (CampusService.enabled || widget.service != null)
        ? (widget.service ?? SocialService()).ranks([
            widget.userId,
          ], role: widget.role)
        : null;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: future,
    builder: (context, snapshot) {
      final data = widget.reputation ?? snapshot.data?[widget.userId] as Map?;
      final count = (data?['review_count'] as num?)?.toInt() ?? 0;
      final name =
          widget.name ??
          data?['name'] as String? ??
          (widget.role == 'seller' ? 'Seller' : 'Driver');
      final rating = data?['rating'] as num?;
      final hasRating = count > 0 && rating != null;
      return Semantics(
        button: true,
        label: 'View $name’s profile',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap:
                widget.onOpen ??
                () => openCampusResource(
                  context,
                  SharedResource('profile', widget.userId),
                ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!widget.showRating)
                    CommunityAvatar(
                      name: name,
                      url: data?['avatar_url'] as String?,
                      radius: widget.compact ? 10 : 14,
                    ),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: widget.compact ? 11 : 14,
                      fontWeight: FontWeight.w700,
                      color: context.khidma.ink,
                    ),
                  ),
                  if (widget.showRating && data != null)
                    Tooltip(
                      message: hasRating
                          ? '$count ${count == 1 ? 'review' : 'reviews'} as ${widget.role}'
                          : 'No reviews yet',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            hasRating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: widget.compact ? 14 : 16,
                            color: const Color(0xFFB97619),
                          ),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              hasRating
                                  ? rating.toStringAsFixed(1)
                                  : 'No reviews yet',
                              style: TextStyle(
                                fontSize: widget.compact ? 11 : 12,
                                fontWeight: FontWeight.w600,
                                color: context.khidma.mutedInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
