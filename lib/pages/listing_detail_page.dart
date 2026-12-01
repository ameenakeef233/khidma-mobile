import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/marketplace_listing.dart';
import '../models/marketplace_order.dart';
import '../services/marketplace_service.dart';
import '../services/payment_service.dart';
import '../widgets/meetup_payment_notice.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/marketplace_like_control.dart';
import '../widgets/app_overlay.dart';
import '../pages/marketplace_chat_page.dart';

import 'package:geolocator/geolocator.dart';

import '../models/selected_location.dart';
import '../services/driver_status_service.dart';
import '../services/delivery_fare_service.dart';
import '../services/routes_service.dart';
import '../widgets/location_autocomplete_field.dart';
import 'delivery_finding_runner_page.dart';

class ListingDetailPage extends StatefulWidget {
  const ListingDetailPage({super.key, required this.listing});

  final MarketplaceListing listing;

  @override
  State<ListingDetailPage> createState() => _ListingDetailPageState();
}

class _ListingDetailPageState extends State<ListingDetailPage> {
  final _marketplaceService = MarketplaceService();
  final _profileService = ProfileService();
  final _paymentService = PaymentService();
  bool _isBusy = false;
  late Stream<MarketplaceListing?> _listingStream = _marketplaceService
      .watchListing(widget.listing.id);
  int _listingGeneration = 0;

  bool get _isSeller =>
      Supabase.instance.client.auth.currentUser?.id == widget.listing.sellerId;

  Future<void> _chatWithSeller() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final chatDetails = await AppOverlay.run(
        'Opening seller chat...',
        () async {
          final orderId = await _marketplaceService.getOrCreateOrder(
            listingId: widget.listing.id,
            sellerId: widget.listing.sellerId,
            amount: widget.listing.price,
          );
          final seller = await _profileService.getProfile(
            widget.listing.sellerId,
          );
          return (orderId: orderId, sellerName: seller?.name ?? 'Seller');
        },
      );
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MarketplaceChatPage(
              orderId: chatDetails.orderId,
              otherPartyName: chatDetails.sellerName,
            ),
          ),
        );
      }
    } on MarketplaceException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to open seller chat', error.message);
    } catch (error) {
      if (mounted)
        await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _buyInPerson(MarketplaceListing listing) async {
    if (_isBusy || listing.status != 'available') return;
    final meetup = listing.dealMethod == 'meetup';
    setState(() => _isBusy = true);
    try {
      final total =
          listing.price +
          (listing.dealMethod == 'cod' ? listing.codFee ?? 0 : 0);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(meetup ? 'Confirm Meetup Order' : 'Confirm purchase'),
          content: Text(
            meetup
                ? 'Total: RM ${total.toStringAsFixed(2)}. Pay directly to the seller. Online payment is not available for meetup orders. Arrange payment directly with the seller.'
                : 'Total: RM ${total.toStringAsFixed(2)}. Arrange payment and collection with the seller.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(meetup ? 'Confirm Meetup Order' : 'Confirm'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final orderId = await AppOverlay.run(
        meetup ? 'Confirming meetup order...' : 'Preparing purchase...',
        () async {
          return _marketplaceService.confirmPurchase(listing.id, total);
        },
      );
      if (!mounted) return;
      await AppOverlay.success(
        meetup ? 'Meetup order confirmed' : 'Purchase request ready',
        meetup
            ? 'Arrange payment directly with the seller. This order remains unpaid until payment is confirmed.'
            : 'Arrange collection and payment with the seller.',
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              MarketplaceChatPage(orderId: orderId, otherPartyName: 'Seller'),
        ),
      );
    } catch (error) {
      if (mounted) {
        await AppOverlay.error(
          'Unable to prepare purchase',
          error is MarketplaceException ? error.message : 'Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<SelectedLocation?> _pickDestination() async {
    double? lat;
    double? lng;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.always ||
            permission == LocationPermission.whileInUse) {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
            ),
          );
          lat = position.latitude;
          lng = position.longitude;
        }
      }
    } catch (_) {}

    if (!mounted) return null;

    SelectedLocation? selected;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Where should it be delivered?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              LocationAutocompleteField(
                label: 'Destination',
                icon: Icons.location_on_outlined,
                selectedLocation: null,
                currentLatitude: lat,
                currentLongitude: lng,
                onSelected: (location) {
                  selected = location;
                  Navigator.pop(context);
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
    return selected;
  }

  Future<void> _buyWithDelivery(MarketplaceListing listing) async {
    if (_isBusy || listing.status != 'available') return;
    setState(() => _isBusy = true);
    try {
      // Recover the stored quote before asking for a new destination or creating
      // another order. Network errors must not fall through to another checkout.
      final existing = await _marketplaceService.getDeliveryCheckout(
        listing.id,
      );
      if (!mounted) return;
      if (existing != null) {
        if (existing.awaitingPayment) {
          await AppOverlay.run('Reopening payment...', () async {
            final url = await _paymentService.createPaymentUrl(
              bookingId: 'market:${existing.orderId}',
              fare: existing.total,
            );
            if (!await launchUrl(
              Uri.parse(url),
              mode: LaunchMode.externalApplication,
            )) {
              throw const PaymentException('Unable to open the payment link.');
            }
          });
        }
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DeliveryFindingRunnerPage(
              requestId: existing.deliveryRequestId,
            ),
          ),
        );
        return;
      }
      if (listing.pickupLat == null || listing.pickupLng == null) {
        throw const MarketplaceException(
          'The seller has not set a pickup location for delivery.',
        );
      }

      final destination = await _pickDestination();
      if (destination == null || !mounted) return;

      final route = await RoutesService().computeRoute(
        pickup: SelectedLocation(
          placeId: 'seller_pickup',
          name: listing.pickupName ?? 'Seller location',
          address: '',
          latitude: listing.pickupLat!,
          longitude: listing.pickupLng!,
        ),
        destination: destination,
      );
      final deliveryFare = DeliveryFareService.deliveryFee(route.distanceKm);

      final activeCount = await DriverStatusService().getActiveDriverCount();
      if (activeCount == 0 && mounted) {
        await AppOverlay.warning(
          'No drivers online',
          'You can continue with the delivery request, but it may take longer to be accepted.',
        );
      }

      if (!mounted) return;
      final ids = await AppOverlay.run(
        'Creating delivery order and preparing payment...',
        () async {
          final created = await _marketplaceService.createDeliveryOrder(
            listing: listing,
            destinationName: destination.name,
            destinationLat: destination.latitude,
            destinationLng: destination.longitude,
            distanceKm: route.distanceKm,
            deliveryFare: deliveryFare,
          );
          final totalFare = listing.price + deliveryFare;
          final url = await _paymentService.createPaymentUrl(
            bookingId: 'market:${created['orderId']}',
            fare: totalFare,
          );
          final uri = Uri.parse(url);
          if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
            throw const PaymentException('Unable to open the payment link.');
          }
          return created;
        },
      );
      if (mounted) {
        await AppOverlay.info(
          'Payment page opened',
          'Complete payment to continue with delivery.',
        );
      }

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                DeliveryFindingRunnerPage(requestId: ids['deliveryRequestId']!),
          ),
        );
      }
    } on MarketplaceException catch (error) {
      if (mounted)
        await AppOverlay.error(
          'Unable to create delivery order',
          error.message,
        );
    } on PaymentException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to open payment', error.message);
    } catch (error) {
      if (mounted)
        await AppOverlay.error('Something went wrong', 'Error: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _markAsSold() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await AppOverlay.run(
        'Updating listing...',
        () => _marketplaceService.markAsSold(widget.listing.id),
      );
      if (mounted) {
        await AppOverlay.success('Listing marked as sold');
      }
    } on MarketplaceException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to update listing', error.message);
    } catch (error) {
      if (mounted)
        await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Listing Details')),
      body: StreamBuilder<MarketplaceListing?>(
        key: ValueKey(_listingGeneration),
        stream: _listingStream,
        builder: (context, listingSnapshot) {
          if (listingSnapshot.hasError ||
              listingSnapshot.connectionState == ConnectionState.done) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Unable to load listing.'),
                  TextButton(
                    onPressed: () => setState(() {
                      _listingGeneration++;
                      _listingStream = _marketplaceService.watchListing(
                        widget.listing.id,
                      );
                    }),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }
          final listing = listingSnapshot.data;
          if (listing == null) {
            return listingSnapshot.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : const Center(child: Text('Listing no longer available.'));
          }
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (listing.imageUrl != null)
                  Image.network(
                    listing.imageUrl!,
                    width: double.infinity,
                    height: 260,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) => Container(
                      height: 260,
                      color: KhidmaColors.softGreen,
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        color: KhidmaColors.primary,
                        size: 48,
                      ),
                    ),
                  )
                else
                  Container(
                    height: 260,
                    width: double.infinity,
                    color: KhidmaColors.softGreen,
                    child: Icon(
                      Icons.shopping_bag_outlined,
                      color: KhidmaColors.primary,
                      size: 48,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.name,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'RM ${listing.price.toStringAsFixed(2)}',
                        style: TextStyle(
                          color: KhidmaColors.primary,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (listing.location != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: KhidmaColors.mutedInk,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              listing.location!,
                              style: TextStyle(color: KhidmaColors.mutedInk),
                            ),
                          ],
                        ),
                      ],
                      if (listing.description != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          listing.description!,
                          style: const TextStyle(height: 1.4),
                        ),
                      ],
                      const SizedBox(height: 8),
                      MarketplaceLikeControl(listingId: listing.id),
                      const SizedBox(height: 8),
                      Text(
                        listing.status == 'sold' ? 'SOLD' : 'Available',
                        style: TextStyle(
                          color: listing.status == 'sold'
                              ? Colors.red
                              : Colors.green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (_isSeller) ...[
                        if (listing.status != 'sold')
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.check_circle_outline),
                              label: const Text('Mark as Sold'),
                              onPressed: _isBusy ? null : _markAsSold,
                            ),
                          ),
                        const SizedBox(height: 16),
                        _SellerOrdersSection(
                          listingId: listing.id,
                          marketplaceService: _marketplaceService,
                          profileService: _profileService,
                        ),
                      ] else ...[
                        if (listing.dealMethod == 'meetup') ...[
                          const MeetupPaymentNotice(),
                          if (listing.meetupInfo?.isNotEmpty ?? false) ...[
                            const SizedBox(height: 8),
                            Text(
                              listing.meetupInfo!,
                              style: TextStyle(color: KhidmaColors.mutedInk),
                            ),
                          ],
                        ] else
                          _DealMethodInfo(listing: listing),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('Chat with Seller'),
                            onPressed: _isBusy ? null : _chatWithSeller,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (listing.status == 'available' &&
                            [
                              'delivery',
                              'cod',
                              'meetup',
                            ].contains(listing.dealMethod))
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              icon: Icon(
                                listing.dealMethod == 'meetup'
                                    ? Icons.handshake_outlined
                                    : Icons.payment,
                              ),
                              label: Text(
                                listing.dealMethod == 'delivery'
                                    ? 'Buy with Delivery'
                                    : listing.dealMethod == 'meetup'
                                    ? 'Confirm Meetup Order'
                                    : 'Buy Now',
                              ),
                              onPressed: _isBusy
                                  ? null
                                  : () => listing.dealMethod == 'delivery'
                                        ? _buyWithDelivery(listing)
                                        : _buyInPerson(listing),
                              style: FilledButton.styleFrom(
                                backgroundColor: KhidmaColors.primary,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SellerOrdersSection extends StatelessWidget {
  const _SellerOrdersSection({
    required this.listingId,
    required this.marketplaceService,
    required this.profileService,
  });

  final String listingId;
  final MarketplaceService marketplaceService;
  final ProfileService profileService;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<MarketplaceOrder>>(
      stream: marketplaceService.watchOrdersForListing(listingId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final orders = snapshot.data!;
        if (orders.isEmpty) {
          return Text(
            'No interested buyers yet.',
            style: TextStyle(color: KhidmaColors.mutedInk),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Interested Buyers',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            ...orders.map(
              (order) => _BuyerOrderTile(
                order: order,
                marketplaceService: marketplaceService,
                profileService: profileService,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BuyerOrderTile extends StatefulWidget {
  const _BuyerOrderTile({
    required this.order,
    required this.marketplaceService,
    required this.profileService,
  });

  final MarketplaceOrder order;
  final MarketplaceService marketplaceService;
  final ProfileService profileService;

  @override
  State<_BuyerOrderTile> createState() => _BuyerOrderTileState();
}

class _BuyerOrderTileState extends State<_BuyerOrderTile> {
  bool _isMarking = false;

  Future<void> _markPaid() async {
    setState(() => _isMarking = true);
    try {
      await AppOverlay.run(
        'Updating order payment status...',
        () => widget.marketplaceService.markOrderAsPaid(widget.order.id),
      );
      if (mounted) await AppOverlay.success('Payment status updated');
    } on MarketplaceException catch (error) {
      if (mounted)
        await AppOverlay.error(
          'Unable to update payment status',
          error.message,
        );
    } catch (error) {
      if (mounted)
        await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isMarking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ProfileInfo?>(
      future: widget.profileService.getProfile(widget.order.buyerId),
      builder: (context, snapshot) {
        final buyerName = snapshot.data?.name ?? '...';
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: KhidmaColors.card,
            borderRadius: KhidmaLayout.smallRadius,
            boxShadow: KhidmaLayout.cardShadow,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      buyerName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      widget.order.paymentStatus == 'paid' ? 'Paid' : 'Unpaid',
                      style: TextStyle(
                        fontSize: 12,
                        color: widget.order.paymentStatus == 'paid'
                            ? Colors.green
                            : Colors.orange,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chat_bubble_outline),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MarketplaceChatPage(
                        orderId: widget.order.id,
                        otherPartyName: buyerName,
                      ),
                    ),
                  );
                },
              ),
              if (widget.order.paymentStatus != 'paid' &&
                  ['cod', 'meetup'].contains(widget.order.dealMethod))
                TextButton(
                  onPressed: _isMarking ? null : _markPaid,
                  child: _isMarking
                      ? const SizedBox(
                          height: 14,
                          width: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Mark Paid'),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DealMethodInfo extends StatelessWidget {
  const _DealMethodInfo({required this.listing});
  final MarketplaceListing listing;

  @override
  Widget build(BuildContext context) {
    late String title;
    late String subtitle;
    late IconData icon;

    switch (listing.dealMethod) {
      case 'delivery':
        title = 'Delivery (Khidma)';
        subtitle =
            'Pay online and a Khidma runner will collect and deliver the item.';
        icon = Icons.delivery_dining_outlined;
        break;
      case 'cod':
        title = 'Cash on Delivery';
        subtitle = (listing.codFee == null || listing.codFee == 0)
            ? 'Pay cash when the item arrives. No additional fee.'
            : 'Pay cash when the item arrives. COD fee: RM ${listing.codFee!.toStringAsFixed(2)}.';
        icon = Icons.payments_outlined;
        break;
      default:
        title = 'Meetup';
        subtitle = (listing.meetupInfo?.isNotEmpty ?? false)
            ? listing.meetupInfo!
            : 'Contact the seller to arrange a meetup.';
        icon = Icons.handshake_outlined;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhidmaColors.softGreen,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: KhidmaColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: KhidmaColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: KhidmaColors.mutedInk),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
