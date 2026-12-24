import '../widgets/group_photo.dart';
import '../widgets/app_overlay.dart';

import 'dart:async';

import 'create_group_page.dart';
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
import 'public_profile_page.dart';
import '../widgets/community_identity.dart';

class CommunityPage extends StatefulWidget {
  const CommunityPage({
    super.key,
    this.service,
    this.socialService,
    this.attentionService,
    this.initialUnreadOnly = false,
  });
  final NavigationAttentionService? attentionService;
  final CampusService? service;
  final SocialService? socialService;
  final bool initialUnreadOnly;

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  late final service = widget.service ?? CampusService();
  final search = TextEditingController();
  String query = '';
  int reload = 0;
  late bool unreadOnly = widget.initialUnreadOnly;
  Timer? debounce;
  String peopleQuery = '';

  void _search(String value) {
    debounce?.cancel();
    setState(() => query = value.trim().toLowerCase());
    debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => peopleQuery = value.trim());
    });
  }

  @override
  void dispose() {
    debounce?.cancel();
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

  Future<void> _createGroup() async {
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => CreateGroupPage(service: service)),
    );
    if (id != null && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CirclePage(id: id, service: service),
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
      actions: [
        IconButton(
          tooltip: 'New group',
          onPressed: _createGroup,
          icon: const Icon(Icons.group_add_outlined),
        ),
        const NotificationsButton(),
      ],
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
                'avatar_url': circle['image_url'],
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
                (row) =>
                    !unreadOnly ||
                    ((row['unread'] as num?) ?? 0) +
                            ((row['attention'] as num?) ?? 0) >
                        0,
              )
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
                onChanged: _search,
                onSubmitted: (value) {
                  debounce?.cancel();
                  setState(() => peopleQuery = value.trim());
                  FocusScope.of(context).unfocus();
                },
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search names or groups',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            search.clear();
                            debounce?.cancel();
                            setState(() {
                              query = '';
                              peopleQuery = '';
                            });
                          },
                        ),
                ),
              ),
              if (invites.isNotEmpty) ...[
                const SizedBox(height: KhidmaLayout.itemGap),
                _CommunityRequests(
                  invites: invites,
                  attentionService: widget.attentionService,
                ),
              ],
              const SizedBox(height: KhidmaLayout.sectionGap),
              Text(
                query.isEmpty ? 'Chats' : 'Existing chats',
                style: KhidmaLayout.sectionTitle,
              ),
              const SizedBox(height: KhidmaLayout.itemGap),
              if (unreadOnly ||
                  conversations.any(
                    (row) =>
                        ((row['unread'] as num?) ?? 0) +
                            ((row['attention'] as num?) ?? 0) >
                        0,
                  ))
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilterChip(
                    label: const Text('Unread'),
                    selected: unreadOnly,
                    onSelected: (selected) =>
                        setState(() => unreadOnly = selected),
                  ),
                ),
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
                  unreadOnly
                      ? 'You’re all caught up'
                      : query.isEmpty
                      ? 'No chats yet'
                      : 'No matching chats',
                  unreadOnly
                      ? 'There are no unread chats or handovers to review.'
                      : query.isEmpty
                      ? 'Search a name or create a group to start a conversation.'
                      : 'People you haven’t chatted with appear below.',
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
                          avatar: row['circle_id'] == null
                              ? null
                              : GroupAvatar(
                                  service: service,
                                  reference: row['avatar_url'] as String?,
                                ),
                          source: row['source'],
                          title: row['title'] ?? 'Conversation',
                          preview: ((row['attention'] as num?) ?? 0) > 0
                              ? 'Job handover to review'
                              : row['preview'] ??
                                    (row['circle_id'] != null
                                        ? 'Group · No messages yet'
                                        : 'No messages yet'),
                          timestamp: row['time'],
                          unread: (row['unread'] as num?)?.toInt() ?? 0,
                          needsAttention: ((row['attention'] as num?) ?? 0) > 0,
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
              if (peopleQuery.isNotEmpty && peopleQuery.toLowerCase() == query)
                _CommunityPeopleResults(
                  key: ValueKey(peopleQuery),
                  query: peopleQuery,
                  service: service,
                  socialService: widget.socialService,
                  existingPeers: conversations
                      .map((row) => row['peer_id'])
                      .whereType<String>()
                      .toSet(),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// Search suggestions never create a conversation until the user sends a message.
class _CommunityPeopleResults extends StatefulWidget {
  const _CommunityPeopleResults({
    super.key,
    required this.query,
    required this.service,
    required this.existingPeers,
    this.socialService,
  });
  final String query;
  final CampusService service;
  final SocialService? socialService;
  final Set<String> existingPeers;

  @override
  State<_CommunityPeopleResults> createState() =>
      _CommunityPeopleResultsState();
}

class _CommunityPeopleResultsState extends State<_CommunityPeopleResults> {
  late final social =
      widget.socialService ?? (CampusService.enabled ? SocialService() : null);
  late Future<List<Map<String, dynamic>>> results = load();
  final people = <Map<String, dynamic>>[];
  int offset = 0;
  bool more = false;

  Future<List<Map<String, dynamic>>> load() async {
    final rows = social == null
        ? await widget.service.people(widget.query)
        : socialRows(
            (await social!.people(
              search: widget.query,
              offset: offset,
            ))['people'],
          );
    more = social != null && rows.length >= 30;
    final page = rows.take(30).toList();
    for (final person in page) {
      if (!people.any((row) => row['id'] == person['id'])) people.add(person);
    }
    offset += page.length;
    return people;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: KhidmaLayout.sectionGap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Start a new chat', style: KhidmaLayout.sectionTitle),
        const SizedBox(height: KhidmaLayout.itemGap),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: results,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton.icon(
                onPressed: () => setState(() => results = load()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Could not search people. Retry'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            final matches = snapshot.data!
                .where(
                  (person) =>
                      !widget.existingPeers.contains(person['id']) &&
                      (social == null || person['id'] != social!.userId),
                )
                .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (matches.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('No new people found.', style: campusCaption),
                  ),
                if (matches.isNotEmpty)
                  _CommunitySurface(
                    child: Column(
                      children: [
                        for (final (index, person) in matches.indexed) ...[
                          if (index > 0)
                            const Divider(indent: 80, endIndent: 16),
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: CommunityAvatar(
                              name: person['name'] ?? 'Member',
                              url: person['avatar_url'],
                            ),
                            title: Text(person['name'] ?? 'Member'),
                            subtitle: const Text('No previous chat'),
                            onTap: () => openPublicProfile(
                              context,
                              person['id'],
                              service: widget.service,
                              socialService: social,
                            ),
                            trailing: IconButton(
                              tooltip: 'Message ${person['name'] ?? 'member'}',
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => CampusConversationPage(
                                    service: widget.service,
                                    socialService: social,
                                    peerId: person['id'],
                                    title: person['name'] ?? 'Member',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (more)
                  TextButton(
                    onPressed: () => setState(() => results = load()),
                    child: const Text('More people'),
                  ),
              ],
            );
          },
        ),
      ],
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

class CirclePage extends StatefulWidget {
  const CirclePage({super.key, required this.id, this.service});
  final String id;
  final CampusService? service;
  @override
  State<CirclePage> createState() => _CirclePageState();
}

class _CirclePageState extends State<CirclePage> {
  late final service = widget.service ?? CampusService();
  String get id => widget.id;
  final memberSearch = TextEditingController();
  bool busy = false, descriptionExpanded = false;
  String query = '';

  @override
  void dispose() {
    memberSearch.dispose();
    super.dispose();
  }

  Future<bool> confirm(
    String title,
    String message,
    String action, {
    bool destructive = false,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                    )
                  : null,
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> perform(
    String label,
    Future<void> Function() action,
    String success,
  ) async {
    if (busy) return false;
    setState(() => busy = true);
    try {
      await AppOverlay.run(label, action);
      if (mounted) await AppOverlay.success(success);
      return true;
    } on GroupException catch (error) {
      if (mounted) await AppOverlay.error('Group not updated', error.message);
    } catch (_) {
      if (mounted) {
        await AppOverlay.error(
          'Group not updated',
          'Please try again. Your existing group information is unchanged.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    return false;
  }

  Future<void> editField(String field, String value) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _GroupInfoFieldEditor(
        field: field,
        initialValue: value,
        onSave: (value) => service.updateGroupField(id, field, value),
      ),
    );
    if (saved == true && mounted) {
      if (field == 'description') setState(() => descriptionExpanded = false);
      await AppOverlay.success(
        field == 'name' ? 'Group name updated' : 'Description updated',
      );
    }
  }

  Future<void> viewPhoto(String reference) async {
    try {
      final url = await service.groupPhotoUrl(reference);
      if (url == null || !mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Close photo',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Couldn’t load this photo. Try again.'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (_) {
      if (mounted) AppOverlay.error('Photo unavailable', 'Please try again.');
    }
  }

  Future<void> photoActions(String? reference) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reference != null)
              ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('View photo'),
                onTap: () => Navigator.pop(context, 'view'),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            if (reference != null)
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'view') {
      await viewPhoto(reference!);
      return;
    }
    if (choice == 'remove') {
      await perform(
        'Removing group photo…',
        () => service.setGroupPhoto(id, null),
        'Group photo removed',
      );
      return;
    }
    try {
      final photo = await pickGroupPhotoFromSource(
        choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
      if (photo == null || !mounted) return;
      await perform('Updating group photo…', () async {
        final reference = await service.uploadGroupPhoto(
          file: photo,
          groupId: id,
          clientId: campusRequestId(),
        );
        await service.setGroupPhoto(id, reference);
      }, 'Group photo updated');
    } catch (_) {
      if (mounted) {
        AppOverlay.error('Couldn’t open photos', 'Please try again.');
      }
    }
  }

  Future<void> addMembers(List<Map<String, dynamic>> members) async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateGroupPage(
          service: service,
          groupId: id,
          existingMembers: {
            for (final member in members) member['user_id'] as String,
          },
        ),
      ),
    );
    if (result != null && mounted) await AppOverlay.success('Members added');
  }

  Future<void> memberActions(
    Map<String, dynamic> member,
    Map<String, dynamic> data, {
    required bool owner,
    required bool manager,
  }) async {
    final target = member['user_id'] as String;
    final name = member['name'] as String? ?? 'Campus member';
    final targetOwner = target == data['owner_id'];
    final targetAdmin = member['role'] == 'admin';
    final canManage = target != service.userId && !targetOwner;
    final canRemove = manager && canManage && (owner || !targetAdmin);
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: CommunityAvatar(
                  name: name,
                  url: member['avatar_url'] as String?,
                  radius: 22,
                ),
                title: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  targetOwner
                      ? 'Group owner'
                      : targetAdmin
                      ? 'Group admin'
                      : 'Group member',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('View profile'),
                onTap: () => Navigator.pop(context, 'profile'),
              ),
              if (target != service.userId)
                ListTile(
                  leading: const Icon(Icons.chat_bubble_outline_rounded),
                  title: const Text('Message'),
                  onTap: () => Navigator.pop(context, 'message'),
                ),
              if (owner && canManage) ...[
                ListTile(
                  leading: const Icon(Icons.admin_panel_settings_outlined),
                  title: Text(
                    targetAdmin ? 'Dismiss as admin' : 'Make group admin',
                  ),
                  onTap: () =>
                      Navigator.pop(context, targetAdmin ? 'member' : 'admin'),
                ),
                ListTile(
                  leading: const Icon(Icons.manage_accounts_outlined),
                  title: const Text('Transfer ownership'),
                  onTap: () => Navigator.pop(context, 'transfer'),
                ),
              ],
              if (canRemove)
                ListTile(
                  leading: Icon(
                    Icons.person_remove_outlined,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    'Remove from group',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  onTap: () => Navigator.pop(context, 'remove_member'),
                ),
              if (manager && !owner && targetAdmin && !targetOwner)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Only the group owner can manage other admins.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'profile') {
      await openPublicProfile(context, target, service: service);
      return;
    }
    if (choice == 'message') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CampusConversationPage(
            peerId: target,
            title: name,
            service: service,
          ),
        ),
      );
      return;
    }
    final (title, message, button) = switch (choice) {
      'remove_member' => (
        'Remove $name?',
        'They will no longer receive messages from this group.',
        'Remove',
      ),
      'admin' => (
        'Make $name an admin?',
        'They will be able to edit group details and add or remove members.',
        'Make admin',
      ),
      'member' => (
        'Dismiss $name as admin?',
        'They will stay in the group as a member.',
        'Dismiss admin',
      ),
      _ => (
        'Transfer ownership to $name?',
        'You will no longer have owner-only controls for this group.',
        'Transfer',
      ),
    };
    if (!await confirm(
          title,
          message,
          button,
          destructive: choice == 'remove_member',
        ) ||
        !mounted) {
      return;
    }
    await perform(
      'Updating member…',
      () => service.groupAction(
        choice == 'admin' || choice == 'member' ? 'set_role' : choice,
        {
          'circle_id': id,
          'user_id': target,
          if (choice == 'admin' || choice == 'member') 'role': choice,
        },
      ),
      choice == 'remove_member'
          ? 'Member removed'
          : choice == 'transfer'
          ? 'Ownership transferred'
          : 'Member role updated',
    );
  }

  Future<void> exitGroup(bool owner) async {
    if (!await confirm(
          owner ? 'Delete this group?' : 'Leave this group?',
          owner
              ? 'The group, its messages and travel plans will be deleted. Existing service bookings remain unchanged.'
              : 'You will lose access to this group and its messages.',
          owner ? 'Delete group' : 'Leave group',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      await AppOverlay.run(
        owner ? 'Deleting group…' : 'Leaving group…',
        () => service.groupAction(owner ? 'delete_circle' : 'leave', {
          'circle_id': id,
        }),
      );
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      await AppOverlay.success(owner ? 'Group deleted' : 'You left the group');
    } on GroupException catch (error) {
      if (mounted) await AppOverlay.error('Group not updated', error.message);
    } catch (_) {
      if (mounted) {
        await AppOverlay.error('Group not updated', 'Please try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget surface(
    Widget child, {
    EdgeInsetsGeometry padding = const EdgeInsets.all(20),
  }) => Material(
    color: context.khidma.card,
    shape: RoundedRectangleBorder(
      borderRadius: KhidmaLayout.cardRadius,
      side: BorderSide(color: context.khidma.softGreen),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );

  Widget description(String value, bool manager, String? createdAt) => surface(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Description',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            if (manager)
              IconButton(
                tooltip: 'Edit group description',
                onPressed: busy ? null : () => editField('description', value),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
          ],
        ),
        if (value.isEmpty)
          manager
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: busy
                        ? null
                        : () => editField('description', value),
                    child: const Text('Add a group description'),
                  ),
                )
              : Text(
                  'No description yet.',
                  style: TextStyle(color: context.khidma.mutedInk),
                )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final style = DefaultTextStyle.of(context).style.merge(
                TextStyle(fontSize: 14, height: 1.5, color: context.khidma.ink),
              );
              final painter = TextPainter(
                text: TextSpan(text: value, style: style),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 3,
              )..layout(maxWidth: constraints.maxWidth);
              final overflow = painter.didExceedMaxLines;
              painter.dispose();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    value,
                    style: style,
                    maxLines: descriptionExpanded ? null : 3,
                    overflow: descriptionExpanded
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                  ),
                  if (overflow || descriptionExpanded)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(
                          () => descriptionExpanded = !descriptionExpanded,
                        ),
                        child: Text(
                          descriptionExpanded ? 'Show less' : 'Read more',
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        if (createdAt != null && DateTime.tryParse(createdAt) != null) ...[
          const SizedBox(height: 12),
          Text(
            'Created ${MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(createdAt).toLocal())}',
            style: TextStyle(fontSize: 11.5, color: context.khidma.mutedInk),
          ),
        ],
      ],
    ),
  );

  Widget memberTile(
    Map<String, dynamic> member,
    Map<String, dynamic> data,
    bool owner,
    bool manager,
  ) {
    final self = member['user_id'] == service.userId;
    final name = member['name'] as String? ?? (self ? 'You' : 'Campus member');
    final label = self && name != 'You' ? '$name (You)' : name;
    final role = member['user_id'] == data['owner_id']
        ? 'Owner'
        : member['role'] == 'admin'
        ? 'Admin'
        : null;
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    Widget badge() => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: context.khidma.softGreen,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        role!,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: context.khidma.primary,
        ),
      ),
    );
    return ListTile(
      key: ValueKey('group-member-${member['user_id']}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      leading: CommunityAvatar(
        name: name,
        url: member['avatar_url'] as String?,
        radius: 21,
      ),
      title: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      subtitle: large && role != null
          ? Align(alignment: Alignment.centerLeft, child: badge())
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!large && role != null) badge(),
          if (!self) ...[
            const SizedBox(width: 6),
            const Icon(Icons.more_vert_rounded, size: 20),
          ],
        ],
      ),
      onTap: busy
          ? null
          : () => memberActions(member, data, owner: owner, manager: manager),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(centerTitle: true, title: const Text('Group info')),
    body: PageRefresh(
      child: CampusFeed<Map<String, dynamic>>(
        service: service,
        load: () => service.circle(id),
        builder: (context, data) {
          final members = List<Map<String, dynamic>>.from(
            data['members'] as List,
          );
          final me = members
              .where((member) => member['user_id'] == service.userId)
              .firstOrNull;
          final owner = data['owner_id'] == service.userId;
          final manager = owner || me?['role'] == 'admin';
          int rank(Map<String, dynamic> member) =>
              member['user_id'] == data['owner_id']
              ? 0
              : member['role'] == 'admin'
              ? 1
              : 2;
          members.sort((a, b) {
            final role = rank(a).compareTo(rank(b));
            return role != 0
                ? role
                : '${a['name']}'.toLowerCase().compareTo(
                    '${b['name']}'.toLowerCase(),
                  );
          });
          final visible = members
              .where(
                (member) =>
                    '${member['name'] ?? 'Campus member'} ${member['user_id'] == service.userId ? 'you' : ''}'
                        .toLowerCase()
                        .contains(query),
              )
              .toList();
          final photo = data['image_url'] as String?;
          final plans = List<Map<String, dynamic>>.from(
            data['plans'] as List? ?? [],
          );
          final invites = List<Map<String, dynamic>>.from(
            data['invites'] as List? ?? [],
          ).where((invite) => invite['status'] == 'pending').toList();
          return ListView(
            padding: KhidmaLayout.pagePadding,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              const SizedBox(height: 4),
              Center(
                child: SizedBox.square(
                  dimension: 104,
                  child: Stack(
                    children: [
                      GroupAvatar(
                        service: service,
                        reference: photo,
                        size: 104,
                        tooltip: manager
                            ? 'Edit group photo'
                            : 'View group photo',
                        onTap: busy
                            ? null
                            : manager
                            ? () => photoActions(photo)
                            : photo == null
                            ? null
                            : () => viewPhoto(photo),
                      ),
                      if (manager)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: IgnorePointer(
                            child: CircleAvatar(
                              radius: 16,
                              backgroundColor: context.khidma.actionSurface,
                              child: const Icon(
                                Icons.photo_camera_outlined,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (manager) const SizedBox(width: 48),
                  Expanded(
                    child: Text(
                      data['name'] as String? ?? 'Group',
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ),
                  if (manager)
                    IconButton(
                      tooltip: 'Edit group name',
                      onPressed: busy
                          ? null
                          : () => editField(
                              'name',
                              data['name'] as String? ?? '',
                            ),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Group · ${members.length} ${members.length == 1 ? 'member' : 'members'}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.khidma.mutedInk),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => CampusConversationPage(
                                circleId: id,
                                title: data['name'] as String? ?? 'Group',
                                service: service,
                              ),
                            ),
                          ),
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 19,
                    ),
                    label: const Text('Open chat'),
                  ),
                  if (manager)
                    FilledButton.icon(
                      onPressed: busy ? null : () => addMembers(members),
                      icon: const Icon(Icons.person_add_alt_outlined, size: 19),
                      label: const Text('Add members'),
                    ),
                ],
              ),
              const SizedBox(height: KhidmaLayout.sectionGap),
              description(
                data['description'] as String? ?? '',
                manager,
                data['created_at'] as String?,
              ),
              const SizedBox(height: KhidmaLayout.sectionGap),
              Text(
                '${members.length} ${members.length == 1 ? 'member' : 'members'}',
                style: KhidmaLayout.sectionTitle,
              ),
              const SizedBox(height: 12),
              surface(
                Column(
                  children: [
                    if (members.length > 5 || query.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: TextField(
                          controller: memberSearch,
                          onChanged: (value) => setState(
                            () => query = value.trim().toLowerCase(),
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search members',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear member search',
                                    onPressed: () => setState(() {
                                      memberSearch.clear();
                                      query = '';
                                    }),
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                          ),
                        ),
                      ),
                    if (data['member_profiles_error'] == true)
                      TextButton.icon(
                        onPressed: service.notifyChanges,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Couldn’t load member names. Retry'),
                      ),
                    if (visible.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('No members found'),
                      ),
                    for (final (index, member) in visible.indexed) ...[
                      if (index > 0)
                        const Divider(height: 1, indent: 72, endIndent: 16),
                      memberTile(member, data, owner, manager),
                    ],
                  ],
                ),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: KhidmaLayout.sectionGap),
              surface(
                Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.event_outlined,
                        color: context.khidma.accent,
                      ),
                      title: const Text('Plan a trip'),
                      subtitle: const Text('Choose a time and place together'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: busy ? null : () => _plan(context),
                    ),
                    if (plans.isNotEmpty)
                      ExpansionTile(
                        title: Text('Travel plans · ${plans.length}'),
                        shape: const Border(),
                        collapsedShape: const Border(),
                        children: [
                          for (final plan in plans)
                            ListTile(
                              title: Text(
                                plan['destination'] as String? ?? 'Travel plan',
                              ),
                              subtitle: Text(
                                campusDate(context, plan['departure_at']),
                              ),
                              onTap: () => openCampusResource(
                                context,
                                SharedResource('plan', plan['id']),
                              ),
                              trailing:
                                  manager ||
                                      plan['creator_id'] == service.userId
                                  ? PopupMenuButton<String>(
                                      onSelected: (action) async {
                                        if (action == 'edit') {
                                          await _plan(context, plan);
                                        } else if (await confirm(
                                          'Delete this plan?',
                                          'This removes the travel plan and its responses. Existing bookings remain unchanged.',
                                          'Delete',
                                          destructive: true,
                                        )) {
                                          await campusRun(
                                            'Deleting plan…',
                                            () =>
                                                service.action('delete_plan', {
                                                  'id': plan['id'],
                                                  'circle_id': id,
                                                }),
                                          );
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('Edit plan'),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Delete plan'),
                                        ),
                                      ],
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    if (manager && invites.isNotEmpty)
                      ExpansionTile(
                        title: const Text('Previous invitations'),
                        shape: const Border(),
                        collapsedShape: const Border(),
                        children: [
                          for (final invite in invites)
                            ListTile(
                              title: PublicName(
                                id: invite['recipient'],
                                service: service,
                              ),
                              subtitle: Text(
                                campusDate(context, invite['expires_at']),
                              ),
                              trailing: TextButton(
                                onPressed: () => perform(
                                  'Revoking invitation…',
                                  () => service.groupAction('revoke_invite', {
                                    'id': invite['id'],
                                  }),
                                  'Invitation revoked',
                                ),
                                child: const Text('Revoke'),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: KhidmaLayout.sectionGap),
              surface(
                ListTile(
                  leading: Icon(
                    owner ? Icons.delete_outline_rounded : Icons.logout_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    owner ? 'Delete group' : 'Leave group',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: busy ? null : () => exitGroup(owner),
                ),
                padding: EdgeInsets.zero,
              ),
              if (owner && members.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'To leave without deleting the group, transfer ownership from a member’s options.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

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
            load: () => service.client.rpc('campus_plan_rides'),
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
        await service.action('save_plan', {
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
}

class _GroupInfoFieldEditor extends StatefulWidget {
  const _GroupInfoFieldEditor({
    required this.field,
    required this.initialValue,
    required this.onSave,
  });
  final String field, initialValue;
  final Future<void> Function(String) onSave;
  @override
  State<_GroupInfoFieldEditor> createState() => _GroupInfoFieldEditorState();
}

class _GroupInfoFieldEditorState extends State<_GroupInfoFieldEditor> {
  late final controller = TextEditingController(text: widget.initialValue);
  final form = GlobalKey<FormState>();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.onSave(controller.text.trim());
      if (mounted) Navigator.pop(context, true);
    } on GroupException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Couldn’t save your changes. Please try again.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.field == 'name'
                            ? 'Edit group name'
                            : 'Edit description',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cancel editing',
                      onPressed: saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: controller,
                  enabled: !saving,
                  autofocus: true,
                  maxLength: widget.field == 'name' ? 80 : 1000,
                  minLines: widget.field == 'name' ? 1 : 3,
                  maxLines: widget.field == 'name' ? 1 : 6,
                  textCapitalization: widget.field == 'name'
                      ? TextCapitalization.words
                      : TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: widget.field == 'name'
                        ? 'Group name'
                        : 'Description (optional)',
                  ),
                  validator: (value) =>
                      widget.field == 'name' &&
                          (value == null || value.trim().isEmpty)
                      ? 'Enter a group name'
                      : null,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: saving ? null : save,
                  child: saving
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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
      title: widget.circleId != null
          ? RefreshStreamBuilder<Map<String, dynamic>?>(
              createStream: () =>
                  service.watch(() => service.groupIdentity(widget.circleId!)),
              builder: (context, snapshot) => InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        CirclePage(id: widget.circleId!, service: service),
                  ),
                ),
                child: Row(
                  children: [
                    GroupAvatar(
                      service: service,
                      reference: snapshot.data?['image_url'] as String?,
                      size: 32,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            snapshot.data?['name'] as String? ?? widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Tap for group info',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.khidma.mutedInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ChatProfileTitle(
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
                  for (final (index, message) in messages.indexed) ...[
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
                    if (widget.circleId != null &&
                        (index + 1 == messages.length ||
                            _groupMessageDay(message['created_at']) !=
                                _groupMessageDay(
                                  messages[index + 1]['created_at'],
                                )))
                      _GroupChatDateDivider(value: message['created_at']),
                  ],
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
              border: Border(top: BorderSide(color: context.khidma.softGreen)),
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
    if (circle) {
      return _GroupChatMessage(
        message: message,
        mine: mine,
        onOpenProfile: onOpenProfile ?? (id) => openPublicProfile(context, id),
        contextCard: entry == null || !showContext
            ? null
            : ServiceContextCard(
                details: entry,
                compact: true,
                onTap: onOpenService == null
                    ? null
                    : () => onOpenService!(entry),
              ),
      );
    }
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
              _CampusMessagePhoto(url: image),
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

class _CampusMessagePhoto extends StatelessWidget {
  const _CampusMessagePhoto({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: Stack(
            children: [
              InteractiveViewer(
                child: Image.network(
                  url,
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
                child: CloseButton(onPressed: () => Navigator.pop(context)),
              ),
            ],
          ),
        ),
      ),
      child: Image.network(
        url,
        width: 240,
        height: 200,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox(
          width: 200,
          height: 80,
          child: Center(child: Text('Photo unavailable', style: campusCaption)),
        ),
      ),
    ),
  );
}

DateTime? _groupMessageDay(dynamic value) {
  final date = value is String ? DateTime.tryParse(value)?.toLocal() : null;
  return date == null ? null : DateTime(date.year, date.month, date.day);
}

class _GroupChatDateDivider extends StatelessWidget {
  const _GroupChatDateDivider({required this.value});
  final dynamic value;
  @override
  Widget build(BuildContext context) {
    final day = _groupMessageDay(value);
    if (day == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final label = day == today
        ? 'Today'
        : day == yesterday
        ? 'Yesterday'
        : MaterialLocalizations.of(context).formatMediumDate(day);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 20),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.khidma.softGreen,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: context.khidma.mutedInk,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupChatMessage extends StatelessWidget {
  const _GroupChatMessage({
    required this.message,
    required this.mine,
    required this.onOpenProfile,
    this.contextCard,
  });
  final Map<String, dynamic> message;
  final bool mine;
  final ValueChanged<String> onOpenProfile;
  final Widget? contextCard;

  @override
  Widget build(BuildContext context) {
    final sender = message['sender_id'] as String?;
    final rawName = (message['sender_name'] as String?)?.trim();
    final name = sender == null
        ? 'Former member'
        : rawName?.isNotEmpty == true
        ? rawName!
        : 'Group member';
    final body = message['body'] as String? ?? '';
    final image = message['image_url'] as String?;
    final date = DateTime.tryParse(message['created_at'] as String? ?? '')
        ?.toLocal();
    final time = date == null
        ? ''
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(date),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
    final VoidCallback? open = sender == null
        ? null
        : () => onOpenProfile(sender);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          mainAxisAlignment: mine
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!mine) ...[
              Semantics(
                button: open != null,
                label: open == null ? name : 'View $name’s profile',
                excludeSemantics: true,
                child: Tooltip(
                  message: open == null ? name : 'View profile',
                  child: InkResponse(
                    key: ValueKey('group-sender-avatar-${message['id']}'),
                    onTap: open,
                    customBorder: const CircleBorder(),
                    child: SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: CommunityAvatar(
                          name: name,
                          url: message['sender_avatar_url'] as String?,
                          radius: 17,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Container(
                key: ValueKey('group-message-bubble-${message['id']}'),
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * (mine ? .84 : .86),
                ),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(
                  color: mine
                      ? context.khidma.actionSurface
                      : context.khidma.card,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(mine ? 16 : 4),
                    bottomRight: Radius.circular(mine ? 4 : 16),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!mine)
                          Semantics(
                            button: open != null,
                            child: InkWell(
                              key: ValueKey(
                                'group-sender-name-${message['id']}',
                              ),
                              borderRadius: BorderRadius.circular(6),
                              onTap: open,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: 4,
                                  bottom: 8,
                                ),
                                child: Text(
                                  name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: context.khidma.accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (contextCard != null) ...[
                          contextCard!,
                          const SizedBox(height: 6),
                        ],
                        if (message['image_unavailable'] == true)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Text('Photo unavailable'),
                          ),
                        if (image?.isNotEmpty == true) ...[
                          _CampusMessagePhoto(url: image!),
                          if (body.isNotEmpty) const SizedBox(height: 8),
                        ],
                        if (body.isNotEmpty)
                          Text(
                            body,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.4,
                              color: mine ? Colors.white : context.khidma.ink,
                            ),
                          ),
                        if (message['content_kind'] != null) ...[
                          if (body.isNotEmpty) const SizedBox(height: 6),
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
                      ],
                    ),
                    if (time.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.2,
                          color: mine
                              ? Colors.white.withValues(alpha: .75)
                              : context.khidma.mutedInk,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
