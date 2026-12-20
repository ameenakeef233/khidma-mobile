import 'package:flutter/material.dart';

import '../services/job_handoff_service.dart';
import '../services/campus_service.dart';
import '../pages/community_page.dart';
import 'khidma_design.dart';

class DriverChangedNotice extends StatelessWidget {
  const DriverChangedNotice({super.key});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.khidma.softGreen,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.swap_horiz_rounded, color: context.khidma.accent),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Driver telah ditukar',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 4),
              Text(
                'Driver baharu telah menerima job ini. Butiran driver dikemas kini di bawah; laluan dan harga kekal sama.',
                style: TextStyle(color: context.khidma.mutedInk, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class JobHandoffButton extends StatelessWidget {
  const JobHandoffButton({
    super.key,
    required this.kind,
    required this.jobId,
    this.service,
    this.onOpenChat,
  });
  final String kind, jobId;
  final JobHandoffService? service;
  final void Function(String id, String name)? onOpenChat;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.swap_horiz_rounded),
    label: const Text('Hand over to another driver'),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.khidma.background,
      builder: (_) => _DriverPicker(
        kind: kind,
        jobId: jobId,
        service: service,
        onOpenChat: onOpenChat,
      ),
    ),
  );
}

class _DriverPicker extends StatefulWidget {
  const _DriverPicker({
    required this.kind,
    required this.jobId,
    this.service,
    this.onOpenChat,
  });
  final String kind, jobId;
  final JobHandoffService? service;
  final void Function(String id, String name)? onOpenChat;
  @override
  State<_DriverPicker> createState() => _DriverPickerState();
}

class _DriverPickerState extends State<_DriverPicker> {
  late final _service = widget.service ?? JobHandoffService();
  List<Map<String, dynamic>>? _drivers;
  String? _selected, _error;
  String _search = '';
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final rows = await _service.candidates(widget.kind, widget.jobId);
      if (mounted) setState(() => _drivers = rows);
    } on JobHandoffException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Unable to load drivers. Check your connection.',
        );
    }
  }

  Future<void> _send() async {
    if (_selected == null || _busy) return;
    setState(() => _busy = true);
    try {
      await _service.offer(widget.kind, widget.jobId, _selected!);
      if (!mounted) return;
      final navigator = Navigator.of(context);
      final peer = _selected!;
      final name =
          _drivers!.firstWhere((d) => d['id'] == peer)['name'] as String;
      Navigator.pop(context);
      if (widget.onOpenChat != null) {
        widget.onOpenChat!(peer, name);
      } else {
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => CampusConversationPage(
              peerId: peer,
              title: name,
              service: CampusService(client: _service.client),
            ),
          ),
        );
      }
    } on JobHandoffException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Unable to send handover. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _drivers
        ?.where(
          (r) => (r['name'] as String).toLowerCase().contains(
            _search.toLowerCase(),
          ),
        )
        .toList();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height:
            (MediaQuery.sizeOf(context).height -
                keyboard -
                MediaQuery.paddingOf(context).top) *
            .85,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    Text(
                      'Hand over job',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Choose an approved driver. You stay responsible until they accept. The offer expires in 10 minutes.',
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Find a driver',
                      ),
                      onChanged: (s) => setState(() => _search = s),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: TextButton(
                          onPressed: _load,
                          child: Text(_error!),
                        ),
                      ),
                    if (rows == null)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('No eligible drivers found.'),
                      )
                    else
                      for (final row in rows)
                        ListTile(
                          title: Text(row['name'] as String),
                          subtitle: Text(
                            row['is_active'] == true
                                ? 'Online'
                                : 'Offline · can review later',
                          ),
                          leading: const CircleAvatar(
                            child: Icon(Icons.person_outline),
                          ),
                          trailing: Icon(
                            _selected == row['id']
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: context.khidma.accent,
                          ),
                          onTap: _busy
                              ? null
                              : () => setState(
                                  () => _selected = row['id'] as String,
                                ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy || _selected == null ? null : _send,
                child: Text(_busy ? 'Sending…' : 'Send handover request'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
