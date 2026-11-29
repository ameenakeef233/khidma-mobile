import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/delivery_request.dart';
import '../services/delivery_service.dart';
import '../services/delivery_fare_service.dart';
import '../services/payment_service.dart';
import '../services/profile_service.dart';
import 'delivery_chat_page.dart';
import '../widgets/live_driver_distance_card.dart';
import '../widgets/sos_button.dart';
import '../widgets/delivery_flow_panel.dart';
import '../widgets/app_overlay.dart';

class DeliveryDetailPage extends StatefulWidget {
  const DeliveryDetailPage({super.key, required this.requestId});

  final String requestId;

  @override
  State<DeliveryDetailPage> createState() => _DeliveryDetailPageState();
}

class _DeliveryDetailPageState extends State<DeliveryDetailPage> {
  final _deliveryService = DeliveryService();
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
      await AppOverlay.run('Preparing payment...', () async {
        final url = await _paymentService.createDeliveryPaymentUrl(request.id);
        final uri = Uri.parse(url);
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          throw const PaymentException('Unable to open the payment link.');
        }
      });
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
      appBar: AppBar(title: const Text('Delivery Details')),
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
          final otherPartyId = isDriver ? request.riderId : request.driverId;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (otherPartyId != null)
                  FutureBuilder<ProfileInfo?>(
                    future: _profileService.getProfile(otherPartyId),
                    builder: (context, profileSnapshot) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const CircleAvatar(
                                radius: 32,
                                child: Icon(Icons.person, size: 32),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      profileSnapshot.data?.name ??
                                          'Loading...',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 18,
                                      ),
                                    ),
                                    Text(isDriver ? 'Customer' : 'Runner'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  )
                else
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Looking for a runner...'),
                    ),
                  ),
                const SizedBox(height: 20),
                _DetailRow(
                  label: 'Category',
                  value: _categoryLabel(request.category),
                ),
                _DetailRow(label: 'Pickup', value: request.pickupName),
                _DetailRow(
                  label: 'Destination',
                  value: request.destinationName,
                ),
                _DetailRow(label: 'Instructions', value: request.instructions),
                _DetailRow(
                  label: 'Distance',
                  value: '${request.distanceKm.toStringAsFixed(1)} km',
                ),
                _DetailRow(
                  label: 'Delivery fee',
                  value:
                      'RM ${DeliveryFareService.deliveryFee(request.distanceKm).toStringAsFixed(2)}',
                ),
                if (DeliveryFareService.assistanceFee(request.category) > 0)
                  _DetailRow(
                    label: 'Shopping assistance',
                    value:
                        'RM ${DeliveryFareService.assistanceFee(request.category).toStringAsFixed(2)}',
                  ),
                _DetailRow(
                  label: 'Service fee',
                  value: 'RM ${request.fare.toStringAsFixed(2)}',
                ),
                if (request.itemBudget != null)
                  _DetailRow(
                    label: 'Item budget (max)',
                    value: 'RM ${request.itemBudget!.toStringAsFixed(2)}',
                  ),
                if (request.itemCost != null)
                  _DetailRow(
                    label: 'Actual item cost',
                    value: 'RM ${request.itemCost!.toStringAsFixed(2)}',
                  ),
                _DetailRow(label: 'Status', value: request.status),
                _DetailRow(
                  label: 'Payment',
                  value: request.paymentStatus == 'paid' ? 'Paid ✓' : 'Unpaid',
                ),
                const SizedBox(height: 24),
                DeliveryFlowPanel(request: request, isDriver: isDriver),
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
                              builder: (_) => DeliveryChatPage(
                                requestId: request.id,
                                otherPartyName: profile?.name ?? 'User',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                if (!isDriver && request.status == 'finding_driver') ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Cancel Request'),
                            content: const Text(
                              'Cancel this delivery request?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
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
                        'Cancel Request',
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
                      label: Text(_isPaying ? 'Opening...' : 'Pay Now'),
                      onPressed: _isPaying ? null : () => _payNow(request),
                    ),
                  ),
                ],
                if (isDriver &&
                    request.paymentStatus != 'paid' &&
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
                      label: const Text('Mark as Paid (cash)'),
                      onPressed: _isMarkingPaid
                          ? null
                          : () => _markAsPaid(request.id),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: const TextStyle(color: Colors.grey)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
