import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../pages/campus_resource_page.dart';
import '../pages/campus_radar_page.dart';
import 'campus_ui.dart';
import 'khidma_design.dart';
import 'radar_public_place_fields.dart';

class CampusPublishButton extends StatelessWidget {
  const CampusPublishButton({super.key, required this.resource});
  final SharedResource resource;
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: CampusService().preview(resource),
    builder: (context, snapshot) => snapshot.data?['can_publish'] == true
        ? IconButton(
            tooltip: resource.kind == 'plan'
                ? 'Manage Circle meeting point'
                : resource.kind == 'carpool'
                ? 'Manage destination on Radar'
                : 'Manage item location on Radar',
            icon: const Icon(Icons.add_location_alt_outlined),
            onPressed: () async {
              if (resource.kind == 'carpool' || resource.kind == 'listing') {
                await manageRadarPublicPlaces(
                  context,
                  resource.kind,
                  resource.id,
                );
              } else {
                if (context.mounted)
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          CampusRadarPage(publishResource: resource),
                    ),
                  );
              }
            },
          )
        : const SizedBox.shrink(),
  );
}

Future<void> showCampusShare(
  BuildContext context,
  SharedResource resource,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _ShareSheet(resource: resource),
  );
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.resource});
  final SharedResource resource;
  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final service = CampusService();
  late final preview = service.preview(widget.resource);
  bool busy = false;
  final Map<String, String> attempts = {};
  Future<void> send({String? user, String? circle}) async {
    if (busy) return;
    setState(() => busy = true);
    final key = user == null ? 'circle:$circle' : 'person:$user';
    final ok = await campusRun(
      'Sharing…',
      () => service.action('message', {
        'user_id': user,
        'circle_id': circle,
        'kind': widget.resource.kind,
        'resource_id': widget.resource.id,
        'client_id': attempts.putIfAbsent(key, campusRequestId),
      }),
    );
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Shared in Khidma')));
      Navigator.pop(context);
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: CampusFeed(
            load: () async {
              final data = await service.dashboard();
              final peers = await service.shareRecipients();
              return {...data, 'peers': peers};
            },
            builder: (context, data) => RecipientPicker(
              header: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Share in Khidma',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      CloseButton(
                        onPressed: busy ? null : () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  FutureBuilder(
                    future: preview,
                    builder: (context, snapshot) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CampusIcon(campusKind(widget.resource.kind).$1),
                      title: Text(
                        snapshot.data?['title'] ??
                            campusKind(widget.resource.kind).$2,
                        style: campusTitle,
                      ),
                    ),
                  ),
                ],
              ),
              people: List<Map<String, dynamic>>.from(data['peers']),
              circles: List<Map<String, dynamic>>.from(data['circles']),
              busy: busy,
              onSend: (id, circle) =>
                  circle ? send(circle: id) : send(user: id),
            ),
          ),
        ),
      ),
    ),
  );
}

class RecipientPicker extends StatefulWidget {
  const RecipientPicker({
    super.key,
    required this.header,
    required this.people,
    this.circles = const [],
    required this.busy,
    required this.onSend,
    this.isPrivate = false,
  });
  final Widget header;
  final List<Map<String, dynamic>> people, circles;
  final bool busy, isPrivate;
  final void Function(String, bool) onSend;
  @override
  State<RecipientPicker> createState() => _RecipientPickerState();
}

class _RecipientPickerState extends State<RecipientPicker> {
  String query = '';
  (String, bool)? selected;
  @override
  Widget build(BuildContext context) {
    final recipients = [
      for (final p in widget.people)
        (p['id'] as String, false, p['name'] as String),
      if (!widget.isPrivate)
        for (final c in widget.circles)
          (c['id'] as String, true, c['name'] as String),
    ];
    final visible = recipients
        .where((r) => r.$3.toLowerCase().contains(query))
        .toList();
    final chosen = visible.where((r) => (r.$1, r.$2) == selected).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              widget.header,
              const CampusSection('Send to'),
              if (recipients.length > 4 || query.isNotEmpty) ...[
                TextField(
                  enabled: !widget.busy,
                  onChanged: (value) =>
                      setState(() => query = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: widget.isPrivate
                        ? 'Search people'
                        : 'Search people or groups',
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (recipients.isEmpty)
                Text(
                  widget.isPrivate
                      ? 'Start a chat in Community to choose someone to share with.'
                      : 'Start a chat or join a group in Community to share here.',
                  style: campusCaption,
                )
              else if (visible.isEmpty)
                const Text(
                  'No matches. Try another name.',
                  style: campusCaption,
                )
              else
                for (final r in visible)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CampusIcon(
                      r.$2 ? Icons.groups_outlined : Icons.person_outline,
                    ),
                    title: Text(r.$3, style: campusTitle),
                    subtitle: r.$2 ? const Text('Circle') : null,
                    enabled: !widget.busy,
                    selected: selected == (r.$1, r.$2),
                    trailing: Icon(
                      selected == (r.$1, r.$2)
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: selected == (r.$1, r.$2)
                          ? context.khidma.accent
                          : context.khidma.mutedInk,
                    ),
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setState(() => selected = (r.$1, r.$2));
                    },
                  ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
            onPressed: chosen == null || widget.busy
                ? null
                : () => widget.onSend(chosen.$1, chosen.$2),
            child: Text(
              widget.busy
                  ? 'Sharing…'
                  : chosen == null
                  ? 'Share in Khidma'
                  : 'Share with ${chosen.$3}',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}

class SharedContentCard extends StatelessWidget {
  const SharedContentCard({
    super.key,
    required this.resource,
    this.preview,
    this.resolved = false,
  });
  final SharedResource resource;
  final Map<String, dynamic>? preview;
  final bool resolved;
  Widget card(BuildContext context, Map<String, dynamic>? data) {
    final (icon, kind) = campusKind(resource.kind);
    final detail = campusDetail(context, resource.kind, data);
    return Material(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.smallRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: data == null
            ? null
            : () => openCampusResource(context, resource),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    data == null ? Icons.lock_outline : icon,
                    size: 18,
                    color: context.khidma.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(kind, style: campusCaption)),
                  if (data != null) const Icon(Icons.chevron_right, size: 20),
                ],
              ),
              const SizedBox(height: 8),
              Text(data?['title'] ?? 'Content unavailable', style: campusTitle),
              if (data == null)
                const Text(
                  'Expired, removed or no longer shared with you.',
                  style: campusCaption,
                )
              else if (detail.isNotEmpty)
                Text(detail, style: campusCaption),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => resolved
      ? card(context, preview)
      : FutureBuilder<Map<String, dynamic>?>(
          future: CampusService().preview(resource),
          builder: (context, snapshot) =>
              snapshot.connectionState == ConnectionState.waiting
              ? const LinearProgressIndicator()
              : card(context, snapshot.data),
        );
}

String campusDetail(
  BuildContext context,
  String kind,
  Map<String, dynamic>? data,
) {
  final raw = data?['detail']?.toString() ?? '';
  final status = data?['status']?.toString() ?? '';
  return [
    if (raw.isNotEmpty && !{'service', 'location'}.contains(kind))
      {'plan', 'carpool'}.contains(kind) ? campusDate(context, raw) : raw,
    if (status.isNotEmpty &&
        !{'plan', 'profile', 'service', 'location'}.contains(kind))
      campusLabel(status),
  ].join(' · ');
}
