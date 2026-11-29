import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/transport_booking.dart';

class BookingService {
  BookingService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<String> createBooking({
    required String pickupName,
    required double pickupLat,
    required double pickupLng,
    required String destinationName,
    required double destinationLat,
    required double destinationLng,
    required double distanceKm,
    required double fare,
    required DateTime scheduledAt,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      final response = await _client
          .from('transport_bookings')
          .insert({
            'rider_id': userId,
            'pickup_name': pickupName,
            'pickup_lat': pickupLat,
            'pickup_lng': pickupLng,
            'destination_name': destinationName,
            'destination_lat': destinationLat,
            'destination_lng': destinationLng,
            'distance_km': distanceKm,
            'fare': fare,
            'scheduled_at': scheduledAt.toIso8601String(),
            'status': 'finding_driver',
          })
          .select('id')
          .single();
      return response['id'] as String;
    } on PostgrestException catch (error) {
      throw BookingException(error.message);
    }
  }

  Stream<TransportBooking?> watchBooking(String bookingId) {
    return _client
        .from('transport_bookings')
        .stream(primaryKey: ['id'])
        .eq('id', bookingId)
        .map(
          (rows) => rows.isEmpty ? null : TransportBooking.fromMap(rows.first),
        );
  }

  Stream<List<TransportBooking>> watchAvailableBookings() async* {
    Future<List<TransportBooking>> fetch() async {
      final rows = await _client
          .from('transport_bookings')
          .select()
          .eq('status', 'finding_driver')
          .order('created_at');
      return rows.map(TransportBooking.fromMap).toList();
    }

    yield await fetch();
    await for (final _ in Stream.periodic(const Duration(seconds: 3))) {
      yield await fetch();
    }
  }

  Future<void> acceptBooking(String bookingId) async {
    final driverId = _client.auth.currentUser?.id;
    if (driverId == null) {
      throw const BookingException('Please log in again.');
    }
    final result = await _client
        .from('transport_bookings')
        .update({'driver_id': driverId, 'status': 'accepted'})
        .eq('id', bookingId)
        .eq('status', 'finding_driver')
        .select();
    if (result.isEmpty) {
      throw const BookingException(
        'This booking has already been accepted by another driver.',
      );
    }
  }

  Stream<List<TransportBooking>> watchMyBookingsAsRider() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('transport_bookings')
        .stream(primaryKey: ['id'])
        .eq('rider_id', userId ?? '')
        .order('created_at', ascending: false)
        .map((rows) => rows.map(TransportBooking.fromMap).toList());
  }

  Stream<List<TransportBooking>> watchMyAcceptedJobs() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('transport_bookings')
        .stream(primaryKey: ['id'])
        .eq('driver_id', userId ?? '')
        .order('created_at', ascending: false)
        .map((rows) => rows.map(TransportBooking.fromMap).toList());
  }

  Future<void> markAsPaid(String bookingId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      final changed = await _client
          .from('transport_bookings')
          .update({'payment_status': 'paid'})
          .eq('id', bookingId)
          .eq('driver_id', uid)
          .eq('payment_status', 'unpaid')
          .inFilter('status', ['accepted', 'in_progress', 'completed'])
          .select('id');
      if (changed.isEmpty) {
        throw const BookingException(
          'This booking is not eligible for cash payment confirmation.',
        );
      }
    } on PostgrestException catch (error) {
      throw BookingException(error.message);
    }
  }

  Future<void> cancelBooking(String bookingId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      final res = await _client
          .from('transport_bookings')
          .update({'status': 'cancelled'})
          .eq('id', bookingId)
          .or('rider_id.eq.$uid,driver_id.eq.$uid')
          .inFilter('status', ['finding_driver', 'accepted'])
          .select();
      if (res.isEmpty) {
        throw const BookingException(
          'This booking can no longer be cancelled.',
        );
      }
    } on PostgrestException catch (e) {
      throw BookingException(e.message);
    }
  }

  Future<void> startTrip(String bookingId) => _advance(
    bookingId,
    from: 'accepted',
    to: 'in_progress',
    error: 'Unable to start trip.',
  );

  Future<void> completeTrip(String bookingId) => _advance(
    bookingId,
    from: 'in_progress',
    to: 'completed',
    error: 'Unable to complete trip.',
  );

  Future<void> _advance(
    String bookingId, {
    required String from,
    required String to,
    required String error,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      final res = await _client
          .from('transport_bookings')
          .update({'status': to})
          .eq('id', bookingId)
          .eq('driver_id', uid)
          .eq('status', from)
          .select();
      if (res.isEmpty) throw BookingException(error);
    } on PostgrestException catch (e) {
      throw BookingException(e.message);
    }
  }
}

class BookingException implements Exception {
  const BookingException(this.message);
  final String message;
}
