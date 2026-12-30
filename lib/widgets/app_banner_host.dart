import '../pages/profilepage.dart';
import '../pages/marketplace_order_detail_page.dart';
import '../widgets/job_handoff_chat_card.dart';
import '../pages/earnings_detail_page.dart';
import '../pages/campus_resource_page.dart';
import '../models/shared_resource.dart';
import '../services/campus_service.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/notification.dart';
import '../pages/booking_detail_page.dart';
import '../pages/carpool_ride_detail_page.dart';
import '../pages/community_page.dart';
import '../pages/delivery_detail_page.dart';
import '../pages/notifications_page.dart';
import '../pages/listing_detail_page.dart';
import '../services/booking_service.dart';
import '../services/delivery_service.dart';
import '../services/driver_status_service.dart';
import '../services/marketplace_service.dart';
import '../services/notification_service.dart';
import 'driver_location_broadcaster.dart';
import 'khidma_design.dart';
import 'trip_ui.dart';
import '../pages/register_driver_page.dart';
import '../widgets/app_overlay.dart';

/// Buka page ikut jenis notifikasi. Dikongsi banner dan page Notifications.
Future<void> openNotificationTarget(
  BuildContext context,
  AppNotification n,
  bool isDriver,
) async {
  final id = n.referenceId;
  if (id == null) return;
  Widget? page;
  switch (n.referenceType) {
    case 'profile':
      page = const ProfilePage();
      break;
    case 'marketplace_order':
      page = MarketplaceOrderDetailPage(orderId: id);
      break;
    case 'community_profile':
      if (CampusService.enabled)
        page = CampusResourcePage(resource: SharedResource('profile', id));
      break;
    case 'withdrawal_request':
      page = const EarningsDetailPage();
      break;
    case 'job_handoff':
      await openJobHandoffChat(context, id);
      return;
    case 'transport_booking':
      page = BookingDetailPage(bookingId: id, isDriver: isDriver);
      break;
    case 'carpool_ride':
      page = CarpoolRideDetailPage(rideId: id);
      break;
    case 'delivery_request':
      page = DeliveryDetailPage(requestId: id);
      break;
    case 'marketplace_listing':
    case 'marketplace_like':
      final l = await MarketplaceService().getListing(id);
      if (l == null || !context.mounted) return;
      page = ListingDetailPage(listing: l);
      break;
    case 'circle_invitation':
      if (CampusService.enabled)
        page = CampusResourcePage(resource: SharedResource('invite', id));
      break;
    case 'chat':
      page = const CommunityPage();
      break;
  }
  if (page == null || !context.mounted) return;
  final target = page;
  Navigator.push(context, MaterialPageRoute(builder: (_) => target));
}

class _Offer {
  const _Offer({
    required this.kind,
    required this.id,
    required this.fare,
    required this.pickup,
    required this.destination,
    this.riderId,
    this.subtitle,
    this.instructions,
  });
  final String kind; // 'ride' | 'delivery'
  final String id;
  final double fare;
  final String pickup;
  final String destination;
  final String? riderId;
  final String? subtitle;
  final String? instructions;
}

class _Item {
  _Item({this.offer, this.info, this.summaryCount});
  final _Offer? offer;
  final AppNotification? info;
  final int? summaryCount;
  final int uid = DateTime.now().microsecondsSinceEpoch;
}

class AppBannerHost extends StatefulWidget {
  const AppBannerHost({
    super.key,
    required this.isDriver,
    required this.child,
    this.bookingService,
    this.deliveryService,
    this.statusService,
    this.notificationService,
  });
  final BookingService? bookingService;
  final DeliveryService? deliveryService;
  final DriverStatusService? statusService;
  final NotificationService? notificationService;

  final bool isDriver;
  final Widget child;

  @override
  State<AppBannerHost> createState() => _AppBannerHostState();
}

class _AppBannerHostState extends State<AppBannerHost> {
  static const _offerSeconds = 20;
  static const _infoSeconds = 5;

  late final _bookings = widget.bookingService ?? BookingService();
  late final _deliveries = widget.deliveryService ?? DeliveryService();
  late final _notifs = widget.notificationService ?? NotificationService();
  late final _status = widget.statusService ?? DriverStatusService();

  final List<StreamSubscription> _subs = [];
  Timer? _statusTimer;
  Timer? _autoDismiss;
  Timer? _retry;

  bool _online = false;
  bool _busy = false;

  // tawaran
  final Map<String, List<_Offer>> _latestOffers = {};
  final Set<String> _offerSeen = {};
  final Map<String, DateTime> _offerSeenAt = {};
  final List<_Offer> _offers = [];

  // info
  Set<String> _knownNotif = {};
  Set<String> _unreadNotif = {};
  bool _firstNotif = true;
  final Map<String, DateTime> _keyShownAt = {};
  DateTime? _lastLike;
  DateTime? _lastInfoShown;
  final List<AppNotification> _infos = [];

  _Item? _current;

  String? get _myId => _bookings.currentUserId;

  @override
  void initState() {
    super.initState();
    // Realtime channels can close transiently (for example while a simulator
    // changes network state).  This host is a best-effort notification layer;
    // an error must not escape an unhandled stream subscription and take down
    // the active user journey.  The next channel emission repopulates state.
    _subs.add(
      _notifs.watchNotifications().listen(
        _onNotifs,
        onError: (Object error) {},
      ),
    );
    if (widget.isDriver) {
      _refreshOnline();
      _statusTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _refreshOnline(),
      );
      _subs.add(
        _bookings.watchAvailableBookings().listen(
          (list) => _onOffers(
            'ride',
            list
                .where(
                  (b) =>
                      b.riderId != _myId &&
                      b.driverId == null &&
                      b.status == 'finding_driver',
                )
                .map(
                  (b) => _Offer(
                    kind: 'ride',
                    id: b.id,
                    fare: b.fare,
                    pickup: b.pickupName,
                    destination: b.destinationName,
                    riderId: b.riderId,
                    subtitle:
                        '${b.distanceKm.toStringAsFixed(1)} km · ${fmtDateTime(b.scheduledAt)}',
                  ),
                )
                .toList(),
          ),
          onError: (Object error) {},
        ),
      );
      _subs.add(
        _deliveries.watchAvailableRequests().listen(
          (list) => _onOffers(
            'delivery',
            list
                .where(
                  (d) =>
                      d.riderId != _myId &&
                      d.driverId == null &&
                      d.status == 'finding_driver',
                )
                .map(
                  (d) => _Offer(
                    kind: 'delivery',
                    id: d.id,
                    fare: d.fare,
                    pickup: d.pickupName,
                    destination: d.destinationName,
                    instructions: d.runnerSummary,
                  ),
                )
                .toList(),
          ),
          onError: (Object error) {},
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _statusTimer?.cancel();
    _autoDismiss?.cancel();
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _refreshOnline() async {
    try {
      final on = await _status.getMyActiveStatus();
      if (!mounted || on == _online) return;
      setState(() {
        _online = on;
        if (!on) {
          _offerSeen.clear();
          _offers.clear();
          if (_current?.offer != null) _current = null;
        }
      });
      if (on) {
        for (final entry in _latestOffers.entries.toList()) {
          _onOffers(entry.key, entry.value);
        }
      }
    } catch (_) {}
  }

  // ---------- TAWARAN ----------
  void _onOffers(String kind, List<_Offer> list) {
    final ids = list.map((o) => '$kind:${o.id}').toSet();

    _latestOffers[kind] = list;
    // Keep existing offers discoverable when opening Job mode or going online.
    // Offline reads must not consume them before the driver can receive them.
    final freshList = _online
        ? list.where((o) => !_offerSeen.contains('$kind:${o.id}')).toList()
        : <_Offer>[];
    final now = DateTime.now();
    for (final o in freshList) {
      _offerSeen.add('$kind:${o.id}');
      _offerSeenAt[o.id] = now;
    }

    if (!mounted) return;
    setState(() {
      if (_online) _offers.addAll(freshList);
      _offers.removeWhere(
        (o) => o.kind == kind && !ids.contains('$kind:${o.id}'),
      );
      final c = _current?.offer;
      if (c != null && c.kind == kind && !ids.contains('$kind:${c.id}')) {
        _current = null;
        _autoDismiss?.cancel();
      }
    });
    _showNext(preemptInfo: true);
  }

  // ---------- INFO ----------
  void _onNotifs(List<AppNotification> items) {
    _unreadNotif = items.where((n) => !n.isRead).map((n) => n.id).toSet();
    _infos.removeWhere((n) => !_unreadNotif.contains(n.id));
    final current = _current;
    if ((current?.info != null && !_unreadNotif.contains(current!.info!.id)) ||
        (current?.summaryCount != null && _unreadNotif.isEmpty)) {
      _dismiss();
    }
    final ids = items.map((n) => n.id).toSet();
    if (_firstNotif) {
      _knownNotif = ids;
      _firstNotif = false;
      return;
    }
    final fresh = items
        .where((n) => !_knownNotif.contains(n.id) && !n.isRead)
        .toList();
    _knownNotif = ids;
    for (final n in fresh) {
      // tunggu sebentar supaya tawaran sama dikesan dahulu
      Future.delayed(const Duration(seconds: 2), () => _enqueueInfo(n));
    }
  }

  void _enqueueInfo(AppNotification n) {
    if (!mounted || !_unreadNotif.contains(n.id)) return;
    // Work offers use the live job feed in Job mode. In Normal mode the
    // compact Home hint replaces these role-wide notification banners.
    if (n.type == 'transport_booking_new' || n.type == 'delivery_request_new') {
      return;
    }
    if (widget.isDriver &&
        (n.referenceType == 'marketplace_listing' ||
            n.referenceType == 'marketplace_like')) {
      return;
    }
    final now = DateTime.now();

    // sama dengan tawaran yang baru keluar
    final ref = n.referenceId;
    if (ref != null) {
      final seen = _offerSeenAt[ref];
      if (seen != null && now.difference(seen).inSeconds < 8) return;
    }

    // benda sama dalam 30 saat
    final key = '${n.referenceType}:${n.referenceId}';
    final last = _keyShownAt[key];
    if (last != null && now.difference(last).inSeconds < 30) return;

    // like: paling banyak sekali setiap 5 minit
    if (n.referenceType == 'marketplace_like') {
      if (_lastLike != null && now.difference(_lastLike!).inMinutes < 5) return;
      _lastLike = now;
    }

    _keyShownAt[key] = now;
    setState(() => _infos.add(n));
    _showNext();
  }

  // ---------- PAPARAN ----------
  void _showNext({bool preemptInfo = false}) {
    if (!mounted) return;

    if (_current != null) {
      // tawaran boleh ganti banner info yang tengah tunjuk
      if (preemptInfo && _current!.offer == null && _offers.isNotEmpty) {
        _autoDismiss?.cancel();
        setState(() => _current = null);
      } else {
        return;
      }
    }

    if (_offers.isNotEmpty) {
      setState(() => _current = _Item(offer: _offers.removeAt(0)));
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      _autoDismiss?.cancel();
      _autoDismiss = Timer(const Duration(seconds: _offerSeconds), _dismiss);
      return;
    }

    if (_infos.isEmpty) return;

    // jarak minimum antara banner info
    final since = _lastInfoShown == null
        ? 99
        : DateTime.now().difference(_lastInfoShown!).inSeconds;
    if (since < 3) {
      _retry?.cancel();
      _retry = Timer(Duration(seconds: 3 - since), _showNext);
      return;
    }

    _Item item;
    if (_infos.length > 3) {
      item = _Item(summaryCount: _infos.length);
      _infos.clear();
    } else {
      item = _Item(info: _infos.removeAt(0));
    }
    setState(() => _current = item);
    _lastInfoShown = DateTime.now();
    HapticFeedback.lightImpact();
    _autoDismiss?.cancel();
    _autoDismiss = Timer(const Duration(seconds: _infoSeconds), _dismiss);
  }

  void _dismiss() {
    _autoDismiss?.cancel();
    if (!mounted) return;
    setState(() => _current = null);
    _showNext();
  }

  Future<void> _accept(_Offer o) async {
    if (_busy) return;
    _autoDismiss?.cancel();
    setState(() => _busy = true);
    String? error;
    try {
      final vehicleId = await activeVehicleForJob(context);
      if (!mounted) return;
      if (vehicleId == null) {
        setState(() => _busy = false);
        return;
      }
      if (o.kind == 'ride') {
        await _bookings.acceptBooking(o.id, vehicleId: vehicleId);
      } else {
        await _deliveries.acceptRequest(o.id, vehicleId: vehicleId);
      }
    } on BookingException catch (e) {
      error = e.message;
    } on DeliveryException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Unable to accept the offer.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _current = null;
    });
    if (error == null) {
      HapticFeedback.mediumImpact();
      AppOverlay.success(
        'Accepted',
        'Find it in Job mode under Jobs → Active.',
      );
    } else {
      AppOverlay.error('Could not accept', error);
    }
    _showNext();
  }

  Future<void> _openInfo(AppNotification n) async {
    _dismiss();
    try {
      await _notifs.markAsRead(n.id);
    } catch (_) {}
    if (!mounted) return;
    await openNotificationTarget(context, n, widget.isDriver);
  }

  void _openNotifications() {
    _dismiss();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsPage(isDriver: widget.isDriver),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = _current;
    Widget banner = const SizedBox.shrink(key: ValueKey('none'));
    if (item != null) {
      final Widget card;
      if (item.offer != null) {
        card = _OfferCard(
          offer: item.offer!,
          busy: _busy,
          pending: _offers.length,
          seconds: _offerSeconds,
          onAccept: () => _accept(item.offer!),
          onIgnore: _dismiss,
        );
      } else if (item.summaryCount != null) {
        card = _InfoCard(
          icon: Icons.notifications_rounded,
          color: context.khidma.primary,
          title: '${item.summaryCount} new notifications',
          body: 'Tap to view notifications',
          seconds: _infoSeconds,
          onTap: _openNotifications,
          onClose: _dismiss,
        );
      } else {
        final n = item.info!;
        final style = _styleFor(n.referenceType);
        card = _InfoCard(
          icon: style.$1,
          color: style.$2,
          title: n.englishTitle,
          body: n.englishBody,
          seconds: _infoSeconds,
          onTap: () => _openInfo(n),
          onClose: _dismiss,
        );
      }
      banner = Dismissible(
        key: ValueKey(item.uid),
        direction: DismissDirection.up,
        onDismissed: (_) => _dismiss(),
        child: card,
      );
    }

    return DriverLocationBroadcaster(
      // Nearby dispatch needs a fresh location before the first job exists.
      // Keep this above the tabs so waiting on Jobs, Earnings or Profile does
      // not stop an online driver from receiving ride and delivery offers.
      enabled: widget.isDriver && _online,
      service: _status,
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, anim) => SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -1.2),
                    end: Offset.zero,
                  ).animate(anim),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: banner,
              ),
            ),
          ),
        ],
      ),
    );
  }

  (IconData, Color) _styleFor(String? type) {
    switch (type) {
      case 'transport_booking':
        return (Icons.local_taxi_rounded, kBlue);
      case 'carpool_ride':
        return (Icons.groups_rounded, kGreen);
      case 'delivery_request':
        return (Icons.delivery_dining_rounded, Colors.orange);
      case 'marketplace_like':
        return (Icons.favorite_rounded, Colors.red);
      case 'marketplace_listing':
        return (Icons.shopping_bag_rounded, context.khidma.primary);
      case 'circle_invitation':
        return (Icons.groups_rounded, kGreen);
      case 'chat':
        return (Icons.chat_bubble_rounded, kBlue);
      default:
        return (Icons.notifications_rounded, context.khidma.primary);
    }
  }
}

// ---------- Kad info (kecil) ----------
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.seconds,
    required this.onTap,
    required this.onClose,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? body;
  final int seconds;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: context.khidma.card,
        elevation: 10,
        shadowColor: Colors.black38,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 1, end: 0),
                duration: Duration(seconds: seconds),
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 3,
                  backgroundColor: const Color(0xFFE6EAE7),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: context.khidma.ink,
                            ),
                          ),
                          if (body != null && body!.isNotEmpty)
                            Text(
                              body!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.khidma.mutedInk,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Kad tawaran (Accept / Ignore) ----------
class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.busy,
    required this.pending,
    required this.seconds,
    required this.onAccept,
    required this.onIgnore,
  });

  final _Offer offer;
  final bool busy;
  final int pending;
  final int seconds;
  final VoidCallback onAccept;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final isRide = offer.kind == 'ride';
    final title = isRide ? 'New private ride request' : 'New delivery request';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: context.khidma.card,
        elevation: 12,
        shadowColor: Colors.black38,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: 0),
              duration: Duration(seconds: seconds),
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 4,
                backgroundColor: const Color(0xFFE6EAE7),
                valueColor: const AlwaysStoppedAnimation(Colors.orange),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isRide
                            ? Icons.notifications_active_rounded
                            : Icons.delivery_dining_rounded,
                        color: Colors.orange,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          pending > 0 ? '$title · +$pending lagi' : title,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: context.khidma.ink,
                          ),
                        ),
                      ),
                      Text(
                        'RM ${offer.fare.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: context.khidma.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (isRide && offer.riderId != null)
                    PersonChip(
                      userId: offer.riderId!,
                      subtitle: offer.subtitle,
                      radius: 18,
                    )
                  else if (offer.instructions != null)
                    Text(
                      offer.instructions!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 12),
                  RouteBlock(
                    pickup: offer.pickup,
                    destination: offer.destination,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: OutlinedButton(
                          onPressed: busy ? null : onIgnore,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                          ),
                          child: const Text('Ignore'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: FilledButton.icon(
                          onPressed: busy ? null : onAccept,
                          icon: busy
                              ? SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.khidma.card,
                                  ),
                                )
                              : const Icon(Icons.check_rounded),
                          label: Text(busy ? 'Accepting...' : 'ACCEPT'),
                          style: FilledButton.styleFrom(
                            backgroundColor: context.khidma.actionSurface,
                            minimumSize: const Size.fromHeight(46),
                            textStyle: const TextStyle(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
