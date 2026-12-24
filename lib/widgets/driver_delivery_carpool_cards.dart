import 'navigate_button.dart';

import 'package:flutter/material.dart';

import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../pages/carpool_ride_detail_page.dart';
import '../pages/delivery_detail_page.dart';
import '../services/delivery_service.dart';
import 'active_service_cards.dart';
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

class DriverCarpoolJobCard extends StatelessWidget {
  const DriverCarpoolJobCard({super.key, required this.ride});
  final CarpoolRide ride;
  @override
  Widget build(BuildContext context) => TripCardShell(
    title: ride.status == 'in_progress'
        ? 'Carpool in progress'
        : 'Your carpool ride',
    color: statusColorOf(ride.status),
    fare: ride.pricePerSeat,
    status: ride.status,
    navigationAction: JobNavigationTarget.carpool(ride) == null
        ? null
        : JobNavigateButton(target: JobNavigationTarget.carpool(ride)),
    pickup: ride.pickupName,
    destination: ride.destinationName,
    personId: ride.driverId,
    personSubtitle: 'Driver',
    serviceIcon: Icons.groups_outlined,
    serviceLabel: 'Carpool · fare per seat',
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CarpoolRideDetailPage(rideId: ride.id)),
    ),
  );
}

class DriverDeliveryJobCard extends StatelessWidget {
  const DriverDeliveryJobCard({super.key, required this.request});
  final DeliveryRequest request;
  @override
  Widget build(BuildContext context) => TripCardShell(
    title: deliveryProgressTitle(request.status),
    color: statusColorOf(request.status),
    fare: request.fare,
    status: request.status,
    navigationAction: JobNavigationTarget.delivery(request) == null
        ? null
        : JobNavigateButton(target: JobNavigationTarget.delivery(request)),
    pickup: request.pickupName,
    destination: request.destinationName,
    personId: request.riderId,
    personSubtitle: 'Customer',
    serviceIcon: Icons.delivery_dining_outlined,
    serviceLabel: '${deliveryCategoryLabel(request.category)} delivery',
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DeliveryDetailPage(requestId: request.id),
      ),
    ),
  );
}
