import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'campus_service.dart';

class DriverVehicle {
  const DriverVehicle({
    this.id,
    required this.model,
    required this.plateNumber,
    this.photoPath,
    this.isActive = false,
  });

  factory DriverVehicle.fromMap(Map<String, dynamic> row) => DriverVehicle(
    id: row['id'] as String?,
    model: row['model'] as String,
    plateNumber: row['plate_number'] as String,
    photoPath: row['photo_path'] as String?,
    isActive: row['is_default'] == true,
  );

  final String? id;
  final String model;
  final String plateNumber;
  final String? photoPath;
  final bool isActive;

  bool get isReady => id != null && photoPath != null;

  DriverVehicle withActive(bool active) => DriverVehicle(
    id: id,
    model: model,
    plateNumber: plateNumber,
    photoPath: photoPath,
    isActive: active,
  );
}

class DriverVehicleService {
  DriverVehicleService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  static const _photoBucket = 'driver-vehicle-photos';
  static const maxPhotoBytes = 5 * 1024 * 1024;

  final SupabaseClient _client;

  Future<List<DriverVehicle>> listVehicles() async {
    final rows = await _client
        .from('driver_vehicles')
        .select('id,model,plate_number,photo_path,is_default')
        .order('created_at')
        .order('id');
    return rows.map(DriverVehicle.fromMap).toList();
  }

  Future<DriverVehicle?> tripVehicle(String kind, String tripId) async {
    final row = await _client.rpc(
      'trip_vehicle_details',
      params: {'p_kind': kind, 'p_trip': tripId},
    );
    return row == null
        ? null
        : DriverVehicle.fromMap(Map<String, dynamic>.from(row as Map));
  }

  Future<String> photoUrl(String path) =>
      _client.storage.from(_photoBucket).createSignedUrl(path, 300);

  Future<String> uploadPhoto(XFile file) async {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const DriverVehicleException('Sign in again.');
    if (await file.length() > maxPhotoBytes) {
      throw const DriverVehicleException('Choose a photo under 5 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > maxPhotoBytes) {
      throw const DriverVehicleException('Choose a photo under 5 MB.');
    }

    bool startsAt(int offset, List<int> signature) {
      if (bytes.length < offset + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    final (extension, mimeType) = switch (bytes) {
      _ when startsAt(0, [0xff, 0xd8, 0xff]) => ('jpg', 'image/jpeg'),
      _ when startsAt(0, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) => (
        'png',
        'image/png',
      ),
      _
          when startsAt(0, [0x52, 0x49, 0x46, 0x46]) &&
              startsAt(8, [0x57, 0x45, 0x42, 0x50]) =>
        ('webp', 'image/webp'),
      _ => throw const DriverVehicleException(
        'Choose a JPG, PNG or WebP photo.',
      ),
    };
    final path = '$id/${campusRequestId()}.$extension';
    await _client.storage
        .from(_photoBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType),
        );
    return path;
  }

  Future<void> save({
    required String? id,
    required String model,
    required String plate,
    required String photo,
    String? applicationPhone,
  }) async {
    await _client.rpc(
      applicationPhone == null
          ? 'save_driver_vehicle'
          : 'submit_driver_application_with_vehicle',
      params: {
        if (applicationPhone == null) 'p_id': id,
        'p_model': model,
        'p_plate': plate,
        'p_photo': photo,
        'p_phone': ?applicationPhone,
      },
    );
  }

  Future<void> setActive(String id, bool active) async {
    await _client.rpc(
      'set_driver_vehicle_active',
      params: {'p_id': id, 'p_active': active},
    );
  }
}

class DriverVehicleException implements Exception {
  const DriverVehicleException(this.message);
  final String message;
}
