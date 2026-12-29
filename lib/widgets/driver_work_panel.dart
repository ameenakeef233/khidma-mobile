import 'page_refresh.dart';
import '../pages/job_handoffs_page.dart';
import '../pages/register_driver_page.dart';

import 'package:flutter/material.dart';

import '../services/driver_status_service.dart';
import '../services/driver_vehicle_service.dart';
import '../services/app_mode_service.dart';
import 'driver_vehicle_card.dart';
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
    this.vehicleService,
  });

  final DriverStatusService? service;
  final AppModeService? modeService;
  final DriverVehicleService? vehicleService;

  @override
  State<DriverAvailabilityCard> createState() => _DriverAvailabilityCardState();
}

class _DriverAvailabilityCardState extends State<DriverAvailabilityCard>
    with PageRefreshParticipant<DriverAvailabilityCard> {
  late final _mode = widget.modeService ?? AppModeService.instance;
  late final _service =
      widget.service ?? DriverStatusService(client: _mode.client);
  late final _vehicles =
      widget.vehicleService ?? DriverVehicleService(client: _mode.client);
  bool? _online;
  bool _busy = false;
  String? _error;
  int _read = 0;

  @override
  void initState() {
    super.initState();
    _mode.addListener(_refreshAfterModeChange);
    _service.activeStatusChanges.addListener(_syncAvailability);
    _load();
  }

  void _refreshAfterModeChange() {
    if (!_mode.switching) _load();
  }

  void _syncAvailability() {
    final status = _service.activeStatusChanges.value;
    if (status == null || status.userId != _mode.client.auth.currentUser?.id) {
      return;
    }
    _read++;
    setState(() {
      _online = status.online;
      _error = null;
    });
  }

  @override
  void dispose() {
    _mode.removeListener(_refreshAfterModeChange);
    _service.activeStatusChanges.removeListener(_syncAvailability);
    super.dispose();
  }

  @override
  Future<void> refreshData() => _load();

  Future<void> _load() async {
    if (_busy) return;
    final read = ++_read;
    try {
      final value = await _service.getMyActiveStatus();
      if (!mounted || read != _read) return;
      setState(() {
        _online = value;
        _error = null;
      });
    } catch (_) {
      if (mounted && read == _read) {
        setState(() => _error = 'Unable to load availability.');
      }
    }
  }

  Future<void> _openVehicles() => Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => DriverVehiclesPage(service: _vehicles)),
  );

  Future<DriverVehicle?> _vehicleForOnline() async {
    final vehicles = await _vehicles.listVehicles();
    if (!mounted || !_mode.isDriverMode) return null;
    final ready = vehicles.where((vehicle) => vehicle.isReady);
    if (ready.isEmpty) {
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Set up a vehicle'),
          content: const Text(
            'Add a vehicle with a photo before going online.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('My vehicles'),
            ),
          ],
        ),
      );
      if (openSettings == true && mounted && _mode.isDriverMode) {
        await _openVehicles();
      }
      return null;
    }
    if (vehicles.length == 1) return ready.single;
    return showModalBottomSheet<DriverVehicle>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.khidma.background,
      builder: (_) =>
          _OnlineVehiclePicker(vehicles: vehicles, service: _vehicles),
    );
  }

  Future<void> _toggle(bool value) async {
    final userId = _mode.client.auth.currentUser?.id;
    if (_busy || userId == null) return;
    bool sameSession() =>
        mounted && userId == _mode.client.auth.currentUser?.id;
    _read++;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (value) {
        final vehicle = await _vehicleForOnline();
        if (vehicle == null || !sameSession() || !_mode.isDriverMode) return;
        await _vehicles.setActive(vehicle.id!, true);
      }
      if (!sameSession()) return;
      await _service.setActive(value);
      if (sameSession()) setState(() => _online = value);
    } catch (_) {
      if (sameSession()) {
        setState(() => _error = 'Unable to update availability. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_mode.isDriverMode) return const SizedBox.shrink();
    final online = _online ?? false;
    final loading = _online == null && _error == null;
    return KhidmaMenuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
            leading: Icon(
              Icons.power_settings_new_rounded,
              color: online ? context.khidma.accent : context.khidma.mutedInk,
            ),
            title: Text(online ? 'Online for job offers' : 'You’re offline'),
            subtitle: Text(
              online
                  ? 'New jobs use your active vehicle.'
                  : 'Turn on to receive job offers.',
            ),
            trailing: loading || _busy
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Semantics(
                    label: 'Receive new job offers',
                    child: Switch.adaptive(
                      key: const ValueKey('driver-availability-switch'),
                      value: online,
                      onChanged: _online == null ? null : _toggle,
                    ),
                  ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          if (_online == null && _error != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: _load, child: const Text('Retry')),
            ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.directions_car_outlined),
            title: const Text('My vehicles'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _busy ? null : _openVehicles,
          ),
        ],
      ),
    );
  }
}

class _OnlineVehiclePicker extends StatefulWidget {
  const _OnlineVehiclePicker({required this.vehicles, required this.service});

  final List<DriverVehicle> vehicles;
  final DriverVehicleService service;

  @override
  State<_OnlineVehiclePicker> createState() => _OnlineVehiclePickerState();
}

class _OnlineVehiclePickerState extends State<_OnlineVehiclePicker> {
  late DriverVehicle? _selected = widget.vehicles
      .where((vehicle) => vehicle.isReady && vehicle.isActive)
      .firstOrNull;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Choose a vehicle',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text('Which vehicle will you use for new jobs?'),
          const SizedBox(height: KhidmaLayout.itemGap),
          for (final vehicle in widget.vehicles) ...[
            Material(
              color: _selected == vehicle
                  ? context.khidma.softGreen
                  : context.khidma.card,
              borderRadius: KhidmaLayout.smallRadius,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                enabled: vehicle.isReady,
                selected: _selected == vehicle,
                leading: DriverVehiclePhoto(
                  path: vehicle.photoPath,
                  service: widget.service,
                  width: 52,
                  height: 44,
                  expandable: false,
                ),
                title: Text(vehicle.model),
                subtitle: Text(
                  vehicle.isReady
                      ? vehicle.plateNumber
                      : '${vehicle.plateNumber} · Photo required',
                ),
                trailing: Icon(
                  _selected == vehicle
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                ),
                onTap: vehicle.isReady
                    ? () => setState(() => _selected = vehicle)
                    : null,
              ),
            ),
            const SizedBox(height: KhidmaLayout.smallGap),
          ],
          const SizedBox(height: KhidmaLayout.smallGap),
          FilledButton(
            onPressed: _selected == null
                ? null
                : () => Navigator.pop(context, _selected),
            child: const Text('Go online'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    ),
  );
}
