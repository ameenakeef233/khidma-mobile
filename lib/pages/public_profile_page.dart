import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../services/social_service.dart';
import '../widgets/campus_sharing.dart';
import '../widgets/campus_ui.dart';
import '../widgets/community_identity.dart';
import '../widgets/khidma_design.dart';
import '../widgets/page_refresh.dart';
import 'community_page.dart';
import 'social_page.dart';

Future<void> openPublicProfile(
  BuildContext context,
  String userId, {
  CampusService? service,
  SocialService? socialService,
}) => Navigator.push<void>(
  context,
  MaterialPageRoute<void>(
    builder: (_) => PublicProfilePage(
      userId: userId,
      service: service,
      socialService: socialService,
    ),
  ),
);

class PublicProfilePage extends StatelessWidget {
  const PublicProfilePage({
    super.key,
    required this.userId,
    this.service,
    this.socialService,
  });
  final String userId;
  final CampusService? service;
  final SocialService? socialService;

  Future<void> _accountAction(
    BuildContext context,
    CampusService service,
    String action,
  ) async {
    if (action == 'report') {
      await campusForm(
        context,
        'Report account',
        {'Reason': ''},
        (values) => service.action('report', {
          'user_id': userId,
          'reason': values['Reason'],
        }),
      );
    } else if (await campusConfirm(
      context,
      'Block this person?',
      'Direct messages, follows and invitations between you will be unavailable. Shared group membership is unchanged.',
    )) {
      final blocked = await campusRun(
        'Blocking…',
        () => service.action('block', {'user_id': userId}),
      );
      if (blocked && context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campus = service ?? CampusService();
    final own = userId == campus.userId;
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Community profile'),
        actions: [
          IconButton(
            tooltip: 'Share profile',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () =>
                showCampusShare(context, SharedResource('profile', userId)),
          ),
          if (!own)
            PopupMenuButton<String>(
              tooltip: 'Profile options',
              onSelected: (action) => _accountAction(context, campus, action),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'report', child: Text('Report account')),
                PopupMenuItem(value: 'block', child: Text('Block account')),
              ],
            ),
        ],
      ),
      body: PageRefresh(
        child: CampusFeed<Map<String, dynamic>?>(
          service: campus,
          load: () => campus.preview(SharedResource('profile', userId)),
          builder: (context, profile) {
            if (profile == null) return const _ProfileUnavailable();
            final name = profile['title'] as String? ?? 'Campus member';
            return ListView(
              padding: KhidmaLayout.pagePadding,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    borderRadius: KhidmaLayout.cardRadius,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [context.khidma.softGreen, context.khidma.card],
                    ),
                  ),
                  child: Column(
                    children: [
                      CommunityAvatar(
                        name: name,
                        url: profile['avatar_url'] as String?,
                        radius: 42,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.khidma.ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        profile['detail'] as String? ?? 'Campus member',
                        textAlign: TextAlign.center,
                        style: campusCaption.copyWith(
                          color: context.khidma.mutedInk,
                        ),
                      ),
                      if (own)
                        Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'Your public profile',
                            style: campusCaption.copyWith(
                              color: context.khidma.mutedInk,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!own) ...[
                  const SizedBox(height: KhidmaLayout.itemGap),
                  _ProfileActions(
                    userId: userId,
                    name: name,
                    service: campus,
                    social:
                        socialService ??
                        SocialService(client: campus.client, updates: campus),
                  ),
                ],
                if (CampusService.enabled || socialService != null) ...[
                  const SizedBox(height: KhidmaLayout.sectionGap),
                  SocialProfilePanel(
                    userId: userId,
                    service: socialService,
                    expandReviews: true,
                    showFollow: false,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProfileUnavailable extends StatelessWidget {
  const _ProfileUnavailable();
  @override
  Widget build(BuildContext context) => ListView(
    children: const [
      CampusEmpty(
        Icons.person_off_outlined,
        'Profile unavailable',
        'This account is unavailable or is no longer shared with you.',
      ),
    ],
  );
}

class _ProfileActions extends StatelessWidget {
  const _ProfileActions({
    required this.userId,
    required this.name,
    required this.service,
    required this.social,
  });
  final String userId, name;
  final CampusService service;
  final SocialService social;

  Future<void> _invite(
    BuildContext context,
    List<Map<String, dynamic>> circles,
  ) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: KhidmaLayout.pagePadding,
        children: [
          const Text('Invite to a group', style: KhidmaLayout.sectionTitle),
          const SizedBox(height: 16),
          if (circles.isEmpty)
            const Text(
              'Create a group in Community first.',
              style: campusCaption,
            ),
          for (final circle in circles)
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(circle['name'] ?? 'Group'),
              trailing: const Icon(Icons.add_rounded),
              onTap: () async {
                final sent = await campusRun(
                  'Sending invitation…',
                  () => service.action('invite', {
                    'circle_id': circle['id'],
                    'user_id': userId,
                  }),
                );
                if (sent && sheet.mounted) Navigator.pop(sheet);
              },
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => CampusFeed<Map<String, dynamic>>(
    service: social.updates,
    load: () async {
      final data = await Future.wait([
        service.dashboard(),
        social.profile(userId),
      ]);
      return {'dashboard': data[0], 'profile': data[1]};
    },
    builder: (context, data) {
      final profile = data['profile'] as Map?;
      if (profile == null) return const SizedBox.shrink();
      final following = profile['is_following'] == true;
      final mutual = socialRows(
        (data['dashboard'] as Map)['mutuals'],
      ).any((row) => row['id'] == userId);
      final circles = socialRows(
        (data['dashboard'] as Map)['circles'],
      ).where((row) => row['manageable'] == true).toList();
      return Material(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.cardRadius,
        child: Padding(
          padding: KhidmaLayout.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Stay in touch', style: KhidmaLayout.sectionTitle),
              const SizedBox(height: 8),
              Text(
                mutual
                    ? 'You follow each other. Chat or invite $name to a group.'
                    : 'Chat anytime. Group invitations need you to follow each other.',
                style: campusCaption,
              ),
              const SizedBox(height: 16),
              FollowButton(
                userId: userId,
                following: following,
                service: social,
              ),
              ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: const Text('Message'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => CampusConversationPage(
                        peerId: userId,
                        title: name,
                        service: service,
                        socialService: social,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.group_add_outlined, size: 18),
                  label: const Text('Invite to group'),
                  onPressed: mutual ? () => _invite(context, circles) : null,
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
