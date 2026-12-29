import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/driver_vehicle_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/driver_vehicle_card.dart';
import '../widgets/khidma_design.dart';

class RegisterDriverPage extends StatelessWidget {
  const RegisterDriverPage({super.key});

  @override
  Widget build(BuildContext context) => const _VehicleForm(application: true);
}

class DriverVehiclesPage extends StatefulWidget {
  const DriverVehiclesPage({super.key, this.service});

  final DriverVehicleService? service;

  @override
  State<DriverVehiclesPage> createState() => _DriverVehiclesPageState();
}

class _DriverVehiclesPageState extends State<DriverVehiclesPage> {
  late final _service = widget.service ?? DriverVehicleService();
  List<DriverVehicle>? _vehicles;
  String? _savingVehicleId;
  String? _error;
  bool _refreshing = false;

  bool get _busy => _refreshing || _savingVehicleId != null;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    if (_busy) return;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final vehicles = await _service.listVehicles();
      if (mounted) setState(() => _vehicles = vehicles);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load vehicles. Try again.');
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _edit([DriverVehicle? vehicle]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _VehicleForm(vehicle: vehicle, service: _service),
      ),
    );
    if (saved == true && mounted) await _reload();
  }

  Future<void> _setActive(DriverVehicle vehicle, bool active) async {
    if (_busy || vehicle.id == null) return;
    final id = vehicle.id!;
    final previous = _vehicles!;
    setState(() {
      _savingVehicleId = id;
      _error = null;
      _vehicles = [
        for (final row in previous)
          row.withActive(row.id == id ? active : !active && row.isActive),
      ];
    });

    try {
      await _service.setActive(id, active);
    } catch (error) {
      // A response can be lost after the write. Check what was saved before
      // restoring the earlier selection.
      var confirmed = previous;
      try {
        confirmed = await _service.listVehicles();
      } catch (_) {
        // Keep the last confirmed list until the driver can refresh.
      }
      if (!mounted) return;
      final saved = confirmed.where((row) => row.id == id).firstOrNull;
      setState(() {
        _vehicles = confirmed;
        if (saved?.isActive != active) {
          _error = error is PostgrestException && error.code == 'P0001'
              ? error.message
              : 'Could not save the vehicle selection. Try again.';
        }
      });
    } finally {
      if (mounted) setState(() => _savingVehicleId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = _vehicles;
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(centerTitle: true, title: const Text('My vehicles')),
      body: vehicles == null && _refreshing
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: KhidmaLayout.pagePadding,
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  if (vehicles == null)
                    TextButton.icon(
                      onPressed: _busy ? null : _reload,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry loading vehicles'),
                    )
                  else ...[
                    if (vehicles.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text('Add a vehicle to get started.'),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Turn on the vehicle you want to use for new jobs.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    for (final vehicle in vehicles) ...[
                      _vehicleTile(context, vehicle),
                      const SizedBox(height: KhidmaLayout.smallGap),
                    ],
                    const SizedBox(height: KhidmaLayout.itemGap),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _edit(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add vehicle'),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _vehicleTile(BuildContext context, DriverVehicle vehicle) {
    final ready = vehicle.isReady;
    final active = ready && vehicle.isActive;
    final saving = _savingVehicleId == vehicle.id;
    final color = Theme.of(context).colorScheme;
    final status = switch ((ready, saving, active)) {
      (false, _, _) => 'Add photo to activate',
      (_, true, _) => 'Saving…',
      (_, _, true) => 'In use',
      _ => 'Off',
    };
    return Material(
      key: ValueKey(vehicle.id),
      color: active ? context.khidma.softGreen : context.khidma.card,
      shape: RoundedRectangleBorder(
        borderRadius: KhidmaLayout.smallRadius,
        side: BorderSide(color: color.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        isThreeLine: true,
        contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 4, 10, 4),
        onTap: _busy ? null : () => _edit(vehicle),
        leading: DriverVehiclePhoto(
          path: vehicle.photoPath,
          service: _service,
          expandable: false,
          width: 56,
          height: 48,
        ),
        title: Text(
          vehicle.model,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vehicle.plateNumber),
            Text(
              status,
              style: TextStyle(
                color: saving || active
                    ? color.primary
                    : context.khidma.mutedInk,
                fontWeight: saving || active
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
          ],
        ),
        trailing: ready
            ? Semantics(
                label: 'Use ${vehicle.model} for new jobs',
                child: Switch.adaptive(
                  key: ValueKey('vehicle-active-${vehicle.id}'),
                  value: active,
                  onChanged: _busy
                      ? null
                      : (value) => _setActive(vehicle, value),
                ),
              )
            : IconButton(
                tooltip: 'Add vehicle photo',
                onPressed: _busy ? null : () => _edit(vehicle),
                icon: const Icon(Icons.add_a_photo_outlined),
              ),
      ),
    );
  }
}

/// Returns the current vehicle, or opens fleet settings when none is ready.
Future<String?> activeVehicleForJob(
  BuildContext context, {
  DriverVehicleService? vehicleService,
}) async {
  final service = vehicleService ?? DriverVehicleService();
  try {
    final vehicles = await service.listVehicles();
    final active = vehicles.where((v) => v.isActive && v.isReady);
    if (!context.mounted) return null;
    if (active.isNotEmpty) return active.first.id;

    final openSettings = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Activate a vehicle'),
        content: const Text(
          'Turn on a vehicle with a photo in My vehicles before continuing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('My vehicles'),
          ),
        ],
      ),
    );
    if (openSettings != true || !context.mounted) return null;

    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => DriverVehiclesPage(service: service)),
    );
    if (!context.mounted) return null;
    final updated = await service.listVehicles();
    if (!context.mounted) return null;
    return updated.where((v) => v.isActive && v.isReady).firstOrNull?.id;
  } catch (_) {
    if (context.mounted) {
      AppOverlay.error('Could not load vehicles', 'Please try again.');
    }
    return null;
  }
}

class _VehicleForm extends StatefulWidget {
  const _VehicleForm({this.application = false, this.vehicle, this.service});

  final bool application;
  final DriverVehicle? vehicle;
  final DriverVehicleService? service;

  @override
  State<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends State<_VehicleForm> {
  final _form = GlobalKey<FormState>();
  late final _service = widget.service ?? DriverVehicleService();
  late final _model = TextEditingController(text: widget.vehicle?.model);
  late final _plate = TextEditingController(text: widget.vehicle?.plateNumber);
  final _phone = TextEditingController();
  XFile? _pickedPhoto;
  Uint8List? _preview;
  String? _uploadedPath;
  String? _error;
  bool _saving = false;
  bool _picking = false;

  Future<void> _pick(ImageSource source) async {
    setState(() => _picking = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (photo == null) return;
      if (await photo.length() > DriverVehicleService.maxPhotoBytes) {
        if (mounted) setState(() => _error = 'Choose a photo under 5 MB.');
        return;
      }
      final bytes = await photo.readAsBytes();
      if (mounted) {
        setState(() {
          _pickedPhoto = photo;
          _preview = bytes;
          _uploadedPath = null;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open your photos.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    if (_saving || _picking || !_form.currentState!.validate()) return;
    if (_pickedPhoto == null && widget.vehicle?.photoPath == null) {
      setState(() => _error = 'Add a clear photo of your vehicle.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_pickedPhoto != null) {
        _uploadedPath ??= await _service.uploadPhoto(_pickedPhoto!);
      }
      await _service.save(
        id: widget.vehicle?.id,
        model: _model.text.trim(),
        plate: _plate.text.trim().toUpperCase(),
        photo: _uploadedPath ?? widget.vehicle!.photoPath!,
        applicationPhone: widget.application ? _phone.text.trim() : null,
      );
      if (!mounted) return;
      if (widget.application) {
        await AppOverlay.success(
          'Application submitted',
          'Your driver application has been sent for review.',
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on DriverVehicleException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.code == 'P0001'
              ? e.message
              : 'Could not save your vehicle. Please try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save your vehicle. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _model.dispose();
    _plate.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.application
        ? 'Register as Driver'
        : widget.vehicle == null
        ? 'Add vehicle'
        : 'Edit vehicle';
    final theme = Theme.of(context);
    final photoPath = widget.vehicle?.photoPath;
    final disabled = _saving || _picking;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text('Vehicle photo', style: theme.textTheme.titleMedium),
              const SizedBox(height: KhidmaLayout.smallGap),
              const Text(
                'Use a clear exterior photo so customers can recognise your vehicle.',
              ),
              const SizedBox(height: KhidmaLayout.itemGap),
              ClipRRect(
                borderRadius: KhidmaLayout.smallRadius,
                child: SizedBox(
                  height: 165,
                  child: _preview != null
                      ? Image.memory(_preview!, fit: BoxFit.cover)
                      : photoPath != null
                      ? DriverVehiclePhoto(
                          path: photoPath,
                          service: _service,
                          width: double.infinity,
                          height: 165,
                        )
                      : ColoredBox(
                          color: theme.colorScheme.surfaceContainer,
                          child: const Center(
                            child: Icon(
                              Icons.directions_car_outlined,
                              size: 48,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: KhidmaLayout.smallGap),
              Wrap(
                spacing: KhidmaLayout.smallGap,
                runSpacing: KhidmaLayout.smallGap,
                children: [
                  OutlinedButton.icon(
                    onPressed: disabled
                        ? null
                        : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Choose photo'),
                  ),
                  TextButton.icon(
                    onPressed: disabled
                        ? null
                        : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Take photo'),
                  ),
                ],
              ),
              const SizedBox(height: KhidmaLayout.sectionGap),
              Text('Vehicle details', style: theme.textTheme.titleMedium),
              const SizedBox(height: KhidmaLayout.itemGap),
              TextFormField(
                controller: _model,
                enabled: !disabled,
                maxLength: 80,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Make and model',
                  hintText: 'Perodua Myvi',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    v!.trim().isEmpty ? 'Enter the vehicle model.' : null,
              ),
              const SizedBox(height: KhidmaLayout.smallGap),
              TextFormField(
                controller: _plate,
                enabled: !disabled,
                maxLength: 20,
                textCapitalization: TextCapitalization.characters,
                textInputAction: widget.application
                    ? TextInputAction.next
                    : TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Plate number',
                  hintText: 'ABC 1234',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    RegExp(r'^[A-Z0-9][A-Z0-9 -]*[A-Z0-9]$')
                        .hasMatch(v!.trim().toUpperCase())
                    ? null
                    : 'Enter a valid plate number.',
              ),
              if (widget.application) ...[
                const SizedBox(height: KhidmaLayout.smallGap),
                TextFormField(
                  controller: _phone,
                  enabled: !disabled,
                  maxLength: 15,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Phone number',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      v!.length < 8 ? 'Enter a valid phone number.' : null,
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: KhidmaLayout.smallGap),
              FilledButton(
                onPressed: disabled ? null : _submit,
                child: Text(
                  _saving
                      ? 'Saving…'
                      : widget.application
                      ? 'Submit application'
                      : 'Save vehicle',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
