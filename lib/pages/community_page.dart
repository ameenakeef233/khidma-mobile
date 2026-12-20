import '../services/navigation_attention_service.dart';
import '../widgets/attention_viewed.dart';

import 'dart:io';

import 'package:image_picker/image_picker.dart';

import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../models/service_chat_context.dart';
import '../widgets/service_chat_context.dart';
import '../widgets/job_handoff_chat_card.dart';
import '../services/job_handoff_service.dart';
import '../services/campus_service.dart';
import '../services/social_service.dart';
import '../widgets/attention_badge.dart';
import '../widgets/campus_conversations.dart';
import '../widgets/campus_sharing.dart';
import '../widgets/campus_ui.dart';
import '../widgets/notifications_button.dart';
import '../widgets/khidma_design.dart';
import '../widgets/page_refresh.dart';
import 'campus_resource_page.dart';
import 'social_page.dart';
import 'public_profile_page.dart';
import '../widgets/community_identity.dart';

class CommunityPage extends StatefulWidget {
  const CommunityPage({
    super.key,
    this.service,
    this.socialService,
    this.attentionService,
  });
  final NavigationAttentionService? attentionService;
  final CampusService? service;
  final SocialService? socialService;

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  late final service = widget.service ?? CampusService();
  final search = TextEditingController();
  String query = '';
  int reload = 0;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _load() async {
    final errors = <String>[];
    Future<Object?> read(String name, Future<Object> Function() load) async {
      try {
        return await load();
      } catch (_) {
        errors.add(name);
        return null;
      }
    }

    final values = await Future.wait([
      read('groups', service.dashboard),
      read('community chats', () => loadCampusConversations(service)),
    ]);
    return {
      ...?values[0] as Map<String, dynamic>?,
      'conversations': values[1] ?? <Map<String, dynamic>>[],
      'load_errors': errors,
    };
  }

  void _findPeople() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => CampusService.enabled || widget.socialService != null
          ? SocialPeoplePage(
              service: widget.socialService,
              campusService: service,
              initialQuery: search.text.trim(),
            )
          : CampusPeoplePage(initialQuery: search.text.trim()),
    ),
  );

  Future<void> _createGroup() async {
    String? id;
    await campusForm(
      context,
      'Create group',
      {'Name': '', 'Description': '', 'Image URL (optional)': ''},
      (values) async {
        final result = await service.action('create_circle', {
          'name': values['Name'],
          'description': values['Description'],
          'image_url': values['Image URL (optional)'],
        });
        id = result['id'];
      },
    );
    if (id != null && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CirclePage(id: id!, service: service),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(
      centerTitle: true,
      title: const Text('Community'),
      actions: const [NotificationsButton(), SizedBox(width: 8)],
    ),
    body: PageRefresh(
      child: CampusFeed<Map<String, dynamic>>(
        key: ValueKey(reload),
        service: service,
        load: _load,
        builder: (context, data) {
          List<Map<String, dynamic>> rows(String key) =>
              (data[key] as List? ?? [])
                  .map((row) => Map<String, dynamic>.from(row as Map))
                  .toList();
          final conversations = rows('conversations');
          // Include newly created groups even before their first message.
          for (final circle in rows('circles')) {
            if (!conversations.any((row) => row['circle_id'] == circle['id'])) {
              conversations.add({
                'circle_id': circle['id'],
                'title': circle['name'],
                'unread': 0,
              });
            }
          }
          conversations.sort(
            (a, b) => (DateTime.tryParse('${b['time']}') ?? DateTime(1970))
                .compareTo(DateTime.tryParse('${a['time']}') ?? DateTime(1970)),
          );
          final visible = conversations
              .where(
                (row) => '${row['title']} ${row['source'] ?? ''}'
                    .toLowerCase()
                    .contains(query),
              )
              .toList();
          final errors = data['load_errors'] as List<String>;
          final invites = rows('invites');
          return ListView(
            padding: KhidmaLayout.pagePadding,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              TextField(
                controller: search,
                onChanged: (value) =>
                    setState(() => query = value.trim().toLowerCase()),
                onSubmitted: (_) => _findPeople(),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search chats or find people',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            search.clear();
                            setState(() => query = '');
                          },
                        ),
                ),
              ),
              const SizedBox(height: KhidmaLayout.itemGap),
              Wrap(
                spacing: KhidmaLayout.itemGap,
                runSpacing: KhidmaLayout.smallGap,
                children: [
                  TextButton.icon(
                    onPressed: _findPeople,
                    icon: const Icon(Icons.person_search_outlined),
                    label: const Text('Find people'),
                  ),
                  TextButton.icon(
                    onPressed: _createGroup,
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('New group'),
                  ),
                ],
              ),
              if (invites.isNotEmpty) ...[
                const SizedBox(height: KhidmaLayout.itemGap),
                _CommunityRequests(
                  invites: invites,
                  attentionService: widget.attentionService,
                ),
              ],
              const SizedBox(height: KhidmaLayout.sectionGap),
              const Text('Chats', style: KhidmaLayout.sectionTitle),
              const SizedBox(height: KhidmaLayout.itemGap),
              if (errors.isNotEmpty) ...[
                Text(
                  'Some chats couldn’t load. Pull down to try again.',
                  style: campusCaption,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => reload++),
                    child: const Text('Retry chats'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (visible.isEmpty && errors.isEmpty)
                CampusEmpty(
                  Icons.forum_outlined,
                  query.isEmpty ? 'No chats yet' : 'No matching chats',
                  query.isEmpty
                      ? 'Find people or create a group to start a conversation.'
                      : 'Try another name or tap Find people to search campus.',
                ),
              if (visible.isNotEmpty)
                Material(
                  color: context.khidma.card,
                  borderRadius: KhidmaLayout.cardRadius,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (index, row) in visible.indexed) ...[
                        if (index > 0) const Divider(indent: 80, endIndent: 16),
                        ConversationRow(
                          flat: true,
                          source: row['source'],
                          title: row['title'] ?? 'Conversation',
                          preview:
                              row['preview'] ??
                              (row['circle_id'] != null
                                  ? 'Group · No messages yet'
                                  : 'No messages yet'),
                          timestamp: row['time'],
                          unread: (row['unread'] as num?)?.toInt() ?? 0,
                          icon: row['circle_id'] != null
                              ? Icons.groups_outlined
                              : Icons.person_outline,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => CampusConversationPage(
                                service: service,
                                socialService: widget.socialService,
                                circleId: row['circle_id'],
                                peerId: row['peer_id'],
                                title: row['title'] ?? 'Conversation',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _CommunitySurface extends StatelessWidget {
  const _CommunitySurface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    borderRadius: KhidmaLayout.cardRadius,
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _CommunityRequests extends StatelessWidget {
  const _CommunityRequests({required this.invites, this.attentionService});
  final NavigationAttentionService? attentionService;
  final List<Map<String, dynamic>> invites;
  @override
  Widget build(BuildContext context) => _CommunitySurface(
    child: ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: NavigationAttentionBuilder(
        stream: attentionService?.watch(),
        enabled: CampusService.enabled,
        builder: (_, attention) => AttentionBadge(
          count: attention.count('invites'),
          child: Icon(
            Icons.mail_outline_rounded,
            size: 21,
            color: context.khidma.accent,
          ),
        ),
      ),
      title: const Text(
        'Group invitations',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        'Choose which groups you want to join',
        style: TextStyle(fontSize: 11, color: context.khidma.mutedInk),
      ),
      children: [
        for (final invite in invites)
          AttentionViewed(
            kind: 'invite',
            service: attentionService,
            id: invite['id'] as String,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                invite['name'] ?? 'Circle invitation',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Circle invite · ${campusDate(context, invite['expires_at'])}',
                style: TextStyle(fontSize: 11, color: context.khidma.mutedInk),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 18),
              onTap: () => openCampusResource(
                context,
                SharedResource('invite', invite['id']),
              ),
            ),
          ),
      ],
    ),
  );
}

class PublicName extends StatelessWidget {
  const PublicName({super.key, required this.id, this.service});
  final String? id;
  final CampusService? service;
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: id == null
        ? Future.value(null)
        : (service ?? CampusService()).preview(SharedResource('profile', id!)),
    builder: (context, s) => Text(s.data?['title'] ?? 'Member'),
  );
}

class CampusPeoplePage extends StatefulWidget {
  const CampusPeoplePage({
    super.key,
    this.onSelect,
    this.initialQuery = '',
    this.service,
  });
  final CampusService? service;
  final String initialQuery;
  final void Function(String)? onSelect;
  @override
  State<CampusPeoplePage> createState() => _CampusPeoplePageState();
}

class _CampusPeoplePageState extends State<CampusPeoplePage> {
  late final service = widget.service ?? CampusService();
  late final search = TextEditingController(text: widget.initialQuery);
  late String? submittedQuery = widget.onSelect != null
      ? widget.initialQuery
      : widget.initialQuery.isEmpty
      ? null
      : widget.initialQuery;
  int searchGeneration = 0;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.onSelect == null ? 'Find people' : 'Invite mutual followers',
      ),
    ),
    body: PageRefresh(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search by name',
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() {
                    submittedQuery = search.text;
                    searchGeneration++;
                  }),
                ),
              ),
              onSubmitted: (s) => setState(() {
                submittedQuery = s;
                searchGeneration++;
              }),
            ),
          ),
          Expanded(
            child: submittedQuery == null
                ? const Center(
                    child: CampusEmpty(
                      Icons.person_search_outlined,
                      'Find people',
                      'Enter at least two characters to search by name.',
                    ),
                  )
                : RefreshStreamBuilder<List<Map<String, dynamic>>>(
                    streamKey: searchGeneration,
                    createStream: () =>
                        (widget.onSelect == null
                                ? service.people(submittedQuery!)
                                : service.mutualPeople(submittedQuery!))
                            .asStream(),
                    builder: (context, s) {
                      if (s.hasError)
                        return RefreshContent(
                          child: const Center(
                            child: Text('Unable to search. Try again.'),
                          ),
                        );
                      if (!s.hasData)
                        return RefreshContent(
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        );
                      if (s.data!.isEmpty)
                        return RefreshContent(
                          child: Center(
                            child: Text(
                              widget.onSelect == null ? 'No matching people.' : 'No mutual followers found. You must follow each other to invite someone.',
                            ),
                          ),
                        );
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                        children: s.data!
                            .map(
                              (person) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: KhidmaMenuCard(
                                  child: ListTile(
                                    leading: const CampusIcon(
                                      Icons.person_outline,
                                    ),
                                    title: Text(
                                      person['name'],
                                      style: campusTitle,
                                    ),
                                    trailing: widget.onSelect == null
                                        ? const Icon(Icons.chevron_right)
                                        : const Text(
                                            'Invite',
                                            style: campusTitle,
                                          ),
                                    subtitle: Text(
                                      person['is_driver'] == true
                                          ? 'Driver'
                                          : 'Student',
                                    ),
                                    onTap: () {
                                      if (widget.onSelect != null) {
                                        widget.onSelect!(person['id']);
                                        Navigator.pop(context);
                                      } else {
                                        openCampusResource(
                                          context,
                                          SharedResource(
                                            'profile',
                                            person['id'],
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}

class CirclePage extends StatelessWidget {
  const CirclePage({super.key, required this.id, this.service});
  final String id;
  final CampusService? service;
  Future<void> _plan(BuildContext context, [Map<String, dynamic>? plan]) async {
    final day = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      initialDate: DateTime.now(),
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null || !context.mounted) return;
    final departure = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    ).toUtc().toIso8601String();
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reference a carpool'),
        content: SizedBox(
          width: 400,
          height: 300,
          child: CampusFeed(
            load: () =>
                (service ?? CampusService()).client.rpc('campus_plan_rides'),
            builder: (context, rides) => ListView(
              children: [
                ListTile(
                  title: const Text('No carpool reference'),
                  onTap: () => Navigator.pop(context, ''),
                ),
                for (final ride in rides)
                  ListTile(
                    title: Text(
                      '${ride['pickup_name']} → ${ride['destination_name']}',
                    ),
                    subtitle: Text(campusDate(context, ride['departure_at'])),
                    onTap: () => Navigator.pop(context, ride['id']),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    await campusForm(
      context,
      'Shared travel plan',
      {
        'Destination': plan?['destination'] ?? '',
        'Meeting point (optional)': plan?['meeting'] ?? '',
        'Description': plan?['description'] ?? '',
      },
      (v) async {
        await (service ?? CampusService()).action('save_plan', {
          'id': plan?['id'],
          'circle_id': id,
          'destination': v['Destination'],
          'meeting': v['Meeting point (optional)'],
          'description': v['Description'],
          'departure_at': departure,
          'carpool_id': chosen.isEmpty ? null : chosen,
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = this.service ?? CampusService();
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Circle')),
      body: PageRefresh(
        child: CampusFeed(
          service: service,
          load: () => service.circle(id),
          builder: (context, data) {
            final members = data['members'] as List;
            final me = members
                .where((m) => m['user_id'] == service.userId)
                .firstOrNull;
            final owner = data['owner_id'] == service.userId,
                manager = owner || me?['role'] == 'admin';
            return ListView(
              padding: campusPadding,
              children: [
                CampusHero(
                  title: data['name'],
                  subtitle:
                      '${members.length} ${members.length == 1 ? 'member' : 'members'} · ${owner
                          ? 'Owner'
                          : manager
                          ? 'Administrator'
                          : 'Member'}',
                  icon: Icons.groups_outlined,
                  child: (data['description'] as String? ?? '').isNotEmpty
                      ? Text(data['description'], style: campusCaption)
                      : null,
                ),
                if (data['image_url'] is String &&
                    (data['image_url'] as String).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Image.network(
                        data['image_url'],
                        height: 160,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: const Text('Circle chat'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CampusConversationPage(
                            circleId: id,
                            title: data['name'],
                          ),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.event_outlined),
                      label: const Text('Plan a trip'),
                      onPressed: () => _plan(context),
                    ),
                  ],
                ),
                if ((data['plans'] as List).isNotEmpty) ...[
                  const CampusSection('Travel plans'),
                  CampusGroup(
                    children: [
                      for (final plan in data['plans'])
                        ListTile(
                          title: Text(plan['destination']),
                          leading: const Icon(Icons.event_outlined),
                          subtitle: Text(
                            campusDate(context, plan['departure_at']),
                          ),
                          onTap: () => openCampusResource(
                            context,
                            SharedResource('plan', plan['id']),
                          ),
                          trailing:
                              manager || plan['creator_id'] == service.userId
                              ? PopupMenuButton<String>(
                                  onSelected: (action) async {
                                    if (action == 'edit') {
                                      await _plan(context, plan);
                                    } else if (await campusConfirm(
                                      context,
                                      'Delete plan?',
                                      'This removes the plan and its responses, without changing bookings.',
                                    )) {
                                      await campusRun(
                                        'Deleting…',
                                        () => service.action('delete_plan', {
                                          'id': plan['id'],
                                          'circle_id': id,
                                        }),
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Delete'),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Each person books their own seat.',
                    style: campusCaption,
                  ),
                ],
                if ((data['plans'] as List).isEmpty) ...[
                  const CampusSection('Travel plans'),
                  const CampusPanel(
                    child: CampusEmpty(
                      Icons.event_outlined,
                      'Make a plan together',
                      'Choose a destination and time, then let everyone book their own seat.',
                    ),
                  ),
                ],
                const CampusSection('Members'),
                CampusGroup(
                  children: [
                    for (final member in members)
                      ListTile(
                        leading: const CampusIcon(Icons.person_outline_rounded),
                        title: PublicName(
                          id: member['user_id'],
                          service: service,
                        ),
                        subtitle: Text(
                          member['user_id'] == data['owner_id']
                              ? 'Owner'
                              : member['role'] == 'admin'
                              ? 'Administrator'
                              : 'Member',
                        ),
                        onTap: () => openCampusResource(
                          context,
                          SharedResource('profile', member['user_id']),
                        ),
                        trailing:
                            manager &&
                                member['user_id'] != service.userId &&
                                member['user_id'] != data['owner_id']
                            ? PopupMenuButton<String>(
                                onSelected: (action) async {
                                  if (!await campusConfirm(
                                    context,
                                    'Change membership?',
                                    'This changes access to the Circle and its messages.',
                                  ))
                                    return;
                                  await campusRun(
                                    'Updating member…',
                                    () => service.action(
                                      action == 'admin' || action == 'member'
                                          ? 'set_role'
                                          : action,
                                      {
                                        'circle_id': id,
                                        'user_id': member['user_id'],
                                        'role': action,
                                      },
                                    ),
                                  );
                                },
                                itemBuilder: (_) => [
                                  if (owner) ...[
                                    const PopupMenuItem(
                                      value: 'admin',
                                      child: Text('Make administrator'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'member',
                                      child: Text('Make member'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'transfer',
                                      child: Text('Transfer ownership'),
                                    ),
                                  ],
                                  const PopupMenuItem(
                                    value: 'remove_member',
                                    child: Text('Remove member'),
                                  ),
                                ],
                              )
                            : null,
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                CampusPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 4,
                  ),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: Text(
                      manager ? 'Manage Circle' : 'Circle settings',
                      style: campusTitle,
                    ),
                    leading: const Icon(Icons.tune_rounded),
                    children: [
                      if (manager)
                        Wrap(
                          spacing: 8,
                          children: [
                            if (manager)
                              TextButton(
                                onPressed: () => campusForm(
                                  context,
                                  'Edit Circle',
                                  {
                                    'Name': data['name'],
                                    'Description': data['description'],
                                    'Image URL (optional)':
                                        data['image_url'] ?? '',
                                  },
                                  (v) => service.action('edit_circle', {
                                    'circle_id': id,
                                    'name': v['Name'],
                                    'description': v['Description'],
                                    'image_url': v['Image URL (optional)'],
                                  }),
                                ),
                                child: const Text('Edit Circle'),
                              ),
                            if (manager)
                              TextButton(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CampusPeoplePage(
                                      service: service,
                                      onSelect: (user) => campusRun(
                                        'Inviting…',
                                        () => service.action('invite', {
                                          'circle_id': id,
                                          'user_id': user,
                                        }),
                                      ),
                                    ),
                                  ),
                                ),
                                child: const Text('Invite mutual followers'),
                              ),
                          ],
                        ),
                      if (manager && (data['invites'] as List).isNotEmpty)
                        ExpansionTile(
                          title: const Text('Invitations'),
                          children: [
                            for (final invite in data['invites'])
                              ListTile(
                                title: PublicName(
                                  id: invite['recipient'],
                                  service: service,
                                ),
                                subtitle: Text(
                                  invite['status'] == 'pending' &&
                                          DateTime.parse(invite['expires_at'])
                                              .isBefore(DateTime.now())
                                      ? 'Expired'
                                      : campusLabel(invite['status']),
                                ),
                                trailing: invite['status'] == 'pending'
                                    ? TextButton(
                                        onPressed: () => campusRun(
                                          'Revoking…',
                                          () => service.action(
                                            'revoke_invite',
                                            {'id': invite['id']},
                                          ),
                                        ),
                                        child: const Text('Revoke'),
                                      )
                                    : null,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    if (await campusConfirm(
                      context,
                      owner ? 'Delete Circle?' : 'Leave Circle?',
                      owner
                          ? 'All Circle plans and messages will be removed. Existing bookings remain unchanged.'
                          : 'You will lose access to this Circle and its history.',
                    )) {
                      if (await campusRun(
                            'Updating Circle…',
                            () => service.action(
                              owner ? 'delete_circle' : 'leave',
                              {'circle_id': id},
                            ),
                          ) &&
                          context.mounted)
                        Navigator.pop(context);
                    }
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  child: Text(owner ? 'Delete Circle' : 'Leave Circle'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class CampusConversationPage extends StatefulWidget {
  const CampusConversationPage({
    super.key,
    this.circleId,
    this.peerId,
    this.service,
    this.socialService,
    this.initialContext,
    this.photoPicker,
    required this.title,
  });
  final String? circleId, peerId;
  final CampusService? service;
  final SocialService? socialService;
  final ServiceChatContext? initialContext;
  final Future<XFile?> Function()? photoPicker;
  final String title;
  @override
  State<CampusConversationPage> createState() => _CampusConversationPageState();
}

class _CampusConversationPageState extends State<CampusConversationPage> {
  late final service = widget.service ?? CampusService();
  late ServiceChatContext? selectedContext = widget.initialContext;
  final text = TextEditingController();
  final scroll = ScrollController();
  bool busy = false;
  String? retryId, retrySignature, lastRead, pendingPhotoUrl, pendingPhotoId;
  File? pendingPhoto;
  String? sendError;
  ServiceChatContext? pendingPhotoContext;
  int olderGeneration = 0;

  Future<List<Map<String, dynamic>>> load() async {
    final latest = await service.messages(
      circleId: widget.circleId,
      peerId: widget.peerId,
    );
    final result = [...latest];
    for (var i = 0; i < olderGeneration && result.isNotEmpty; i++) {
      final page = await service.messages(
        circleId: widget.circleId,
        peerId: widget.peerId,
        before: result.last,
      );
      result.addAll(page);
      if (page.length < 100) break;
    }
    if (result.isNotEmpty && lastRead != result.first['created_at']) {
      final until = result.first['created_at'] as String;
      await service.action('read', {
        'circle_id': widget.circleId,
        'user_id': widget.peerId,
        'until': until,
      });
      lastRead = until;
    }
    return result;
  }

  Future<void> _sendText() async {
    final body = text.text.trim();
    if (busy || (body.isEmpty && pendingPhoto == null)) return;
    final entry = pendingPhoto == null ? selectedContext : pendingPhotoContext;
    final signature = '${entry?.kind}:${entry?.id}:${pendingPhoto?.path}:$body';
    if (signature != retrySignature) {
      retrySignature = signature;
      retryId = campusRequestId();
    }
    setState(() {
      busy = true;
      sendError = null;
    });
    try {
      if (pendingPhoto != null) {
        pendingPhotoId ??= campusRequestId();
        pendingPhotoUrl ??= await service.uploadConversationPhoto(
          file: pendingPhoto!,
          clientId: pendingPhotoId!,
          peerId: widget.peerId,
          circleId: widget.circleId,
          context: entry,
        );
        await service.sendConversationPhoto(
          imageUrl: pendingPhotoUrl!,
          body: body,
          clientId: retryId!,
          peerId: widget.peerId,
          circleId: widget.circleId,
          context: entry,
        );
      } else if (widget.circleId != null) {
        await service.action('message', {
          'circle_id': widget.circleId,
          'body': body,
          'client_id': retryId,
        });
      } else {
        await service.sendPersonMessage(
          peerId: widget.peerId!,
          body: body,
          clientId: retryId!,
          context: entry,
        );
      }
      if (!mounted) return;
      setState(() {
        text.clear();
        retryId = null;
        retrySignature = null;
        pendingPhoto = null;
        pendingPhotoUrl = null;
        pendingPhotoId = null;
        pendingPhotoContext = null;
      });
      if (scroll.hasClients) {
        await scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => sendError = 'Couldn’t send. Your message is kept. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _sendPhoto() async {
    if (busy || pendingPhoto != null) return;
    setState(() => busy = true);
    try {
      final picked =
          await (widget.photoPicker?.call() ??
              ImagePicker().pickImage(
                source: ImageSource.gallery,
                imageQuality: 80,
                maxWidth: 1600,
                maxHeight: 1600,
              ));
      if (!mounted || picked == null) return;
      final file = File(picked.path);
      if (await file.length() > 8 * 1024 * 1024) {
        if (mounted) {
          setState(() => sendError = 'Choose a photo smaller than 8 MB.');
        }
        return;
      }
      if (mounted) {
        setState(() {
          pendingPhoto = file;
          pendingPhotoContext = selectedContext;
          sendError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => sendError = 'Couldn’t open that photo. Please choose it again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _useContext(ServiceChatContext entry) async {
    if (busy || pendingPhoto != null) return;
    await campusRun('Opening service…', () async {
      final current = await service.chatContext(entry.kind, entry.id);
      if (current.peerId != widget.peerId) {
        throw StateError(
          'This service is now assigned to someone else. Open it from the booking.',
        );
      }
      if (mounted) setState(() => selectedContext = current);
    });
  }

  void _details(ServiceChatContext entry) => showServiceChatDetails(
    context,
    entry,
    service: service,
    onReply: busy || pendingPhoto != null ? null : () => _useContext(entry),
  );

  @override
  void dispose() {
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(
      centerTitle: true,
      actions: [
        if (widget.circleId != null)
          IconButton(
            tooltip: 'Group info',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    CirclePage(id: widget.circleId!, service: service),
              ),
            ),
          ),
      ],
      title: ChatProfileTitle(
        name: widget.title,
        userId: widget.peerId,
        subtitle: widget.circleId != null
            ? 'Group chat'
            : 'Tap to view profile',
        onOpen: widget.peerId == null
            ? null
            : () => openPublicProfile(
                context,
                widget.peerId!,
                service: service,
                socialService: widget.socialService,
              ),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: CampusFeed(
              key: ValueKey(olderGeneration),
              service: service,
              load: load,
              builder: (context, messages) => ListView(
                controller: scroll,
                reverse: true,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                children: [
                  for (final (index, message) in messages.indexed)
                    AttentionViewed(
                      key: ValueKey(
                        '${message['message_source'] ?? 'community'}:${message['id']}',
                      ),
                      kind: message['handoff'] == null ? '' : 'handoff',
                      id: message['id'] as String,
                      service:
                          message['handoff'] == null || !CampusService.enabled
                          ? null
                          : NavigationAttentionService(
                              client: service.client,
                              updates: service,
                            ),
                      child: CampusMessage(
                        message: message,
                        mine: message['sender_id'] == service.userId,
                        circle: widget.circleId != null,
                        showContext:
                            index + 1 == messages.length ||
                            message['service_kind'] !=
                                messages[index + 1]['service_kind'] ||
                            message['service_id'] !=
                                messages[index + 1]['service_id'],
                        onOpenService: _details,
                        onHandoffChanged: service.notifyChanges,
                        onOpenProfile: (id) => openPublicProfile(
                          context,
                          id,
                          service: service,
                          socialService: widget.socialService,
                        ),
                      ),
                    ),
                  if (messages.length >= (olderGeneration + 1) * 100)
                    TextButton(
                      onPressed: () => setState(() => olderGeneration++),
                      child: const Text('Load earlier messages'),
                    ),
                  if (messages.isEmpty)
                    const CampusEmpty(
                      Icons.chat_bubble_outline,
                      'Start the conversation',
                      'Say hello. Your messages will appear here.',
                    ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: context.khidma.card,
              border: Border(top: BorderSide(color: Color(0xFFEFE8EC))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.topCenter,
                  child: selectedContext == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ServiceContextCard(
                            details: selectedContext!,
                            compact: true,
                            onTap: () => _details(selectedContext!),
                            onClear: busy || pendingPhoto != null
                                ? null
                                : () => setState(() => selectedContext = null),
                          ),
                        ),
                ),
                if (pendingPhoto != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            pendingPhoto!,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.square(
                              dimension: 56,
                              child: Icon(Icons.photo_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Photo ready\nAdd a caption or tap send',
                            style: campusCaption,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Discard photo',
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  pendingPhotoUrl = null;
                                  pendingPhotoId = null;
                                  pendingPhotoContext = null;
                                  pendingPhoto = null;
                                  sendError = null;
                                }),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                if (sendError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            sendError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: busy ? null : _sendText,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Send photo',
                      onPressed: busy || pendingPhoto != null
                          ? null
                          : _sendPhoto,
                      icon: const Icon(Icons.photo_outlined),
                    ),
                    Expanded(
                      child: TextField(
                        controller: text,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 4000,
                        readOnly: busy,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: pendingPhoto != null
                              ? 'Add a caption…'
                              : selectedContext == null
                              ? 'Message'
                              : 'Message about this service',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: text,
                      builder: (_, value, _) => IconButton.filled(
                        tooltip: 'Send message',
                        icon: busy
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.arrow_upward_rounded),
                        onPressed:
                            busy ||
                                (value.text.trim().isEmpty &&
                                    pendingPhoto == null)
                            ? null
                            : _sendText,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class CampusMessage extends StatelessWidget {
  const CampusMessage({
    super.key,
    required this.message,
    required this.mine,
    required this.circle,
    this.onOpenProfile,
    this.onOpenService,
    this.handoffService,
    this.onHandoffChanged,
    this.showContext = true,
  });
  final Map<String, dynamic> message;
  final bool mine, circle;
  final bool showContext;
  final JobHandoffService? handoffService;
  final VoidCallback? onHandoffChanged;
  final ValueChanged<String>? onOpenProfile;
  final ValueChanged<ServiceChatContext>? onOpenService;

  @override
  Widget build(BuildContext context) {
    if (message['handoff'] is Map) {
      return Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .9,
          ),
          margin: const EdgeInsets.only(bottom: 14),
          child: JobHandoffChatCard(
            offer: JobHandoff.fromMap(
              Map<String, dynamic>.from(message['handoff'] as Map),
            ),
            service: handoffService,
            onChanged: onHandoffChanged,
          ),
        ),
      );
    }
    final body = message['body'] as String? ?? '';
    final entry = ServiceChatContext.fromMessage(message);
    final image = message['image_url'] as String?;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .8,
        ),
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (!mine && circle)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: message['sender_id'] == null
                      ? null
                      : () {
                          final id = message['sender_id'] as String;
                          if (onOpenProfile != null) {
                            onOpenProfile!(id);
                          } else {
                            openPublicProfile(context, id);
                          }
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      message['sender_name'] ?? 'Former member',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: context.khidma.accent,
                      ),
                    ),
                  ),
                ),
              ),
            if (entry != null && showContext) ...[
              ServiceContextCard(
                details: entry,
                compact: true,
                onTap: onOpenService == null
                    ? null
                    : () => onOpenService!(entry),
              ),
              const SizedBox(height: 5),
            ],
            if (message['image_unavailable'] == true)
              Container(
                width: 220,
                height: 100,
                decoration: BoxDecoration(
                  color: context.khidma.card,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Text('Photo unavailable', style: campusCaption),
                ),
              ),
            if (image != null && image.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: GestureDetector(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => Dialog(
                      child: Stack(
                        children: [
                          InteractiveViewer(
                            child: Image.network(
                              image,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text('Photo unavailable'),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            child: CloseButton(
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  child: Image.network(
                    image,
                    width: 240,
                    height: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(
                      width: 200,
                      height: 80,
                      child: Center(
                        child: Text('Photo unavailable', style: campusCaption),
                      ),
                    ),
                  ),
                ),
              ),
              if (body.isNotEmpty) const SizedBox(height: 5),
            ],
            if (body.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: mine
                      ? context.khidma.actionSurface
                      : context.khidma.card,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(mine ? 18 : 4),
                    bottomRight: Radius.circular(mine ? 4 : 18),
                  ),
                ),
                child: Text(
                  body,
                  style: TextStyle(
                    color: mine ? Colors.white : context.khidma.ink,
                    height: 1.4,
                    fontSize: 15,
                  ),
                ),
              ),
            if (message['content_kind'] != null) ...[
              if (body.isNotEmpty) const SizedBox(height: 4),
              SharedContentCard(
                resource: SharedResource(
                  message['content_kind'],
                  message['content_id'],
                ),
                resolved: true,
                preview: message['preview'] == null
                    ? null
                    : Map<String, dynamic>.from(message['preview']),
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
              child: Text(
                campusDate(context, message['created_at']),
                style: campusCaption.copyWith(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
