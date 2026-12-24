import '../widgets/page_refresh.dart';

import 'package:flutter/material.dart';

import '../services/campus_service.dart';
import '../widgets/campus_ui.dart';
import '../widgets/campus_sharing.dart';

class CampusPrivateShareButton extends StatelessWidget {
  const CampusPrivateShareButton({
    super.key,
    required this.kind,
    required this.id,
  });
  final String kind, id;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Share privately',
    icon: const Icon(Icons.ios_share_rounded),
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CampusPrivateSharePage(kind: kind, id: id),
      ),
    ),
  );
}

class CampusPrivateSharePage extends StatefulWidget {
  const CampusPrivateSharePage({
    super.key,
    required this.kind,
    required this.id,
  });
  final String kind, id;
  @override
  State<CampusPrivateSharePage> createState() => _CampusPrivateSharePageState();
}

class _CampusPrivateSharePageState extends State<CampusPrivateSharePage> {
  final service = CampusService();

  bool receipt = false, busy = false;
  Future<void> _share(String recipient) async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await campusRun(
      'Sharing privately…',
      () => service.action('share_private', {
        'booking_kind': widget.kind,
        'booking_id': widget.id,
        'scope': receipt ? 'receipt' : 'status',
        'user_id': recipient,
      }),
    );
    if (mounted) {
      setState(() => busy = false);
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Shared privately for 24 hours')),
        );
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(actions: const [], title: const Text('Share privately')),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: CampusFeed(
          load: service.shareRecipients,
          builder: (context, rows) => RecipientPicker(
            isPrivate: true,
            busy: busy,
            people: [
              for (final row in rows) {'id': row['id'], 'name': row['name']},
            ],
            onSend: (id, _) => _share(id),
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CampusGroup(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: Text(
                        receipt
                            ? 'Payment receipt'
                            : '${widget.kind == 'solo' ? 'Ride' : campusLabel(widget.kind)} status',
                      ),
                      subtitle: Text(
                        receipt
                            ? 'Recorded fee, payment and booking status'
                            : 'Current booking status only',
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Include receipt', style: campusTitle),
                      subtitle: const Text(
                        'Paid bookings only',
                        style: campusCaption,
                      ),
                      value: receipt,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => receipt = v),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Only the selected person can view this in Khidma for 24 hours. Revoke access in Profile.',
                  style: campusCaption,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Exact locations, contact details and payment credentials stay private.',
                  style: campusCaption,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class CampusPrivateSharesPage extends StatelessWidget {
  const CampusPrivateSharesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final service = CampusService();
    return Scaffold(
      appBar: AppBar(actions: const [], title: const Text('Private shares')),
      body: PageRefresh(
        child: CampusFeed(
          load: () => service.client
              .from('campus_private_shares')
              .select()
              .order('created_at', ascending: false)
              .limit(100),
          builder: (context, rows) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (rows.isEmpty)
                const CampusEmpty(
                  Icons.lock_outline,
                  'No private shares',
                  'When you share a booking status or receipt, you can revoke access here.',
                ),
              for (final row in rows)
                ListTile(
                  leading: const CampusIcon(Icons.lock_outline),
                  title: Text(
                    '${row['booking_kind'] == 'solo' ? 'Ride' : campusLabel(row['booking_kind'])} ${row['scope']}',
                    style: campusTitle,
                  ),
                  subtitle: Text(
                    row['revoked'] == true
                        ? 'Revoked'
                        : DateTime.parse(row['expires_at'])
                              .isBefore(DateTime.now())
                        ? 'Expired'
                        : 'Expires ${campusDate(context, row['expires_at'])}',
                  ),
                  trailing:
                      row['revoked'] == true ||
                          DateTime.parse(row['expires_at'])
                              .isBefore(DateTime.now())
                      ? null
                      : TextButton(
                          onPressed: () => campusRun(
                            'Revoking access…',
                            () => service.action('revoke_private_share', {
                              'id': row['id'],
                            }),
                          ),
                          child: const Text('Revoke'),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
