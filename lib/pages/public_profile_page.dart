import '../services/marketplace_service.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/profile_listings.dart';

import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../services/social_service.dart';
import '../widgets/campus_sharing.dart';
import '../widgets/campus_ui.dart';
import '../widgets/profile_identity_header.dart';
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
    this.marketplaceService,
  });
  final String userId;
  final CampusService? service;
  final SocialService? socialService;
  final MarketplaceService? marketplaceService;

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
      'Direct messages, follows and adding each other to groups will be unavailable. Shared group membership is unchanged.',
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
    final social =
        socialService ??
        (CampusService.enabled
            ? SocialService(client: campus.client, updates: campus)
            : null);
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Profile'),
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
                _PublicProfileIdentity(
                  userId: userId,
                  name: name,
                  avatarUrl: profile['avatar_url'] as String?,
                  isDriver: profile['detail'] == 'Driver',
                  own: own,
                  campus: campus,
                  social: social,
                ),
                if ((AccountModeScope.maybeOf(context)?.service.mode ??
                        AppModeService.currentMode) ==
                    AppMode.normal) ...[
                  const SizedBox(height: KhidmaLayout.sectionGap),
                  ProfileListings(userId: userId, service: marketplaceService),
                ],
                if (CampusService.enabled || socialService != null) ...[
                  const SizedBox(height: KhidmaLayout.sectionGap),
                  SocialProfilePanel(
                    userId: userId,
                    service: social,
                    expandReviews: true,
                    showNetwork: false,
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

class _PublicProfileIdentity extends StatelessWidget {
  const _PublicProfileIdentity({
    required this.userId,
    required this.name,
    required this.avatarUrl,
    required this.isDriver,
    required this.own,
    required this.campus,
    required this.social,
  });
  final String userId, name;
  final String? avatarUrl;
  final bool own, isDriver;
  final CampusService campus;
  final SocialService? social;

  void _people(BuildContext context, String scope) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SocialPeoplePage(
        service: social,
        campusService: campus,
        scope: scope,
        owner: userId,
      ),
    ),
  );

  Widget _header(BuildContext context, Map<String, dynamic>? data) =>
      ProfileIdentityHeader(
        name: name,
        avatarUrl: avatarUrl,
        isDriver: (data?['is_driver'] as bool?) ?? isDriver,
        network: data == null
            ? null
            : ProfileNetworkCounts(
                followers: (data['followers'] as num?)?.toInt() ?? 0,
                following: (data['following'] as num?)?.toInt() ?? 0,
                onFollowers: () => _people(context, 'followers'),
                onFollowing: () => _people(context, 'following'),
              ),
        actions: own
            ? []
            : [
                if (data != null && social != null)
                  FollowButton(
                    userId: userId,
                    following: data['is_following'] == true,
                    service: social!,
                  ),
                FilledButton.icon(
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: const Text('Message'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => CampusConversationPage(
                        peerId: userId,
                        title: name,
                        service: campus,
                        socialService: social,
                      ),
                    ),
                  ),
                ),
              ],
      );

  @override
  Widget build(BuildContext context) => social == null
      ? _header(context, null)
      : CampusFeed<Map<String, dynamic>?>(
          service: social!.updates,
          load: () => social!.profile(userId),
          builder: _header,
        );
}
