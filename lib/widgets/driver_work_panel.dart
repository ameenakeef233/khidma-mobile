import 'page_refresh.dart';
import '../pages/job_handoffs_page.dart';

import 'package:flutter/material.dart';

import '../services/driver_status_service.dart';
import '../services/app_mode_service.dart';
import 'khidma_design.dart';

/// A distinct work surface; booking shortcuts belong to Normal mode.
class DriverWorkPanel extends StatelessWidget {
  const DriverWorkPanel({
    super.key,
    required this.onJobs,
    required this.onEarnings,
    this.showEarnings = true,
  });
  final VoidCallback onJobs, onEarnings;
  final bool showEarnings;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: context.khidma.actionSurface,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.work_outline_rounded, color: Color(0xFFE8C4AF)),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'KHIDMA / DRIVER',
                style: TextStyle(
                  color: Color(0xFFE8C4AF),
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onJobs,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFF3E7DE),
            foregroundColor: KhidmaColors.primary,
          ),
          child: const Row(
            children: [
              Icon(Icons.arrow_forward_rounded),
              SizedBox(width: 8),
              Expanded(
                child: Text('Find available jobs', textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
        TextButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const JobHandoffsPage()),
          ),
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          icon: const Icon(Icons.swap_horiz_rounded),
          label: const Text('Job handovers'),
        ),
        if (showEarnings)
          TextButton(
            onPressed: onEarnings,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined),
                SizedBox(width: 8),
                Expanded(
                  child: Text('View earnings', textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class DriverAvailabilityCard extends StatefulWidget {
  const DriverAvailabilityCard({
    super.key,
    this.service,
    this.modeService,
    this.compact = false,
  });
  final DriverStatusService? service;
  final AppModeService? modeService;
  final bool compact;

  @override
  State<DriverAvailabilityCard> createState() => _DriverAvailabilityCardState();
}

class _DriverAvailabilityCardState extends State<DriverAvailabilityCard>
    with PageRefreshParticipant<DriverAvailabilityCard> {
  late final _service = widget.service ?? DriverStatusService();
  late final _mode = widget.modeService ?? AppModeService.instance;
  bool? _online;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mode.addListener(_refreshAfterModeChange);
    _load();
  }

  void _refreshAfterModeChange() {
    if (!_mode.switching) _load();
  }

  @override
  void dispose() {
    _mode.removeListener(_refreshAfterModeChange);
    super.dispose();
  }

  @override
  Future<void> refreshData() async {
    if (!_busy) await _load();
  }

  Future<void> _load() async {
    try {
      final value = await _service.getMyActiveStatus();
      if (mounted) {
        setState(() {
          _online = value;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to load availability.');
    }
  }

  Future<void> _toggle(bool value) async {
    setState(() => _busy = true);
    try {
      await _service.setActive(value);
      if (mounted) {
        setState(() {
          _online = value;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to update availability. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.compact
      ? Material(
          color: context.khidma.card,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _online == true
                            ? const Color(0xFFEDF4EF)
                            : context.khidma.softGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.power_settings_new_rounded,
                        size: 19,
                        color: _online == true
                            ? const Color(0xFF33795B)
                            : context.khidma.mutedInk,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _online == true
                                ? 'Online for job offers'
                                : 'You’re offline',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Manage your availability',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.khidma.mutedInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_online == null)
                      const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Switch.adaptive(
                        value: _online!,
                        onChanged: _busy ? null : _toggle,
                      ),
                  ],
                ),
                if (_error != null)
                  TextButton(onPressed: _load, child: Text(_error!)),
              ],
            ),
          ),
        )
      : KhidmaMenuCard(
          child: Column(
            children: [
              SwitchListTile.adaptive(
                title: Text(
                  _online == true ? 'Online for job offers' : 'You’re offline',
                ),
                subtitle: const Text(
                  'Availability controls new offers. Existing jobs stay saved.',
                ),
                secondary: Icon(
                  Icons.circle,
                  size: 12,
                  color: _online == true ? Colors.green : Colors.grey,
                ),
                value: _online ?? false,
                onChanged: _online == null || _busy ? null : _toggle,
              ),
              if (_error != null)
                TextButton(onPressed: _load, child: Text(_error!)),
            ],
          ),
        );
}
