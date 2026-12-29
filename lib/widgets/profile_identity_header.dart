import 'package:flutter/material.dart';

import 'community_identity.dart';
import 'khidma_design.dart';

/// Shared profile identity for personal and public profiles.
class ProfileIdentityHeader extends StatelessWidget {
  const ProfileIdentityHeader({
    super.key,
    required this.name,
    this.avatarUrl,
    this.details = const [],
    this.isDriver = false,
    this.network,
    this.actions = const [],
    this.onAvatarTap,
    this.notice,
  });

  final String name;
  final String? avatarUrl, notice;
  final List<String> details;
  final bool isDriver;
  final Widget? network;
  final List<Widget> actions;
  final VoidCallback? onAvatarTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    borderRadius: KhidmaLayout.cardRadius,
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: KhidmaLayout.cardPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 300 &&
              MediaQuery.textScalerOf(context).scale(14) > 19;
          final avatar = Semantics(
            button: onAvatarTap != null,
            label: onAvatarTap == null
                ? '$name’s profile photo'
                : 'Change profile photo',
            child: InkWell(
              onTap: onAvatarTap,
              customBorder: const CircleBorder(),
              child: Stack(
                children: [
                  CommunityAvatar(name: name, url: avatarUrl, radius: 36),
                  if (onAvatarTap != null)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: context.khidma.actionSurface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.khidma.card,
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.camera_alt_outlined,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
          final identity = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: context.khidma.ink,
                    ),
                  ),
                  if (isDriver)
                    Tooltip(
                      message: 'Driver',
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.khidma.softGreen,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: Icon(
                            Icons.directions_car_filled_outlined,
                            color: context.khidma.primary,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              for (final detail in details.where(
                (d) => d.trim().isNotEmpty,
              )) ...[
                const SizedBox(height: 5),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: context.khidma.mutedInk,
                  ),
                ),
              ],
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stacked) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    avatar,
                    const SizedBox(width: 16),
                    Expanded(child: identity),
                  ],
                ),
                if (network != null) ...[const SizedBox(height: 20), network!],
              ] else ...[
                Row(
                  children: [
                    avatar,
                    if (network != null) ...[
                      const SizedBox(width: 20),
                      Expanded(child: network!),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                identity,
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 20),
                if (stacked)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, action) in actions.indexed) ...[
                        if (i > 0) const SizedBox(height: 10),
                        action,
                      ],
                    ],
                  )
                else
                  Row(
                    children: [
                      for (final (i, action) in actions.indexed) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(child: action),
                      ],
                    ],
                  ),
              ],
              if (notice?.isNotEmpty == true) ...[
                const SizedBox(height: 14),
                Text(
                  notice!,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: context.khidma.mutedInk,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class ProfileNetworkCounts extends StatelessWidget {
  const ProfileNetworkCounts({
    super.key,
    required this.followers,
    required this.following,
    required this.onFollowers,
    required this.onFollowing,
  });
  final int followers, following;
  final VoidCallback onFollowers, onFollowing;

  Widget _count(
    BuildContext context,
    int value,
    String label,
    VoidCallback onTap,
  ) => Expanded(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$value',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: context.khidma.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                color: context.khidma.mutedInk,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _count(context, followers, 'Followers', onFollowers),
      _count(context, following, 'Following', onFollowing),
    ],
  );
}
