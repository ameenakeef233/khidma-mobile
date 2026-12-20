import 'dart:async';

import '../widgets/page_refresh.dart';

import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../services/social_service.dart';
import '../services/campus_service.dart';
import '../widgets/campus_ui.dart';
import '../widgets/khidma_design.dart';
import '../widgets/transaction_review.dart';
import '../widgets/rated_profile_name.dart';
import '../widgets/community_identity.dart';
import 'public_profile_page.dart';
import 'campus_resource_page.dart';

void openSocialProfile(
  BuildContext context,
  String id, {
  SocialService? service,
  CampusService? campusService,
}) => openPublicProfile(
  context,
  id,
  socialService: service,
  service: campusService,
);

class SocialNetworkCard extends StatelessWidget {
  const SocialNetworkCard({super.key, this.service});
  final SocialService? service;
  @override
  Widget build(BuildContext context) {
    final s = service ?? SocialService();
    return CampusFeed<Map<String, dynamic>>(
      service: s.updates,
      load: s.dashboard,
      builder: (context, data) {
        final me = data['me'] as Map;
        return _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Your network',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'My Community profile',
                    onPressed: () => openSocialProfile(context, s.userId),
                    icon: const Icon(Icons.account_circle_outlined),
                  ),
                ],
              ),
              ReputationLabel(reputation: me['reputation'] as Map?),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _NetworkCount(
                      value: '${me['followers']}',
                      label: 'Followers',
                      onTap: () => _people(context, s, 'followers', s.userId),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 32,
                    color: context.khidma.softGreen,
                  ),
                  Expanded(
                    child: _NetworkCount(
                      value: '${me['following']}',
                      label: 'Following',
                      onTap: () => _people(context, s, 'following', s.userId),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => SocialPage(service: s),
                  ),
                ),
                icon: const Icon(Icons.people_outline_rounded),
                label: const Text('Following & reviews'),
              ),
            ],
          ),
        );
      },
    );
  }
}

void _people(
  BuildContext context,
  SocialService s,
  String scope,
  String owner,
) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => SocialPeoplePage(service: s, scope: scope, owner: owner),
  ),
);

class SocialPage extends StatefulWidget {
  const SocialPage({super.key, this.service, this.initialReviews = false});
  final bool initialReviews;
  final SocialService? service;
  @override
  State<SocialPage> createState() => _SocialPageState();
}

class _SocialPageState extends State<SocialPage> {
  late final s = widget.service ?? SocialService();
  late bool reviews = widget.initialReviews;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      centerTitle: true,
      title: Text(reviews ? 'Reviews & feedback' : 'Following'),
      actions: [
        IconButton(
          tooltip: 'Discover people',
          onPressed: () => _people(context, s, 'all', s.userId),
          icon: const Icon(Icons.person_add_alt_1_outlined),
        ),
      ],
    ),
    body: PageRefresh(
      child: CampusFeed<Map<String, dynamic>>(
        service: s.updates,
        load: s.dashboard,
        builder: (context, data) {
          final eligible = socialRows(data['pending']);
          final receipts = socialRows(data['receipts']);
          final activity = socialRows(data['activity']);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              const SizedBox(height: 20),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Following'),
                    icon: Icon(Icons.people_outline),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Reviews'),
                    icon: Icon(Icons.star_outline_rounded),
                  ),
                ],
                selected: {reviews},
                onSelectionChanged: (v) => setState(() => reviews = v.single),
              ),
              const SizedBox(height: 22),
              if (!reviews) ...[
                const Text(
                  'From people you follow',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                if (activity.isEmpty)
                  _Surface(
                    child: Column(
                      children: [
                        const CampusEmpty(
                          Icons.people_outline,
                          'Your people, in one place',
                          'Follow drivers and sellers to see their available rides and latest listings.',
                        ),
                        FilledButton.icon(
                          onPressed: () => _people(context, s, 'all', s.userId),
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                          label: const Text('Discover people'),
                        ),
                      ],
                    ),
                  ),
                for (final a in activity)
                  _Surface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        RatedProfileName(
                          userId: a['user_id'],
                          role: a['kind'] == 'carpool' ? 'driver' : 'seller',
                          name: a['name'],
                          reputation: a['reputation'] == null
                              ? null
                              : Map<String, dynamic>.from(a['reputation']),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          a['title'],
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              'RM ${(a['price'] as num).toStringAsFixed(2)}${a['kind'] == 'carpool' ? ' / seat' : ''}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: context.khidma.accent,
                              ),
                            ),
                            Text(
                              a['kind'] == 'carpool'
                                  ? campusDate(context, a['departure_at'])
                                  : 'Marketplace',
                              style: campusCaption.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () => openCampusResource(
                            context,
                            SharedResource(a['kind'], a['id']),
                          ),
                          icon: Icon(
                            a['kind'] == 'carpool'
                                ? Icons.directions_car_outlined
                                : Icons.shopping_bag_outlined,
                          ),
                          label: const Text('View details'),
                        ),
                      ],
                    ),
                  ),
              ] else ...[
                const Text(
                  'Share an experience',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Reviews are optional. Leave a few stars or a short note whenever you like.',
                  style: campusCaption,
                ),
                const SizedBox(height: 18),
                if (receipts.isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: const Text(
                      'Received a purchase?',
                      style: campusTitle,
                    ),
                    subtitle: const Text(
                      'Confirm a handover to leave a review.',
                      style: campusCaption,
                    ),
                    children: [
                      for (final receipt in receipts)
                        _Surface(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(receipt['title'], style: campusTitle),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                onPressed: () async {
                                  if (await campusConfirm(
                                    context,
                                    'Confirm item received?',
                                    'Confirm that this paid purchase has been handed over to you.',
                                  )) {
                                    await campusRun(
                                      'Confirming receipt…',
                                      () => s.confirmReceipt(receipt['id']),
                                    );
                                  }
                                },
                                child: const Text('I received this item'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                if (eligible.isEmpty)
                  const _Surface(
                    child: CampusEmpty(
                      Icons.star_outline_rounded,
                      'Experiences worth sharing',
                      'After a completed ride, delivery or purchase, you can leave a review here.',
                    ),
                  ),
                for (final t in eligible)
                  _Surface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PersonHeader(
                          person: t,
                          onTap: () => openSocialProfile(context, t['id']),
                        ),
                        const SizedBox(height: 10),
                        Text(t['title'], style: campusCaption),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () => showTransactionReview(context, t, s),
                          icon: const Icon(Icons.star_outline_rounded),
                          label: const Text('Rate & give feedback'),
                        ),
                      ],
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

class _NetworkCount extends StatelessWidget {
  const _NetworkCount({
    required this.value,
    required this.label,
    required this.onTap,
  });
  final String value, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(label, style: campusCaption),
        ],
      ),
    ),
  );
}

class SocialPeoplePage extends StatefulWidget {
  const SocialPeoplePage({
    super.key,
    this.service,
    this.campusService,
    this.scope = 'all',
    this.owner,
    this.initialQuery = '',
  });
  final String initialQuery;
  final SocialService? service;
  final CampusService? campusService;
  final String scope;
  final String? owner;
  @override
  State<SocialPeoplePage> createState() => _SocialPeoplePageState();
}

class _SocialPeoplePageState extends State<SocialPeoplePage> {
  late final s = widget.service ?? SocialService();
  late final search = TextEditingController(text: widget.initialQuery);
  Timer? debounce;
  int page = 0;
  late String query = widget.initialQuery;

  void _search(String value) {
    debounce?.cancel();
    setState(() {
      query = value.trim();
      page = 0;
    });
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(
      centerTitle: true,
      title: Text(switch (widget.scope) {
        'following' => 'Following',
        'followers' => 'Followers',
        _ => 'Discover people',
      }),
    ),
    body: PageRefresh(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.scope == 'all') ...[
                  const Text(
                    'Find your campus people',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Classmates, drivers and sellers, all in one place.',
                    style: campusCaption,
                  ),
                  const SizedBox(height: 20),
                ],
                TextField(
                  controller: search,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    setState(() {});
                    debounce?.cancel();
                    debounce = Timer(
                      const Duration(milliseconds: 300),
                      () => _search(value),
                    );
                  },
                  onSubmitted: _search,
                  decoration: InputDecoration(
                    hintText: 'Search by name',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: search.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              search.clear();
                              _search('');
                            },
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: CampusFeed<Map<String, dynamic>>(
              key: ValueKey('${widget.scope}:$query:$page'),
              service: s.updates,
              load: () => s.people(
                search: query,
                scope: widget.scope,
                owner: widget.owner,
                offset: page * 30,
              ),
              builder: (context, data) {
                final people = socialRows(data['people']).take(30).toList();
                return ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  children: [
                    if (widget.scope == 'all')
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Text(
                          'Chat with anyone. Follow each other to invite them to groups.',
                          style: campusCaption,
                        ),
                      ),
                    if (people.isEmpty)
                      _Surface(
                        child: Column(
                          children: [
                            Icon(
                              Icons.person_search_outlined,
                              size: 36,
                              color: context.khidma.accent,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No people found',
                              style: KhidmaLayout.sectionTitle,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              query.isEmpty
                                  ? 'People on campus will appear here.'
                                  : 'Try another name or clear your search.',
                              textAlign: TextAlign.center,
                              style: campusCaption,
                            ),
                            if (query.isNotEmpty)
                              TextButton(
                                onPressed: () {
                                  search.clear();
                                  _search('');
                                },
                                child: const Text('Clear search'),
                              ),
                          ],
                        ),
                      ),
                    for (final person in people)
                      _Surface(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _PersonHeader(
                              person: person,
                              onTap: () => openSocialProfile(
                                context,
                                person['id'],
                                service: s,
                                campusService: widget.campusService,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (person['id'] != s.userId)
                                  FollowButton(
                                    userId: person['id'],
                                    following: person['is_following'] == true,
                                    service: s,
                                  ),
                                TextButton.icon(
                                  onPressed: () => openSocialProfile(
                                    context,
                                    person['id'],
                                    service: s,
                                    campusService: widget.campusService,
                                  ),
                                  label: const Text('View profile'),
                                  icon: const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 16,
                                  ),
                                  iconAlignment: IconAlignment.end,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (page > 0 || data['has_more'] == true)
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: page == 0
                                ? null
                                : () => setState(() => page--),
                            child: const Text('Previous'),
                          ),
                          Text('Page ${page + 1}', style: campusCaption),
                          TextButton(
                            onPressed: data['has_more'] == true
                                ? () => setState(() => page++)
                                : null,
                            child: const Text('Next'),
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class FollowButton extends StatefulWidget {
  const FollowButton({
    super.key,
    required this.userId,
    required this.following,
    required this.service,
  });
  final String userId;
  final bool following;
  final SocialService service;
  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: busy
        ? null
        : () async {
            setState(() => busy = true);
            await campusRun(
              widget.following ? 'Unfollowing…' : 'Following…',
              () => widget.service.follow(widget.userId, !widget.following),
            );
            if (mounted) setState(() => busy = false);
          },
    icon: Icon(
      widget.following ? Icons.check_rounded : Icons.rss_feed_rounded,
      size: 18,
    ),
    label: Text(
      busy
          ? 'Updating…'
          : widget.following
          ? 'Following'
          : 'Follow',
    ),
  );
}

class SocialProfilePanel extends StatefulWidget {
  const SocialProfilePanel({
    super.key,
    required this.userId,
    this.service,
    this.feedbackPreview = false,
    this.expandReviews = false,
    this.showFollow = true,
  });
  final String userId;
  final SocialService? service;
  final bool feedbackPreview, expandReviews, showFollow;
  @override
  State<SocialProfilePanel> createState() => _SocialProfilePanelState();
}

class _SocialProfilePanelState extends State<SocialProfilePanel> {
  late final s = widget.service ?? SocialService();
  int page = 0;
  @override
  Widget build(BuildContext context) => CampusFeed<Map<String, dynamic>?>(
    key: ValueKey(page),
    service: s.updates,
    load: () => s.profile(widget.userId, offset: page * 20),
    builder: (context, profile) {
      if (profile == null)
        return const Text('This profile is unavailable.', style: campusCaption);
      final reviews = socialRows(profile['reviews']);
      final count =
          (profile['reputation']?['review_count'] as num?)?.toInt() ?? 0;
      final rating = profile['reputation']?['rating'] as num?;
      final roles = socialRows(profile['roles']);
      final feedback = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (reviews.isEmpty)
            const _Surface(
              child: Text(
                'Feedback from completed rides, deliveries and purchases will appear here.',
                style: campusCaption,
              ),
            ),
          for (final review
              in widget.feedbackPreview ? reviews.take(2) : reviews)
            _ProfileReview(review: review, service: s),
          if (widget.feedbackPreview)
            OutlinedButton.icon(
              onPressed: () =>
                  openSocialProfile(context, widget.userId, service: s),
              icon: const Icon(Icons.person_outline_rounded),
              label: const Text('View public profile & all feedback'),
            )
          else if (page > 0 || reviews.length == 20)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (page > 0)
                  TextButton(
                    onPressed: () => setState(() => page--),
                    child: const Text('Previous reviews'),
                  ),
                if (reviews.length == 20)
                  TextButton(
                    onPressed: () => setState(() => page++),
                    child: const Text('More reviews'),
                  ),
              ],
            ),
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Community reputation',
                  style: KhidmaLayout.sectionTitle,
                ),
                const SizedBox(height: 12),
                CommunityRating(rating: rating, count: count),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _NetworkCount(
                        value: '${profile['followers'] ?? 0}',
                        label: 'Followers',
                        onTap: () =>
                            _people(context, s, 'followers', widget.userId),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      color: context.khidma.softGreen,
                    ),
                    Expanded(
                      child: _NetworkCount(
                        value: '${profile['following'] ?? 0}',
                        label: 'Following',
                        onTap: () =>
                            _people(context, s, 'following', widget.userId),
                      ),
                    ),
                  ],
                ),
                if (widget.showFollow && widget.userId != s.userId) ...[
                  const SizedBox(height: 16),
                  FollowButton(
                    userId: widget.userId,
                    following: profile['is_following'] == true,
                    service: s,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Follow for their latest rides and listings. Follow each other for group invitations.',
                    textAlign: TextAlign.center,
                    style: campusCaption,
                  ),
                ],
                if (roles.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Divider(),
                  const SizedBox(height: 16),
                  for (final role in roles)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${campusLabel(role['role'])} rating',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          CommunityRating(
                            rating: role['rating'] as num?,
                            count: (role['review_count'] as num?)?.toInt() ?? 0,
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
          if (widget.feedbackPreview || widget.expandReviews) ...[
            const SizedBox(height: 8),
            Text(
              widget.feedbackPreview ? 'Recent feedback' : 'Reviews & feedback',
              style: KhidmaLayout.sectionTitle,
            ),
            const SizedBox(height: 8),
            const Text(
              'From completed experiences on KHIDMA.',
              style: campusCaption,
            ),
            const SizedBox(height: 16),
            feedback,
          ] else
            ExpansionTile(
              key: PageStorageKey('reviews:${widget.userId}'),
              initiallyExpanded: page > 0,
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text(
                'Reviews from completed transactions',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              children: [feedback],
            ),
        ],
      );
    },
  );
}

class _ProfileReview extends StatelessWidget {
  const _ProfileReview({required this.review, required this.service});
  final Map<String, dynamic> review;
  final SocialService service;
  @override
  Widget build(BuildContext context) {
    final name = review['reviewer_name'] as String? ?? 'Campus member';
    final id = review['reviewer_id'] as String?;
    final feedback = (review['feedback'] as String? ?? '').trim();
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: id == null
                ? null
                : () => openSocialProfile(context, id, service: service),
            borderRadius: KhidmaLayout.smallRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  CommunityAvatar(name: name, radius: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          campusDate(
                            context,
                            review['created_at'],
                            compact: true,
                          ),
                          style: campusCaption.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${review['stars']}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: context.khidma.accent,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.star_rounded,
                        size: 16,
                        color: context.khidma.accent,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${campusLabel(review['subject_role'])} experience',
            style: campusCaption.copyWith(fontSize: 12),
          ),
          if (feedback.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(feedback, style: const TextStyle(height: 1.5)),
          ],
        ],
      ),
    );
  }
}

class _PersonHeader extends StatelessWidget {
  const _PersonHeader({required this.person, required this.onTap});
  final Map<String, dynamic> person;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: KhidmaLayout.smallRadius,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CommunityAvatar(
            name: person['name'] as String? ?? 'Member',
            url: person['avatar_url'] as String?,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person['name'] ?? 'Campus member',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  person['role'] ??
                      (person['is_driver'] == true
                          ? 'Campus driver'
                          : 'Campus member'),
                  style: campusCaption,
                ),
                const SizedBox(height: 8),
                CommunityRating(
                  rating: person['rating'] as num?,
                  count: (person['review_count'] as num?)?.toInt() ?? 0,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Surface extends StatelessWidget {
  const _Surface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: KhidmaLayout.itemGap),
    padding: KhidmaLayout.cardPadding,
    decoration: BoxDecoration(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.cardRadius,
    ),
    child: child,
  );
}
