import '../widgets/destination_remark.dart';
import '../widgets/listing_photos.dart';
import '../widgets/page_refresh.dart';
import 'payment_review_page.dart';
import '../widgets/rated_profile_name.dart';
import '../widgets/listing_age.dart';
import '../widgets/marketplace_ui.dart';
import '../widgets/campus_ui.dart';
import 'edit_listing_page.dart';
import '../models/payment_quote.dart';
import '../widgets/app_mode_host.dart';
import '../services/app_mode_service.dart';
import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../widgets/campus_sharing.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
import '../services/delivery_service.dart';
import '../services/delivery_fare_service.dart';
import '../services/routes_service.dart';
import '../widgets/location_autocomplete_field.dart';
import 'marketplace_order_detail_page.dart';

class ListingDetailPage extends StatefulWidget {
  const ListingDetailPage({super.key, required this.listing, this.service});
  final MarketplaceService? service;

  final MarketplaceListing listing;

  @override
  State<ListingDetailPage> createState() => _ListingDetailPageState();
}

class _ListingDetailPageState extends State<ListingDetailPage> {
  final _destinationRemarkController = TextEditingController();
  late final _marketplaceService = widget.service ?? MarketplaceService();
  final _profileService = ProfileService();
  final _paymentService = PaymentService();
  bool _isBusy = false;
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
        await AppOverlay.error(
          'Something went wrong',
          'Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _buyFromSeller(MarketplaceListing listing) async {
    if (_isBusy || listing.status != 'available') return;
    setState(() => _isBusy = true);
    try {
      final total =
          listing.price +
          (listing.dealMethod == 'cod' ? listing.codFee ?? 0 : 0);
      String? orderId;
      final confirmed = await reviewPayment(
        context,
        confirmLabel: 'Confirm order',
        loadQuote: () async => PaymentQuote(
          reference: 'listing:${listing.id}',
          title: listing.name,
          lines: [
            PaymentLine('Item price', listing.price),
            if (listing.dealMethod == 'cod')
              PaymentLine('Seller delivery fee', listing.codFee ?? 0),
          ],
          details: {'Shipping': 'Seller arranges delivery'},
          method: 'Pay directly to the seller',
          note: 'The seller chooses the courier or delivers the item. Agree on any shipping charge and payment in chat. This request stays unpaid until the seller confirms payment.',
        ),
        onConfirm: (_) async {
          orderId = await _marketplaceService.confirmPurchase(
            listing.id,
            total,
          );
        },
      );
      if (!confirmed || !mounted || orderId == null) return;
      if (!mounted) return;
      await AppOverlay.success(
        'Purchase request ready',
        'The seller will arrange shipping. Confirm the address, shipping charge and payment in chat.',
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              MarketplaceChatPage(orderId: orderId!, otherPartyName: 'Seller'),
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
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          return SingleChildScrollView(
            child: Padding(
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
                    selectedLocation: selected,
                    currentLatitude: lat,
                    currentLongitude: lng,
                    onSelected: (location) {
                      update(() => selected = location);
                    },
                  ),
                  const SizedBox(height: 12),
                  DestinationRemarkField(
                    controller: _destinationRemarkController,
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: selected == null
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Use this destination'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    return selected;
  }

  void _openOrder(String id) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => MarketplaceOrderDetailPage(orderId: id),
      ),
    );
  }

  Future<void> _buyWithDelivery(MarketplaceListing listing) async {
    if (_isBusy || listing.status != 'available') return;
    setState(() => _isBusy = true);
    try {
      final existing = await _marketplaceService.getMarketplaceCheckout(
        listing.id,
      );
      if (!mounted) return;
      if (existing != null) {
        if (existing.paymentStatus == 'unpaid' &&
            existing.status == 'pending') {
          if (existing.deferredShipping) {
            if (!await reviewPayment(
              context,
              loadQuote: () => _paymentService.getMarketplaceQuote(existing.id),
              onConfirm: (quote) async => openPaymentUrl(
                await _paymentService.createMarketplacePaymentUrl(
                  existing.id,
                  reviewedTotal: quote.total,
                ),
              ),
            ))
              return;
          } else if (existing.deliveryRequestId != null) {
            if (!await reviewPayment(
              context,
              loadQuote: () =>
                  _paymentService.getDeliveryQuote(existing.deliveryRequestId!),
              onConfirm: (quote) async => openPaymentUrl(
                await _paymentService.createDeliveryPaymentUrl(
                  existing.deliveryRequestId!,
                  reviewedTotal: quote.total,
                ),
              ),
            ))
              return;
          }
        }
        if (mounted) _openOrder(existing.id);
        return;
      }
      if (listing.pickupLat == null || listing.pickupLng == null) {
        throw const MarketplaceException(
          'The seller has not set an item location.',
        );
      }
      final pickup = SelectedLocation(
        placeId: 'seller_pickup',
        name: listing.pickupName ?? 'Seller location',
        address: '',
        latitude: listing.pickupLat!,
        longitude: listing.pickupLng!,
      );
      final area = await DeliveryService().pickupArea();
      if (area == null)
        throw const MarketplaceException(
          'Campus delivery area is not configured yet.',
        );
      final scope = area.contains(pickup) ? 'inside' : 'outside';
      final destination = await _pickDestination();
      if (destination == null || !mounted) return;
      final route = await RoutesService().computeRoute(
        pickup: pickup,
        destination: destination,
      );
      final fee = DeliveryFareService.deliveryFee(
        route.distanceKm,
        pickupScope: scope,
      );
      if (!mounted) return;
      String? orderId;
      final opened = await reviewPayment(
        context,
        loadQuote: () async => PaymentQuote(
          reference: 'listing:${listing.id}',
          title: listing.name,
          lines: [
            PaymentLine('Item price', listing.price),
            PaymentLine('Delivery fee', fee),
          ],
          details: {
            'Pickup': pickup.name,
            'Destination': destination.name,
            'Pickup area': scope == 'inside'
                ? 'Inside campus'
                : 'Outside campus',
          },
          note: 'After payment, the seller chooses KHIDMA delivery or sends the item themselves. This delivery fee is included in your total. No extra delivery payment.',
        ),
        onConfirm: (quote) async {
          orderId ??= await _marketplaceService.createCheckout(
            listing: listing,
            destinationName: destination.name,
            destinationLat: destination.latitude,
            destinationLng: destination.longitude,
            destinationRemark: _destinationRemarkController.text,
            distanceKm: route.distanceKm,
            shippingFee: fee,
          );
          await openPaymentUrl(
            await _paymentService.createMarketplacePaymentUrl(
              orderId!,
              reviewedTotal: quote.total,
            ),
          );
        },
      );
      if (opened && mounted && orderId != null) _openOrder(orderId!);
    } catch (error) {
      if (mounted)
        await AppOverlay.error(
          'Unable to continue checkout',
          error is MarketplaceException
              ? error.message
              : error is PaymentException
              ? error.message
              : 'Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _markAsSold() async {
    if (_isBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Payment received?'),
        content: const Text(
          'Only mark this item sold after you have received the buyer’s payment.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Payment received'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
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
        await AppOverlay.error(
          'Something went wrong',
          'Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  void dispose() {
    _destinationRemarkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver) {
      return const ModeRestrictedPage(
        requiredMode: AppMode.normal,
        message: 'Switch to Normal mode to use Marketplace.',
      );
    }
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Listing details'),
        actions: [
          if (CampusService.enabled)
            IconButton(
              tooltip: 'Share in Khidma',
              icon: const Icon(Icons.send_outlined),
              onPressed: () => showCampusShare(
                context,
                SharedResource('listing', widget.listing.id),
              ),
            ),
          if (CampusService.enabled)
            CampusPublishButton(
              resource: SharedResource('listing', widget.listing.id),
            ),
        ],
      ),
      body: PageRefresh(
        child: RefreshStreamBuilder<MarketplaceListing?>(
          key: ValueKey(_listingGeneration),
          createStream: () =>
              _marketplaceService.watchListing(widget.listing.id),
          builder: (context, listingSnapshot) {
            if (listingSnapshot.hasError ||
                (listingSnapshot.connectionState == ConnectionState.done &&
                    !listingSnapshot.hasData)) {
              return RefreshContent(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Unable to load listing.'),
                      TextButton(
                        onPressed: () => setState(() {
                          _listingGeneration++;
                        }),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final listing = listingSnapshot.data;
            if (listing == null) {
              return listingSnapshot.connectionState == ConnectionState.waiting
                  ? const Center(child: CircularProgressIndicator())
                  : const Center(child: Text('Listing no longer available.'));
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                AspectRatio(
                  aspectRatio: 1.15,
                  child: ListingPhotoGallery(
                    key: ValueKey(listing.photos.join()),
                    urls: listing.photos,
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          MarketTag(
                            listing.status == 'sold' ? 'Sold' : 'Available',
                            active: listing.status != 'sold',
                          ),
                          MarketTag(switch (listing.dealMethod) {
                            'delivery' => 'Delivery',
                            'cod' => 'Delivery',
                            _ => 'Meetup',
                          }),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        [
                          if (listing.conditionLabel != null)
                            listing.conditionLabel!,
                          'Listed ${listingAge(listing.createdAt)}',
                        ].join(' · '),
                        style: campusCaption,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        listing.name,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          letterSpacing: -.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'RM ${listing.price.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: context.khidma.accent,
                        ),
                      ),
                      if (CampusService.enabled) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Divider(height: 1),
                        ),
                        RatedProfileName(
                          userId: listing.sellerId,
                          role: 'seller',
                          reputation: listing.sellerReputation,
                          showRating: false,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _DetailSection(
                  title: 'About this item',
                  children: [
                    Text(
                      listing.description?.isNotEmpty == true
                          ? listing.description!
                          : 'No description added.',
                      style: const TextStyle(height: 1.5),
                    ),
                    if (listing.location?.isNotEmpty == true) ...[
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 18,
                            color: context.khidma.mutedInk,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              listing.location!,
                              style: campusCaption,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    MarketplaceLikeControl(listingId: listing.id),
                  ],
                ),
                const SizedBox(height: 18),
                _DetailSection(
                  title: 'Handover',
                  children: [
                    if (listing.dealMethod == 'meetup') ...[
                      const MeetupPaymentNotice(),
                      if (listing.meetupInfo?.isNotEmpty == true) ...[
                        const SizedBox(height: 14),
                        Text(listing.meetupInfo!, style: campusCaption),
                      ],
                    ] else
                      _DealMethodInfo(listing: listing),
                  ],
                ),
                const SizedBox(height: 22),
                if (_isSeller) ...[
                  _DetailSection(
                    title: 'Manage your listing',
                    children: [
                      OutlinedButton.icon(
                        onPressed: _isBusy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      EditListingPage(listing: listing),
                                ),
                              ),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit listing'),
                      ),
                      if (listing.status != 'sold') ...[
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: _isBusy ? null : _markAsSold,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Mark as Sold'),
                        ),
                      ],
                      const SizedBox(height: 20),
                      _SellerOrdersSection(
                        listingId: listing.id,
                        marketplaceService: _marketplaceService,
                        profileService: _profileService,
                      ),
                    ],
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    onPressed: _isBusy ? null : _chatWithSeller,
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Chat with Seller'),
                  ),
                  const SizedBox(height: 12),
                  if (listing.status == 'available' &&
                      ['delivery', 'cod'].contains(listing.dealMethod))
                    FilledButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => listing.dealMethod == 'delivery'
                                ? _buyWithDelivery(listing)
                                : _buyFromSeller(listing),
                      icon: Icon(
                        listing.dealMethod == 'meetup'
                            ? Icons.handshake_outlined
                            : Icons.shopping_bag_outlined,
                      ),
                      label: Text('Buy Now'),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

// A flat section keeps the item readable without stacking card surfaces.
class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 24),
      Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 12),
      ...children,
    ],
  );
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
    return RefreshStreamBuilder<List<MarketplaceOrder>>(
      createStream: () => marketplaceService.watchOrdersForListing(listingId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final orders = snapshot.data!
            .where(
              (order) =>
                  order.dealMethod != null || order.paymentStatus == 'paid',
            )
            .toList();
        if (orders.isEmpty) {
          return Text(
            'No purchases yet. Messages stay in Community.',
            style: TextStyle(color: context.khidma.mutedInk),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Buyers',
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm buyer payment'),
        content: const Text(
          'Confirm only after you have received the agreed payment. The item will be marked Sold.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Payment received'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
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
        await AppOverlay.error(
          'Something went wrong',
          'Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isMarking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshStreamBuilder<ProfileInfo?>(
      createStream: () =>
          widget.profileService.getProfile(widget.order.buyerId).asStream(),
      builder: (context, snapshot) {
        final buyerName = snapshot.data?.name ?? '...';
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.khidma.card,
            borderRadius: KhidmaLayout.smallRadius,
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
              if (widget.order.paymentStatus == 'paid')
                Flexible(
                  child: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => MarketplaceOrderDetailPage(
                          orderId: widget.order.id,
                        ),
                      ),
                    ),
                    child: Text(
                      widget.order.needsShippingChoice
                          ? 'Arrange delivery'
                          : 'View order',
                    ),
                  ),
                ),
              if (widget.order.paymentStatus != 'paid' &&
                  (['cod', 'meetup'].contains(widget.order.dealMethod) ||
                      widget.order.sellerShips))
                TextButton(
                  onPressed: _isMarking ? null : _markPaid,
                  child: _isMarking
                      ? const SizedBox(
                          height: 14,
                          width: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Confirm payment'),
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
        title = 'Delivery';
        subtitle = 'Pay for the item and delivery together. After payment, the seller chooses KHIDMA delivery or sends it themselves.';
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
        color: context.khidma.softGreen,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.khidma.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: context.khidma.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.khidma.mutedInk,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
