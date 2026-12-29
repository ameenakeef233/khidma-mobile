import '../widgets/destination_remark.dart';
import '../widgets/navigate_button.dart';
import '../widgets/activity_location_card.dart';
import '../widgets/khidma_design.dart';
import '../widgets/activity_details.dart';
import 'payment_review_page.dart';
import '../widgets/transaction_review.dart';
import '../widgets/job_handoff_widgets.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import 'campus_private_share_page.dart';
import '../services/campus_service.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/delivery_request.dart';
import '../services/delivery_service.dart';
import '../services/payment_service.dart';
import '../services/profile_service.dart';
import 'delivery_chat_page.dart';
import 'community_page.dart' show CampusConversationPage;
import '../widgets/live_driver_distance_card.dart';
import '../widgets/sos_button.dart';
import '../widgets/delivery_flow_panel.dart';
import '../widgets/driver_vehicle_card.dart';
import '../widgets/app_overlay.dart';

class DeliveryDetailPage extends StatefulWidget {
  const DeliveryDetailPage({super.key, required this.requestId, this.service});

  final String requestId;
  final DeliveryService? service;

  @override
  State<DeliveryDetailPage> createState() => _DeliveryDetailPageState();
}

class _DeliveryDetailPageState extends State<DeliveryDetailPage> {
  late final _deliveryService = widget.service ?? DeliveryService();
  late Stream<DeliveryRequest?> _requestStream = _deliveryService.watchRequest(
    widget.requestId,
  );
  final _profileService = ProfileService();
  final _paymentService = PaymentService();
  bool _isMarkingPaid = false;
  bool _isPaying = false;

  String? get _myId => Supabase.instance.client.auth.currentUser?.id;

  Future<void> _markAsPaid(String requestId) async {
    if (_isMarkingPaid || _isPaying) return;
    setState(() => _isMarkingPaid = true);
    try {
      await AppOverlay.run('Updating payment status...', () async {
        await _deliveryService.markAsPaid(requestId);
      });
      if (mounted) {
        await AppOverlay.success('Payment updated', 'Delivery marked as paid.');
      }
    } on DeliveryException catch (error) {
      if (mounted) {
        await AppOverlay.error('Payment update failed', error.message);
      }
    } finally {
      if (mounted) setState(() => _isMarkingPaid = false);
    }
  }

  Future<void> _payNow(DeliveryRequest request) async {
    if (_isMarkingPaid || _isPaying) return;
    setState(() => _isPaying = true);
    try {
      final opened = await reviewPayment(
        context,
        loadQuote: () => _paymentService.getDeliveryQuote(request.id),
        onConfirm: (quote) async => openPaymentUrl(
          await _paymentService.createDeliveryPaymentUrl(
            request.id,
            reviewedTotal: quote.total,
          ),
        ),
      );
      if (!opened) return;
    } on PaymentException catch (error) {
      if (mounted) await AppOverlay.error('Payment failed', error.message);
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  String _categoryLabel(String category) {
    switch (category) {
      case 'food':
        return 'Food';
      case 'essentials':
        return 'Essentials';
      case 'parcel':
        return 'Parcel/Item';
      default:
        return 'Others';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Delivery details'),
        actions: [
          if (CampusService.enabled)
            CampusPrivateShareButton(kind: 'delivery', id: widget.requestId),
        ],
      ),
      body: StreamBuilder<DeliveryRequest?>(
        stream: _requestStream,
        builder: (context, snapshot) {
          if (snapshot.hasError ||
              snapshot.connectionState == ConnectionState.done) {
            return Center(
              child: TextButton(
                onPressed: () => setState(
                  () => _requestStream = _deliveryService.watchRequest(
                    widget.requestId,
                  ),
                ),
                child: const Text('Unable to load delivery. Retry'),
              ),
            );
          }
          final request = snapshot.data;
          if (request == null) {
            return snapshot.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : const Center(child: Text('Delivery request not found.'));
          }

          final isDriver = _myId != null && request.driverId == _myId;
          final isCustomer = _myId == request.riderId;
          if (isDriver && AppModeService.currentMode != AppMode.driver) {
            return const ModeRestrictedPage(requiredMode: AppMode.driver);
          }
          final otherPartyId = isDriver ? request.riderId : request.driverId;

          return ActivityDetailBody(
            children: [
              ActivitySummaryCard(
                service: 'Delivery',
                id: request.id,
                status: request.status,
                date: request.createdAt,
              ),
              ActivityPersonHeader(
                key: const ValueKey('delivery-person'),
                userId: otherPartyId,
                subtitle: isDriver ? 'Customer' : 'Runner',
                reputationRole: isDriver ? 'passenger' : 'driver',
                emptyLabel: 'Finding a runner…',
              ),
              if (!isDriver && request.driverId != null)
                TripVehicleCard(
                  key: ValueKey((request.id, request.driverId)),
                  kind: 'delivery',
                  tripId: request.id,
                ),
              if (request.driverChangedAt != null && !isDriver)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: DriverChangedNotice(),
                ),
              ActivityLocationCard(
                pickupName: request.pickupName,
                destinationName: request.destinationName,
                pickup: activityLocation(
                  request.pickupName,
                  request.pickupLat,
                  request.pickupLng,
                ),
                destination: activityLocation(
                  request.destinationName,
                  request.destinationLat,
                  request.destinationLng,
                ),
              ),
              if (request.destinationRemark?.trim().isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: DestinationRemark(remark: request.destinationRemark),
                ),
              ActivityFacts(
                rows: [
                  (label: 'Service', value: _categoryLabel(request.category)),
                  (
                    label: 'Distance',
                    value: '${request.distanceKm.toStringAsFixed(1)} km',
                  ),
                  if (request.foodItems.isNotEmpty)
                    (label: 'Items', value: request.foodItems.join('\n')),
                  if (request.instructions.isNotEmpty)
                    (label: 'Instructions', value: request.instructions),
                ],
              ),
              const Divider(height: 40),
              ActivityPaymentCard(
                flat: true,
                amount: request.fare + (request.itemCost ?? 0),
                label: 'Total',
                status: request.paymentStatus,
                method: request.paymentMethod == 'toyyibpay'
                    ? 'ToyyibPay'
                    : request.paymentMethod == 'cash'
                    ? 'Cash'
                    : 'Not recorded',
                breakdown: [
                  if (request.itemBudget != null)
                    (
                      label: 'Item budget (max)',
                      value: 'RM ${request.itemBudget!.toStringAsFixed(2)}',
                    ),
                  if (request.itemCost != null)
                    (
                      label: 'Actual item cost',
                      value: 'RM ${request.itemCost!.toStringAsFixed(2)}',
                    ),
                  (
                    label: 'Delivery charge',
                    value: 'RM ${request.fare.toStringAsFixed(2)}',
                  ),
                ],
                attachment: request.receiptUrl == null
                    ? null
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(
                          request.receiptUrl!,
                          height: 160,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Text('Receipt image unavailable.'),
                        ),
                      ),
                note: request.itemBudget != null
                    ? 'You pay the actual item cost and delivery charge. Your budget is a spending limit, not an extra charge.'
                    : null,
              ),
              const Divider(height: 40),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isDriver &&
                      request.status == 'accepted' &&
                      (request.paymentStatus == 'unpaid' ||
                          request.paymentMethod == 'toyyibpay') &&
                      request.itemCost == null) ...[
                    JobHandoffButton(kind: 'delivery', jobId: request.id),
                    const SizedBox(height: 12),
                  ],
                  if (isDriver &&
                      JobNavigationTarget.delivery(request) != null) ...[
                    JobNavigateButton(
                      target: JobNavigationTarget.delivery(request),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (isDriver || isCustomer)
                    DeliveryFlowPanel(
                      request: request,
                      isDriver: isDriver,
                      embedded: true,
                    ),
                  if (['accepted', 'in_progress'].contains(request.status) &&
                      otherPartyId != null) ...[
                    if (!isDriver)
                      LiveDriverDistanceCard(
                        driverId: otherPartyId,
                        targetLat: request.status == 'in_progress'
                            ? request.destinationLat
                            : request.pickupLat,
                        targetLng: request.status == 'in_progress'
                            ? request.destinationLng
                            : request.pickupLng,
                      ),
                    const SizedBox(height: 12),
                    SosButton(
                      referenceType: 'delivery_request',
                      referenceId: request.id,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (otherPartyId != null)
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: Text(
                          isDriver ? 'Chat with Customer' : 'Chat with Runner',
                        ),
                        onPressed: () async {
                          final profile = await _profileService.getProfile(
                            otherPartyId,
                          );
                          if (context.mounted) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => !isDriver && !isCustomer
                                    ? CampusConversationPage(
                                        peerId: otherPartyId,
                                        title: profile?.name ?? 'Runner',
                                      )
                                    : DeliveryChatPage(
                                        requestId: request.id,
                                        otherPartyName: profile?.name ?? 'User',
                                        otherPartyId: otherPartyId,
                                      ),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  if (isCustomer && request.status == 'finding_driver') ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Cancel request'),
                              content: const Text(
                                'Cancel this delivery request?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('No'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.red,
                                  ),
                                  child: const Text('Cancel'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            try {
                              await AppOverlay.run(
                                'Cancelling delivery request...',
                                () {
                                  return _deliveryService.cancelRequest(
                                    request.id,
                                  );
                                },
                              );
                              if (context.mounted) {
                                await AppOverlay.success(
                                  'Request cancelled',
                                  'Delivery request cancelled successfully.',
                                );
                                if (context.mounted) Navigator.pop(context);
                              }
                            } on DeliveryException catch (error) {
                              if (context.mounted) {
                                await AppOverlay.error(
                                  'Cancellation failed',
                                  error.message,
                                );
                              }
                            }
                          }
                        },
                        child: const Text(
                          'Cancel request',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_myId == request.riderId &&
                      (otherPartyId != null ||
                          request.status == 'pending_payment') &&
                      request.status != 'cancelled' &&
                      request.paymentStatus != 'paid') ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: _isPaying
                            ? const SizedBox(
                                height: 16,
                                width: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.payment),
                        label: Text(_isPaying ? 'Opening...' : 'Pay now'),
                        onPressed: _isPaying ? null : () => _payNow(request),
                      ),
                    ),
                  ],
                  if (isDriver &&
                      request.paymentStatus != 'paid' &&
                      (!DeliveryService.requiresPurchase(request.category) ||
                          request.itemCost != null) &&
                      [
                        'accepted',
                        'purchased',
                        'in_progress',
                        'completed',
                      ].contains(request.status)) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: _isMarkingPaid
                            ? const SizedBox(
                                height: 16,
                                width: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline),
                        label: const Text('Mark as paid (cash)'),
                        onPressed: _isMarkingPaid
                            ? null
                            : () => _markAsPaid(request.id),
                      ),
                    ),
                  ],
                ],
              ),
              if (request.status == 'completed' && CampusService.enabled)
                TransactionReviewCard(kind: 'delivery', sourceId: request.id),
            ],
          );
        },
      ),
    );
  }
}
