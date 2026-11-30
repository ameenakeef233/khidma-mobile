import 'dart:async';

import 'package:flutter/material.dart';

import '../main.dart';
import '../models/notification.dart';
import '../pages/delivery_page.dart';
import '../pages/homepage.dart';
import '../pages/marketplacepage.dart';
import '../pages/notifications_page.dart';
import '../pages/profilepage.dart';
import '../pages/transportpage.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../widgets/app_banner_host.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/khidma_design.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  final _authService = AuthService();
  final _notificationService = NotificationService();
  int _selectedIndex = 0;
  bool _isDriver = false;
  bool _roleLoaded = false;

  StreamSubscription<List<AppNotification>>? _activitySub;
  Set<String> _knownIds = {};
  bool _isFirstEmission = true;

  @override
  void initState() {
    super.initState();
    _loadRole();
    // #region agent log
    khidmaAgentLog(
      location: 'main_navigation.dart:initState',
      message: 'main_navigation_created_indexed_stack',
      hypothesisId: 'H2',
      data: const {'eagerTransportPage': true, 'selectedIndex': 0},
    );
    // #endregion
    // _subscribeToActivity();
  }

  Future<void> _loadRole() async {
    final role = await _authService.getCurrentUserRole();
    if (mounted) {
      setState(() {
        _isDriver = role == 2;
        _roleLoaded = true;
      });
    }
  }

  void _subscribeToActivity() {
    _activitySub = _notificationService.watchNotifications().listen((items) {
      final currentIds = items.map((n) => n.id).toSet();
      if (!_isFirstEmission) {
        final newIds = currentIds.difference(_knownIds);
        if (newIds.isNotEmpty && mounted) {
          final newest = items.firstWhere(
            (n) => newIds.contains(n.id),
            orElse: () => items.first,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(newest.title),
              action: SnackBarAction(
                label: 'Lihat',
                onPressed: _openNotifications,
              ),
            ),
          );
        }
      }
      _knownIds = currentIds;
      _isFirstEmission = false;
    }, onError: (Object error) {
      // Activity snackbars are best-effort and must not surface a raw
      // realtime channel error to the application zone.
    });
  }

  void _openNotifications() {
    if (!mounted) return;
    _notificationService.markAllAsRead();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NotificationsPage(isDriver: _isDriver)),
    );
  }

  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
  }

  // 0 Home, 1 E-Hailing, 2 Marketplace, 3 Delivery, 4 Profile
  List<Widget> get _pages {
    return [
      HomePage(onNavigateToTab: _selectTab),
      const TransportPage(),
      const MarketplacePage(),
      const DeliveryPage(),
      const ProfilePage(),
    ];
  }

  List<FloatingNavItem> get _navItems => const [
    FloatingNavItem(
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
      label: 'Home',
    ),
    FloatingNavItem(
      icon: Icons.directions_car_outlined,
      selectedIcon: Icons.directions_car,
      label: 'Ride',
    ),
    FloatingNavItem(
      icon: Icons.storefront_outlined,
      selectedIcon: Icons.storefront,
      label: 'Market',
    ),
    FloatingNavItem(
      icon: Icons.delivery_dining_outlined,
      selectedIcon: Icons.delivery_dining,
      label: 'Delivery',
    ),
    FloatingNavItem(
      icon: Icons.person_outline,
      selectedIcon: Icons.person,
      label: 'Profile',
    ),
  ];

  @override
  void dispose() {
    _activitySub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_roleLoaded) {
      final safeIndex = _selectedIndex >= _pages.length ? 0 : _selectedIndex;
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final safeIndex = _selectedIndex >= _pages.length ? 0 : _selectedIndex;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final fadeHeight = 130 + bottomInset;
    return Scaffold(
      body: Stack(
        children: [
          AppBannerHost(
            isDriver: _isDriver,
            child: IndexedStack(index: safeIndex, children: _pages),
          ),
          if (safeIndex != 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: fadeHeight,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        KhidmaColors.background.withValues(alpha: 0),
                        KhidmaColors.background.withValues(alpha: 0.85),
                        KhidmaColors.background,
                      ],
                      stops: const [0, 0.6, 1],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 18,
            right: 18,
            bottom: bottomInset > 0 ? bottomInset - 8 : 14,
            child: FloatingNavBar(
              items: _navItems,
              selectedIndex: safeIndex,
              onSelected: _selectTab,
            ),
          ),
        ],
      ),
    );
  }
}
