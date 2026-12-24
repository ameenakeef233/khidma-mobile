import '../widgets/transport_popular_places.dart';
import 'transportpage.dart';
import '../widgets/campus_recent_places.dart';
import '../widgets/page_refresh.dart';
import '../widgets/home_destination_search.dart';
import '../widgets/home_marketplace_section.dart';
import 'explore_page.dart';
import 'community_page.dart';
import '../widgets/driver_work_panel.dart';
import '../widgets/driver_job_hint.dart';
import '../widgets/dashboard_earnings_snapshot.dart';
import '../services/campus_service.dart';
import '../widgets/campus_home_context.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../pages/add_listing_page.dart';
import '../pages/my_activity_page.dart';
import '../widgets/attention_badge.dart';
import '../widgets/home_active_dashboard.dart';
import '../widgets/khidma_design.dart';

// A failed refresh leaves the current identity intact until the next auth event.
Stream<AuthState> homeAuthEvents(Stream<AuthState> events) =>
    events.handleError(
      (Object _) {},
      test: (error) => error is AuthRetryableFetchException,
    );

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.onNavigateToTab,
    this.onOpenExplore,
    this.onOpenCommunity,
    this.onOpenJobs,
    this.onOpenEarnings,
    this.isDriverMode = false,
  });

  final ValueChanged<int>? onNavigateToTab;
  final VoidCallback? onOpenExplore;
  final VoidCallback? onOpenCommunity, onOpenJobs, onOpenEarnings;
  final bool isDriverMode;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _hasActiveTransport = false;
  int _role = 1;
  String? _avatarUrl;
  String? _sessionUserId;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _sessionUserId = Supabase.instance.client.auth.currentUser?.id;
    _authSubscription =
        homeAuthEvents(Supabase.instance.client.auth.onAuthStateChange).listen(
          (_) {
            final id = Supabase.instance.client.auth.currentUser?.id;
            if (id == _sessionUserId || !mounted) return;
            setState(() {
              _sessionUserId = id;
              _hasActiveTransport = false;
              _role = 1;
              _avatarUrl = null;
            });
            _load();
          },
          onError: (Object error) {
            debugPrint('Home auth stream error: ${error.runtimeType}');
          },
        );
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
      backgroundColor: context.khidma.background,
      body: PageRefresh(
        onRefresh: _load,
        child: SafeArea(
          child: ListView(
            padding: KhidmaLayout.pagePadding,
            children: [
              _Header(avatarUrl: _avatarUrl, onAvatar: () => _tab(4)),
              const SizedBox(height: KhidmaLayout.itemGap),

              if (_sessionUserId != null)
                HomeActiveDashboard(
                  key: ValueKey('$_sessionUserId-${widget.isDriverMode}'),
                  userId: _sessionUserId!,
                  isDriver: widget.isDriverMode,
                  showCustomer: !widget.isDriverMode,
                  onActiveTransportChanged: (active) {
                    if (mounted && _hasActiveTransport != active) {
                      setState(() => _hasActiveTransport = active);
                    }
                  },
                ),
              if (widget.isDriverMode) ...[
                DriverWorkPanel(
                  showEarnings: false,
                  onJobs: widget.onOpenJobs ?? () {},
                  onEarnings: widget.onOpenEarnings ?? () => _tab(4),
                ),
                const SizedBox(height: 16),
                const DriverAvailabilityCard(),
                const SizedBox(height: 24),
                DashboardEarningsSnapshot(
                  onOpen: widget.onOpenEarnings ?? () => _tab(4),
                ),
              ] else ...[
                if (_role == 2) ...[
                  DriverJobHint(onOpenJobs: widget.onOpenJobs ?? () {}),
                ],
                if (!_hasActiveTransport) ...[
                  const HomeDestinationSearch(),
                  const SizedBox(height: 20),
                ],
                _HomeServices(onSelect: _tab),
                if (CampusService.enabled && !_hasActiveTransport) ...[
                  const CampusRecentPlaces(compact: true),
                  TransportPopularPlaces(
                    onSelect: (place) => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => TransportPage(
                          initialDestination: place,
                          reviewOnReady: true,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: KhidmaLayout.itemGap),
                _QuickLink(
                  icon: Icons.receipt_long_outlined,
                  label: 'My Activity',
                  showPendingPayments: true,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const MyActivityPage()),
                  ),
                ),
              ],
              const SizedBox(height: KhidmaLayout.sectionGap),
              if (CampusService.enabled && !widget.isDriverMode) ...[
                HomeExploreSection(
                  onOpenExplore:
                      widget.onOpenExplore ??
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ExplorePage()),
                      ),
                  onOpenCommunity:
                      widget.onOpenCommunity ??
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CommunityPage(),
                        ),
                      ),
                ),
                const SizedBox(height: KhidmaLayout.sectionGap),
              ],
              if (!widget.isDriverMode) ...[
                HomeMarketplaceSection(onBrowseAll: () => _tab(2)),
                const SizedBox(height: KhidmaLayout.itemGap),
                KhidmaMenuCard(
                  child: ListTile(
                    leading: Icon(
                      Icons.sell_outlined,
                      color: context.khidma.accent,
                    ),
                    title: const Text(
                      'Give your pre-loved things a new home',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Create a listing for your campus community.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AddListingPage()),
                    ),
                  ),
                ),
                if (CampusService.enabled) ...[
                  const SizedBox(height: KhidmaLayout.itemGap),
                  const CampusHomeContext(),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Personal task shortcuts; service browsing lives in Explore.
class HomeActionPanel extends StatelessWidget {
  const HomeActionPanel({
    super.key,
    required this.onActivity,
    required this.onExplore,
    this.onDriverHub,
    this.onHelp,
  });
  final VoidCallback onActivity, onExplore;
  final VoidCallback? onDriverHub, onHelp;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KhidmaMenuCard(
        child: Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 10,
              ),
              leading: CircleAvatar(
                backgroundColor: context.khidma.softGreen,
                child: Icon(
                  Icons.receipt_long_outlined,
                  color: context.khidma.primary,
                ),
              ),
              title: const Text(
                'My Activity',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Track bookings, deliveries and purchases'),
              trailing: const Icon(Icons.arrow_forward_rounded, size: 20),
              onTap: onActivity,
            ),
            if (onDriverHub != null) ...[
              const Divider(indent: 18, endIndent: 18),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                leading: CircleAvatar(
                  backgroundColor: context.khidma.softGreen,
                  child: Icon(
                    Icons.work_outline_rounded,
                    color: context.khidma.primary,
                  ),
                ),
                title: const Text(
                  'Driver Hub',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Manage your rides and available jobs'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onDriverHub,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Planning something new?',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          TextButton.icon(
            onPressed: onExplore,
            label: const Text('Open Explore'),
            icon: const Icon(Icons.north_east_rounded, size: 17),
            iconAlignment: IconAlignment.end,
          ),
        ],
      ),
      if (onHelp != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onHelp,
            icon: const Icon(Icons.support_agent_rounded, size: 18),
            label: const Text('Booking help'),
          ),
        ),
    ],
  );
}

// ---------- Header ----------
class _Header extends StatelessWidget {
  const _Header({required this.avatarUrl, required this.onAvatar});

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
              color: context.khidma.ink,
              letterSpacing: -1,
            ),
          ),
        ),
        _circle(
          onTap: onAvatar,
          child: avatarUrl != null
              ? Image.network(
                  avatarUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.person),
                )
              : Icon(Icons.person, color: context.khidma.ink),
        ),
      ],
    );
  }
}

class _HomeServices extends StatelessWidget {
  const _HomeServices({required this.onSelect});
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 700 ? 4 : 2;
      final width =
          (constraints.maxWidth - (columns - 1) * KhidmaLayout.itemGap) /
          columns;
      return Wrap(
        spacing: KhidmaLayout.itemGap,
        runSpacing: KhidmaLayout.itemGap,
        children: [
          for (final item in const [
            (
              Icons.directions_car_outlined,
              'Private Ride',
              1,
              'A ride just for you',
            ),
            (Icons.groups_outlined, 'Carpool', 5, 'Share the journey'),
            (
              Icons.delivery_dining_outlined,
              'Delivery',
              3,
              'Food, parcels & more',
            ),
            (
              Icons.storefront_outlined,
              'Marketplace',
              2,
              'Buy & sell on campus',
            ),
          ])
            SizedBox(
              width: width,
              child: Material(
                color: context.khidma.card,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelect(item.$3),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: context.khidma.softGreen,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            item.$1,
                            color: context.khidma.accent,
                            size: 26,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          item.$2,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.$4,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: context.khidma.mutedInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.label,
    required this.onTap,
    this.showPendingPayments = false,
  });

  final bool showPendingPayments;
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
          color: context.khidma.softGreen,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            if (showPendingPayments)
              PendingPaymentsBuilder(
                builder: (_, pending) => AttentionBadge(
                  count: pending.total,
                  child: Icon(icon, size: 20, color: context.khidma.primary),
                ),
              )
            else
              Icon(icon, size: 20, color: context.khidma.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: context.khidma.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
