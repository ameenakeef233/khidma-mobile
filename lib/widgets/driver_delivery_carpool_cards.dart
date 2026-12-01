import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../pages/carpool_ride_detail_page.dart';
import '../pages/delivery_detail_page.dart';
import '../services/carpool_service.dart';
import '../services/delivery_service.dart';
import 'active_service_cards.dart';
import 'app_overlay.dart';
import 'carpool_journey_confirmation.dart';
import 'khidma_design.dart';
import 'trip_ui.dart';

enum DeliveryHomeAction { start, complete, details }

DeliveryHomeAction deliveryHomeAction(DeliveryRequest request) {
  if (request.status == 'in_progress') return DeliveryHomeAction.complete;
  if (request.status == 'purchased' ||
      (request.status == 'accepted' &&
          !DeliveryService.requiresPurchase(request.category))) {
    return DeliveryHomeAction.start;
  }
  return DeliveryHomeAction.details;
}

class DriverCarpoolJobCard extends StatefulWidget {
  const DriverCarpoolJobCard({super.key, required this.ride});
  final CarpoolRide ride;

  @override
  State<DriverCarpoolJobCard> createState() => _DriverCarpoolJobCardState();
}

class _DriverCarpoolJobCardState extends State<DriverCarpoolJobCard> {
  final _service = CarpoolService();
  bool _busy = false;

  Future<void> _advance() async {
    if (_busy) return;
    final ride = widget.ride;
    if (Supabase.instance.client.auth.currentUser?.id != ride.driverId ||
        !ride.isManageable(DateTime.now()) ||
        !(ride.canStart || ride.canComplete)) {
      return;
    }
    setState(() => _busy = true);
    final starting = ride.canStart;
    try {
      final confirmed = await confirmCarpoolJourneyChange(
        context,
        starting: starting,
      );
      if (!confirmed || !mounted) return;
      await AppOverlay.run(
        starting ? 'Starting trip...' : 'Completing trip...',
        () => starting
            ? _service.startRide(ride.id)
            : _service.completeRide(ride.id),
      );
      await AppOverlay.success(starting ? 'Trip started' : 'Trip completed');
    } on CarpoolException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to update trip', error.message);
    } catch (_) {
      if (mounted)
        await AppOverlay.error('Unable to update trip', 'Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final manageable =
        Supabase.instance.client.auth.currentUser?.id == ride.driverId &&
        ride.isManageable(DateTime.now());
    final canStart = manageable && ride.canStart;
    final canComplete = manageable && ride.canComplete;
    void open() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CarpoolRideDetailPage(rideId: ride.id)),
    );
    final passengers = ride.totalSeats - ride.seatsRemaining;
    return TripCardShell(
      title: ride.status == 'in_progress'
          ? 'Carpool in progress'
          : 'Your carpool ride',
      color: statusColorOf(ride.status),
      fare: ride.pricePerSeat,
      status: ride.status,
      pickup: ride.pickupName,
      destination: ride.destinationName,
      serviceIcon: Icons.groups_outlined,
      serviceLabel: 'Carpool transportation job · fare per seat',
      progressLabels: const ['Posted', 'Seats joined', 'On trip', 'Done'],
      extra: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          StatusChip(ride.status),
          Text(
            'Departure: ${fmtDateTime(ride.departureAt)}',
            style: TextStyle(color: KhidmaColors.mutedInk),
          ),
          Text(
            '$passengers passenger${passengers == 1 ? '' : 's'} · ${ride.seatsRemaining} seats left',
            style: TextStyle(color: KhidmaColors.mutedInk),
          ),
        ],
      ),
      onTap: open,
      actions: Column(
        children: [
          OutlinedButton.icon(
            onPressed: open,
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('View Details'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
          ),
          if (canStart || canComplete) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : _advance,
              icon: Icon(
                canStart ? Icons.play_arrow_rounded : Icons.flag_rounded,
              ),
              label: Text(canStart ? 'Start Trip' : 'Complete Trip'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class DriverDeliveryJobCard extends StatefulWidget {
  const DriverDeliveryJobCard({super.key, required this.request});
  final DeliveryRequest request;

  @override
  State<DriverDeliveryJobCard> createState() => _DriverDeliveryJobCardState();
}

class _DriverDeliveryJobCardState extends State<DriverDeliveryJobCard> {
  final _service = DeliveryService();
  bool _busy = false;

  Future<void> _advance() async {
    if (_busy) return;
    final request = widget.request;
    if (Supabase.instance.client.auth.currentUser?.id != request.driverId) {
      return;
    }
    final action = deliveryHomeAction(request);
    if (action == DeliveryHomeAction.details) return;
    setState(() => _busy = true);
    try {
      await AppOverlay.run(
        'Updating delivery...',
        () => action == DeliveryHomeAction.start
            ? _service.startDelivery(request.id, request.category)
            : _service.completeDelivery(request.id),
      );
      await AppOverlay.success(
        'Updated successfully',
        'Delivery information has been updated.',
      );
    } on DeliveryException catch (error) {
      if (mounted)
        await AppOverlay.error('Delivery update failed', error.message);
    } catch (_) {
      if (mounted)
        await AppOverlay.error('Delivery update failed', 'Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final action =
        Supabase.instance.client.auth.currentUser?.id == request.driverId
        ? deliveryHomeAction(request)
        : DeliveryHomeAction.details;
    void open() => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DeliveryDetailPage(requestId: request.id),
      ),
    );
    return TripCardShell(
      title: switch (request.status) {
        'accepted' => 'Delivery accepted',
        'purchased' => 'Items purchased',
        'awaiting_approval' => 'Waiting for customer',
        'in_progress' => 'Delivery in progress',
        _ => 'Delivery job',
      },
      color: statusColorOf(request.status),
      fare: request.fare,
      status: request.status,
      pickup: request.pickupName,
      destination: request.destinationName,
      personId: request.riderId,
      personSubtitle: 'Customer',
      serviceIcon: Icons.delivery_dining_outlined,
      serviceLabel: '${deliveryCategoryLabel(request.category)} delivery job',
      progressLabels: const [
        'Requested',
        'Runner assigned',
        'Delivering',
        'Done',
      ],
      extra: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          StatusChip(request.status),
          StatusChip(request.paymentStatus),
          if (request.status == 'awaiting_approval')
            const Text('Waiting for customer approval'),
        ],
      ),
      onTap: open,
      actions: Column(
        children: [
          OutlinedButton.icon(
            onPressed: open,
            icon: const Icon(Icons.receipt_long_outlined),
            label: Text(
              action == DeliveryHomeAction.details &&
                      request.status == 'accepted' &&
                      DeliveryService.requiresPurchase(request.category)
                  ? 'View Purchase Steps'
                  : 'View Details',
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
          ),
          if (action != DeliveryHomeAction.details) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : _advance,
              icon: Icon(
                action == DeliveryHomeAction.start
                    ? Icons.play_arrow_rounded
                    : Icons.flag_rounded,
              ),
              label: Text(
                action == DeliveryHomeAction.start
                    ? 'Start Delivery'
                    : 'Complete Delivery',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
