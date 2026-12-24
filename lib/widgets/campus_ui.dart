import 'page_refresh.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/campus_service.dart';
import 'app_overlay.dart';
import 'khidma_design.dart';

Future<bool> campusRun(String label, Future<void> Function() action) async {
  try {
    await AppOverlay.run(label, action);
    return true;
  } catch (error) {
    await AppOverlay.error(
      'Unable to continue',
      error is PostgrestException && error.code == 'P0001'
          ? error.message
          : 'Check your connection and permissions, then try again.',
    );
    return false;
  }
}

Future<bool> campusConfirm(
  BuildContext context,
  String title,
  String message,
) async =>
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
            child: const Text('Confirm'),
          ),
        ],
      ),
    ) ??
    false;

Future<void> campusForm(
  BuildContext context,
  String title,
  Map<String, String> initial,
  Future<void> Function(Map<String, String>) save,
) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _CampusForm(title: title, initial: initial, save: save),
);

class _CampusForm extends StatefulWidget {
  const _CampusForm({
    required this.title,
    required this.initial,
    required this.save,
  });
  final String title;
  final Map<String, String> initial;
  final Future<void> Function(Map<String, String>) save;
  @override
  State<_CampusForm> createState() => _CampusFormState();
}

class _CampusFormState extends State<_CampusForm> {
  late final controllers = widget.initial.map(
    (key, value) => MapEntry(key, TextEditingController(text: value)),
  );
  bool busy = false;
  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.save(
        controllers.map((key, value) => MapEntry(key, value.text.trim())),
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      await AppOverlay.error(
        'Unable to save',
        error is PostgrestException && error.code == 'P0001' ? error.message : 'Check the required fields, connection and your permissions. Your entries have been kept.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in controllers.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: entry.value,
                  enabled: !busy,
                  maxLines: entry.key.contains('Description') ? 3 : 1,
                  decoration: InputDecoration(labelText: entry.key),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(busy ? 'Saving…' : 'Save'),
        ),
      ],
    ),
  );
}

class CampusFeed<T> extends StatefulWidget {
  const CampusFeed({
    super.key,
    required this.load,
    required this.builder,
    this.service,
  });
  final CampusService? service;
  final Future<T> Function() load;
  final Widget Function(BuildContext, T) builder;
  @override
  State<CampusFeed<T>> createState() => _CampusFeedState<T>();
}

class _CampusFeedState<T> extends State<CampusFeed<T>> {
  int generation = 0;
  @override
  Widget build(BuildContext context) => RefreshStreamBuilder<T>(
    streamKey: generation,
    pauseWhenHidden: true,
    createStream: () => (widget.service ?? CampusService()).watch(widget.load),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return RefreshContent(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Couldn’t load this section. Check your connection or access.',
                  textAlign: TextAlign.center,
                  style: campusCaption,
                ),
                TextButton(
                  onPressed: () => setState(() => generation++),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const RefreshContent(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        );
      }
      return widget.builder(context, snapshot.data as T);
    },
  );
}

const campusPadding = KhidmaLayout.pagePadding;
const campusCaption = TextStyle(fontSize: 14, height: 1.4);
const campusTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

class CampusPanel extends StatelessWidget {
  const CampusPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: context.khidma.card,
      borderRadius: BorderRadius.circular(24),
    ),
    child: child,
  );
}

class CampusHero extends StatelessWidget {
  const CampusHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.child,
    this.trailing,
  });
  final String title, subtitle;
  final IconData icon;
  final Widget? child;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: context.khidma.softGreen,
      borderRadius: BorderRadius.circular(26),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 26,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.7,
                ),
              ),
            ),
            const SizedBox(width: 16),
            trailing ?? Icon(icon, color: context.khidma.accent, size: 30),
          ],
        ),
        const SizedBox(height: 12),
        Text(subtitle, style: campusCaption),
        if (child != null) ...[const SizedBox(height: 20), child!],
      ],
    ),
  );
}

String campusLabel(String value) {
  if (value == 'solo') return 'Private ride';
  final text = value.trim().replaceAll('_', ' ');
  return text.isEmpty ? '' : text[0].toUpperCase() + text.substring(1);
}

String campusDate(BuildContext context, Object? raw, {bool compact = false}) {
  final date = DateTime.tryParse('$raw')?.toLocal();
  if (date == null) return '';
  final now = DateTime.now();
  final local = MaterialLocalizations.of(context);
  final today = DateUtils.isSameDay(now, date);
  final time = TimeOfDay.fromDateTime(date).format(context);
  final day = today
      ? 'Today'
      : DateUtils.isSameDay(DateTime(now.year, now.month, now.day + 1), date)
      ? 'Tomorrow'
      : date.year == now.year
      ? local.formatShortMonthDay(date)
      : local.formatShortDate(date);
  return compact ? (today ? time : day) : '$day · $time';
}

(IconData, String) campusKind(String kind) => switch (kind) {
  'plan' => (Icons.event_outlined, 'Circle plan'),
  'invite' => (Icons.mail_outline_rounded, 'Circle invitation'),
  'private' => (Icons.lock_outline_rounded, 'Private share'),
  'profile' => (Icons.person_outline_rounded, 'Public profile'),
  'location' => (Icons.place_outlined, 'Meeting point'),
  'service' => (Icons.delivery_dining_outlined, 'Delivery service'),
  'carpool' => (Icons.directions_car_outlined, 'Carpool'),
  'solo' || 'solo_driver' => (Icons.directions_car_outlined, 'Private ride'),
  'delivery' => (Icons.delivery_dining_outlined, 'Delivery'),
  'listing' => (Icons.storefront_outlined, 'Marketplace'),
  'availability' => (Icons.near_me_outlined, 'Driver availability'),
  _ => (Icons.groups_outlined, 'Circle'),
};

class CampusIcon extends StatelessWidget {
  const CampusIcon(this.icon, {super.key});
  final IconData icon;
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 21,
    backgroundColor: context.khidma.softGreen,
    child: Icon(icon, size: 22, color: context.khidma.accent),
  );
}

class CampusSection extends StatelessWidget {
  const CampusSection(this.title, {super.key, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 14),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                letterSpacing: -.35,
                color: context.khidma.ink,
              ),
            ),
          ),
        ),
        ?action,
      ],
    ),
  );
}

class CampusGroup extends StatelessWidget {
  const CampusGroup({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    textStyle: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: context.khidma.ink),
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: ListTileTheme(
      data: ListTileThemeData(
        tileColor: context.khidma.card,
        selectedTileColor: context.khidma.softGreen,
        textColor: context.khidma.ink,
        selectedColor: context.khidma.ink,
        titleTextStyle: campusTitle.copyWith(color: context.khidma.ink),
        subtitleTextStyle: campusCaption.copyWith(
          color: context.khidma.mutedInk,
        ),
        iconColor: context.khidma.accent,
        contentPadding: EdgeInsets.symmetric(horizontal: 18),
        horizontalTitleGap: 12,
        minLeadingWidth: 22,
        minVerticalPadding: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) const Divider(indent: 16, endIndent: 16),
            child,
          ],
        ],
      ),
    ),
  );
}

class CampusEmpty extends StatelessWidget {
  const CampusEmpty(this.icon, this.title, this.detail, {super.key});
  final IconData icon;
  final String title, detail;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CampusIcon(icon),
        const SizedBox(height: 12),
        Text(title, style: campusTitle, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(detail, style: campusCaption, textAlign: TextAlign.center),
      ],
    ),
  );
}

class ConversationRow extends StatelessWidget {
  const ConversationRow({
    super.key,
    required this.title,
    required this.preview,
    required this.icon,
    required this.onTap,
    this.timestamp,
    this.unread = 0,
    this.needsAttention = false,
    this.source,
    this.flat = false,
    this.avatar,
  });
  final bool flat;
  final Widget? avatar;
  final String title, preview;
  final String? source;
  final Object? timestamp;
  final int unread;
  final bool needsAttention;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    borderRadius: flat ? BorderRadius.zero : KhidmaLayout.cardRadius,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        child: Row(
          children: [
            avatar ?? CampusIcon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (source != null)
                    Text(source!, style: campusCaption.copyWith(fontSize: 12)),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: campusTitle.copyWith(
                      fontWeight: unread > 0 || needsAttention
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: unread > 0 || needsAttention
                        ? campusCaption.copyWith(
                            color: context.khidma.ink,
                            fontWeight: FontWeight.w500,
                          )
                        : campusCaption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (timestamp != null)
                  Text(
                    campusDate(context, timestamp, compact: true),
                    style: campusCaption.copyWith(fontSize: 12),
                  ),
                if (unread > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Badge.count(
                      backgroundColor: Colors.red.shade700,
                      count: unread,
                      textColor: Colors.white,
                      largeSize: 20,
                    ),
                  ),
                if (unread == 0 && needsAttention)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Semantics(
                      label: 'Job handover to review',
                      child: Badge(backgroundColor: Colors.red.shade700),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
