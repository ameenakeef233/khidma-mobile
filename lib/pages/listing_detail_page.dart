import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/marketplace_listing.dart';
import '../models/marketplace_order.dart';
import '../services/marketplace_service.dart';
import '../services/payment_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
import '../pages/marketplace_chat_page.dart';
import 'delivery_request_page.dart';

import 'package:geolocator/geolocator.dart';

import '../models/route_result.dart';
import '../models/selected_location.dart';
import '../services/driver_status_service.dart';
import '../services/fare_service.dart';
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

  bool get _isSeller =>
      Supabase.instance.client.auth.currentUser?.id == widget.listing.sellerId;

  Future<void> _chatWithSeller() async {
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
          final seller = await _profileService.getProfile(widget.listing.sellerId);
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
      if (mounted) await AppOverlay.error('Unable to open seller chat', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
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
                'Hantar ke mana?',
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
    setState(() => _isBusy = true);
    try {
      if (listing.pickupLat == null || listing.pickupLng == null) {
        throw const MarketplaceException(
          'Penjual belum setup lokasi pickup untuk delivery.',
        );
      }

      final destination = await _pickDestination();
      if (destination == null) return;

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
      final deliveryFare = FareService.estimate(route.distanceKm);

      final activeCount = await DriverStatusService().getActiveDriverCount();
      if (activeCount == 0 && mounted) {
        await AppOverlay.warning(
          'No drivers online',
          'Delivery request boleh diteruskan, tetapi mungkin mengambil masa untuk diterima.',
        );
      }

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
            throw const PaymentException('Tidak dapat membuka pautan bayaran.');
          }
          return created;
        },
      );
      if (mounted) {
        await AppOverlay.info('Payment page opened', 'Complete payment to continue with delivery.');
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
      if (mounted) await AppOverlay.error('Unable to create delivery order', error.message);
    } on PaymentException catch (error) {
      if (mounted) await AppOverlay.error('Unable to open payment', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', 'Ralat: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _markAsSold() async {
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
      if (mounted) await AppOverlay.error('Unable to update listing', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Listing Details')),
      body: StreamBuilder<MarketplaceListing?>(
        stream: _marketplaceService.watchListing(widget.listing.id),
        initialData: widget.listing,
        builder: (context, listingSnapshot) {
          final listing = listingSnapshot.data ?? widget.listing;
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
                      _LikeRow(
                        listingId: listing.id,
                        marketplaceService: _marketplaceService,
                      ),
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
                        if (listing.status != 'sold' &&
                            listing.dealMethod == 'delivery')
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              icon: const Icon(Icons.payment),
                              label: const Text('Buy with Delivery'),
                              onPressed: _isBusy
                                  ? null
                                  : () => _buyWithDelivery(listing),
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
            'Belum ada pembeli berminat.',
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
      if (mounted) await AppOverlay.error('Unable to update payment status', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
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
              if (widget.order.paymentStatus != 'paid')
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
            'Boleh bayar online, runner Khidma akan ambil & hantar barang.';
        icon = Icons.delivery_dining_outlined;
        break;
      case 'cod':
        title = 'Cash on Delivery';
        subtitle = (listing.codFee == null || listing.codFee == 0)
            ? 'Bayar tunai bila barang sampai. Tiada fee tambahan.'
            : 'Bayar tunai bila barang sampai. Fee COD: RM ${listing.codFee!.toStringAsFixed(2)}.';
        icon = Icons.payments_outlined;
        break;
      default:
        title = 'Meetup';
        subtitle = (listing.meetupInfo?.isNotEmpty ?? false)
            ? listing.meetupInfo!
            : 'Hubungi penjual untuk atur tempat jumpa.';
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

class _LikeRow extends StatelessWidget {
  const _LikeRow({required this.listingId, required this.marketplaceService});

  final String listingId;
  final MarketplaceService marketplaceService;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        StreamBuilder<bool>(
          stream: marketplaceService.watchIsLikedByMe(listingId),
          builder: (context, snapshot) {
            final isLiked = snapshot.data ?? false;
            return IconButton(
              icon: AnimatedScale(
                scale: isLiked ? 1.3 : 1.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: Icon(
                  isLiked ? Icons.favorite : Icons.favorite_border,
                  color: isLiked ? Colors.red : Colors.grey,
                ),
              ),
              onPressed: () =>
                  marketplaceService.toggleLike(listingId, isLiked),
            );
          },
        ),
        StreamBuilder<int>(
          stream: marketplaceService.watchLikeCount(listingId),
          builder: (context, snapshot) {
            return Text('${snapshot.data ?? 0} like');
          },
        ),
      ],
    );
  }
}
