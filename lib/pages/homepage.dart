import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/marketplace_listing.dart';
import '../models/notification.dart';
import '../pages/add_listing_page.dart';
import '../pages/chatbot_page.dart';
import '../pages/listing_detail_page.dart';
import '../pages/my_activity_page.dart';
import '../pages/notifications_page.dart';
import '../services/marketplace_service.dart';
import '../services/notification_service.dart';
import '../widgets/home_active_dashboard.dart';
import '../widgets/high_traffic_destinations_section.dart';
import '../widgets/khidma_design.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.onNavigateToTab});

  final ValueChanged<int>? onNavigateToTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _role = 1;
  String? _avatarUrl;
  String? _sessionUserId;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _sessionUserId = Supabase.instance.client.auth.currentUser?.id;
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      _,
    ) {
      final id = Supabase.instance.client.auth.currentUser?.id;
      if (id == _sessionUserId || !mounted) return;
      setState(() {
        _sessionUserId = id;
        _role = 1;
        _avatarUrl = null;
      });
      _load();
    });
    _load();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final id = Supabase.instance.client.auth.currentUser?.id;
    if (id == null) return;
    try {
      final r = await Supabase.instance.client
          .from('profiles')
          .select('role, avatar_url')
          .eq('id', id)
          .single();
      if (!mounted || Supabase.instance.client.auth.currentUser?.id != id)
        return;
      setState(() {
        _role = r['role'] as int? ?? 1;
        _avatarUrl = r['avatar_url'] as String?;
      });
    } catch (_) {}
  }

  void _tab(int i) => widget.onNavigateToTab?.call(i);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KhidmaColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            _Header(
              role: _role,
              avatarUrl: _avatarUrl,
              onAvatar: () => _tab(4),
            ),
            const SizedBox(height: 18),
            _SearchPill(onTap: () => _tab(2)),
            const SizedBox(height: 18),
            if (_sessionUserId != null)
              HomeActiveDashboard(
                key: ValueKey(_sessionUserId),
                userId: _sessionUserId!,
                isDriver: _role == 2,
              ),
            _Hero(onTap: () => _tab(1)),
            const SizedBox(height: 20),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.98,
              children: [
                _ServiceCard(
                  title: 'Ride',
                  image: 'assets/images/svc_ride.png',
                  icon: Icons.directions_car_filled_rounded,
                  onTap: () => _tab(1),
                ),
                _ServiceCard(
                  title: 'Carpool',
                  image: 'assets/images/svc_carpool.png',
                  icon: Icons.groups_rounded,
                  onTap: () => _tab(1),
                ),
                _ServiceCard(
                  title: 'Delivery',
                  image: 'assets/images/svc_delivery.png',
                  icon: Icons.delivery_dining_rounded,
                  onTap: () => _tab(3),
                ),
                _ServiceCard(
                  title: 'Marketplace',
                  image: 'assets/images/svc_market.png',
                  icon: Icons.storefront_rounded,
                  onTap: () => _tab(2),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _QuickLink(
                    icon: Icons.receipt_long_outlined,
                    label: 'My Activity',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MyActivityPage()),
                    ),
                  ),
                ),
                if (_role != 3) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickLink(
                      icon: Icons.support_agent_rounded,
                      label: 'Help & Support',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatBotPage(isDriver: _role == 2),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 28),
            const HighTrafficDestinationsSection(),
            const SizedBox(height: 28),
            _OurPicks(onBrowseAll: () => _tab(2)),
            const SizedBox(height: 24),
            _SellPromo(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddListingPage()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Gambar dengan fallback ----------
class _Img extends StatelessWidget {
  const _Img(this.path, {this.icon = Icons.image_outlined});
  final String path;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      path,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        color: KhidmaColors.softGreen,
        child: Center(
          child: Icon(icon, color: KhidmaColors.mutedInk, size: 32),
        ),
      ),
    );
  }
}

// ---------- Header ----------
class _Header extends StatelessWidget {
  const _Header({
    required this.role,
    required this.avatarUrl,
    required this.onAvatar,
  });

  final int role;
  final String? avatarUrl;
  final VoidCallback onAvatar;

  Widget _circle({required Widget child, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: KhidmaLayout.cardShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Khidma',
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
              fontWeight: FontWeight.w900,
              color: KhidmaColors.ink,
              letterSpacing: -1,
            ),
          ),
        ),
        StreamBuilder<List<AppNotification>>(
          stream: NotificationService().watchNotifications(),
          builder: (context, snap) {
            final count = snap.data?.where((n) => !n.isRead).length ?? 0;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                _circle(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => NotificationsPage(isDriver: role == 2),
                    ),
                  ),
                  child: const Icon(
                    Icons.notifications_none_rounded,
                    color: KhidmaColors.ink,
                  ),
                ),
                if (count > 0)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      decoration: const BoxDecoration(
                        color: KhidmaColors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        count > 9 ? '9+' : '$count',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(width: 10),
        _circle(
          onTap: onAvatar,
          child: avatarUrl != null
              ? Image.network(
                  avatarUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.person),
                )
              : const Icon(Icons.person, color: KhidmaColors.ink),
        ),
      ],
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: KhidmaLayout.cardShadow,
        ),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, color: KhidmaColors.mutedInk),
            const SizedBox(width: 10),
            Text(
              'Search items, sellers...',
              style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Hero ----------
class _Hero extends StatelessWidget {
  const _Hero({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const _Img(
                'assets/images/home_hero.jpg',
                icon: Icons.directions_car_filled_rounded,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      KhidmaColors.primary.withValues(alpha: 0.85),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 18,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        'Around campus,\nanytime.',
                        style: GoogleFonts.playfairDisplay(
                          color: Colors.white,
                          fontSize: 26,
                          height: 1.1,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Book a ride',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: KhidmaColors.ink,
                        ),
                      ),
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

// ---------- Servis (macam reference cream) ----------
class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.title,
    required this.image,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String image;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: KhidmaLayout.cardShadow,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: const BoxDecoration(shape: BoxShape.circle),
              clipBehavior: Clip.antiAlias,
              child: _Img(image, icon: icon),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 17,
                color: KhidmaColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
        decoration: BoxDecoration(
          color: KhidmaColors.softGreen,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: KhidmaColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: KhidmaColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Our Picks (macam reference marketplace) ----------
class _OurPicks extends StatelessWidget {
  const _OurPicks({required this.onBrowseAll});
  final VoidCallback onBrowseAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Our Picks',
          style: GoogleFonts.playfairDisplay(
            fontSize: 30,
            fontWeight: FontWeight.w600,
            color: KhidmaColors.ink,
          ),
        ),
        const SizedBox(height: 14),
        StreamBuilder<List<MarketplaceListing>>(
          stream: MarketplaceService().watchListings(),
          builder: (context, snap) {
            if (!snap.hasData) {
              return const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final items = snap.data!
                .where((l) => l.status == 'available')
                .take(8)
                .toList();
            if (items.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'No listings yet. Be the first to sell something.',
                  style: TextStyle(color: KhidmaColors.mutedInk),
                ),
              );
            }
            return SizedBox(
              height: 340,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => _PickCard(
                  listing: items[i],
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ListingDetailPage(listing: items[i]),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: onBrowseAll,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: const StadiumBorder(),
              side: const BorderSide(color: KhidmaColors.ink, width: 1.2),
              foregroundColor: KhidmaColors.ink,
              textStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            child: const Text('Browse all'),
          ),
        ),
      ],
    );
  }
}

class _PickCard extends StatelessWidget {
  const _PickCard({required this.listing, required this.onTap});
  final MarketplaceListing listing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 220,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: KhidmaLayout.cardShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 180,
              width: double.infinity,
              child: listing.imageUrl != null
                  ? Image.network(
                      listing.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: KhidmaColors.softGreen,
                        child: const Icon(Icons.image_not_supported_outlined),
                      ),
                    )
                  : Container(
                      color: KhidmaColors.softGreen,
                      child: const Icon(
                        Icons.shopping_bag_outlined,
                        size: 36,
                        color: KhidmaColors.mutedInk,
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: KhidmaColors.softGreen,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'OUR PICK',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                        color: KhidmaColors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    listing.name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: KhidmaColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    listing.description ?? ' ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: KhidmaColors.mutedInk,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'RM ${listing.price.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: KhidmaColors.ink,
                    ),
                  ),
                  if (listing.location != null &&
                      listing.location!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: KhidmaColors.mutedInk,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            listing.location!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: KhidmaColors.mutedInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Banner coklat ----------
class _SellPromo extends StatelessWidget {
  const _SellPromo({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 140,
        decoration: BoxDecoration(
          color: KhidmaColors.primary,
          borderRadius: BorderRadius.circular(24),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            SizedBox(
              width: 120,
              height: double.infinity,
              child: const _Img(
                'assets/images/home_promo.jpg',
                icon: Icons.sell_outlined,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Got something\nto sell?',
                      style: GoogleFonts.playfairDisplay(
                        color: Colors.white,
                        fontSize: 22,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Row(
                      children: [
                        Text(
                          'Start selling',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
