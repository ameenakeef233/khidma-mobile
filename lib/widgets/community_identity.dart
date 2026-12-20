import 'package:flutter/material.dart';

import '../pages/public_profile_page.dart';
import 'khidma_design.dart';

class CommunityAvatar extends StatelessWidget {
  const CommunityAvatar({
    super.key,
    required this.name,
    this.url,
    this.radius = 24,
  });
  final String name;
  final String? url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s.characters.first)
        .join()
        .toUpperCase();
    final fallback = Center(
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          fontSize: radius * .65,
          fontWeight: FontWeight.w700,
          color: context.khidma.accent,
        ),
      ),
    );
    return CircleAvatar(
      radius: radius,
      backgroundColor: context.khidma.softGreen,
      child: ClipOval(
        child: SizedBox.square(
          dimension: radius * 2,
          child: url?.isNotEmpty == true
              ? Image.network(
                  url!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => fallback,
                )
              : fallback,
        ),
      ),
    );
  }
}

class CommunityRating extends StatelessWidget {
  const CommunityRating({super.key, required this.rating, required this.count});
  final num? rating;
  final int count;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Icon(
        count > 0 && rating != null
            ? Icons.star_rounded
            : Icons.star_outline_rounded,
        size: 18,
        color: const Color(0xFFB97619),
      ),
      Text(
        count > 0 && rating != null
            ? '${rating!.toStringAsFixed(1)} · $count ${count == 1 ? 'review' : 'reviews'}'
            : 'No reviews yet',
        style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
      ),
    ],
  );
}

class ChatProfileTitle extends StatelessWidget {
  const ChatProfileTitle({
    super.key,
    required this.name,
    this.userId,
    this.subtitle,
    this.onOpen,
  });
  final String name;
  final String? userId, subtitle;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final action =
        onOpen ??
        (userId == null ? null : () => openPublicProfile(context, userId!));
    final title = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: context.khidma.mutedInk),
          ),
      ],
    );
    if (action == null) return title;
    return Semantics(
      button: true,
      label: 'View $name’s profile',
      child: Tooltip(
        message: 'View profile',
        child: InkWell(
          onTap: action,
          borderRadius: KhidmaLayout.smallRadius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: title,
          ),
        ),
      ),
    );
  }
}
