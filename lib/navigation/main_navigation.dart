import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../pages/community_page.dart';
import '../pages/delivery_page.dart';
import '../pages/driver_jobs_page.dart';
import '../pages/explore_page.dart';
import '../pages/homepage.dart';
import '../pages/marketplacepage.dart';
import '../pages/profilepage.dart';
import '../pages/transportpage.dart';
import '../pages/transport_hub_page.dart';
import '../pages/carpool_page.dart';
import '../pages/earnings_detail_page.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_banner_host.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/khidma_design.dart';
import '../widgets/attention_badge.dart';
import '../services/campus_service.dart';
import '../services/navigation_attention_service.dart';

enum MainTab { home, transport, marketplace, community, profile }

enum DriverTab { dashboard, jobs, earnings, community, profile }

/// Community and Profile share their positions across both personalities.
class MainNavigationBar extends StatelessWidget {
  const MainNavigationBar({
    super.key,
    required this.isDriver,
    required this.selectedIndex,
    required this.onSelected,
    this.onProfileLongPress,
    this.attentionStream,
  });
  final bool isDriver;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback? onProfileLongPress;
  final Stream<NavigationAttention>? attentionStream;

  @override
  Widget build(BuildContext context) => NavigationAttentionBuilder(
    stream: attentionStream,
    enabled: CampusService.enabled,
    builder: _bar,
  );

  Widget _bar(BuildContext context, NavigationAttention attention) {
    Widget pending(int tab, Widget icon) => Badge(
      isLabelVisible: attention.at(tab, driver: isDriver) > 0,
      backgroundColor: Colors.red.shade700,
      child: icon,
    );
    final account = AccountModeScope.maybeOf(context);
    final holdProfile =
        onProfileLongPress ??
        (account?.service.canDrive == true && !account!.service.switching
            ? () => account.open(
                onProfile: () => onSelected(MainTab.profile.index),
              )
            : null);
    return NavigationBar(
      height: 68,
      backgroundColor: context.khidma.card,
      indicatorColor: context.khidma.softGreen,
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? context.khidma.primary
              : context.khidma.mutedInk,
          fontWeight: FontWeight.w600,
          fontSize: 10,
        ),
      ),
      destinations: [
        NavigationDestination(
          icon: pending(
            0,
            Icon(
              isDriver ? Icons.space_dashboard_outlined : Icons.home_outlined,
            ),
          ),
          selectedIcon: pending(
            0,
            Icon(isDriver ? Icons.space_dashboard : Icons.home),
          ),
          label: isDriver ? 'Dashboard' : 'Home',
        ),
        NavigationDestination(
          icon: pending(
            1,
            Icon(isDriver ? Icons.work_outline : Icons.route_outlined),
          ),
          selectedIcon: pending(1, Icon(isDriver ? Icons.work : Icons.route)),
          label: isDriver ? 'Jobs' : 'Transport',
        ),
        NavigationDestination(
          icon: pending(
            2,
            Icon(
              isDriver
                  ? Icons.account_balance_wallet_outlined
                  : Icons.shopping_bag_outlined,
            ),
          ),
          selectedIcon: pending(
            2,
            Icon(isDriver ? Icons.account_balance_wallet : Icons.shopping_bag),
          ),
          label: isDriver ? 'Earnings' : 'Marketplace',
        ),
        NavigationDestination(
          icon: pending(3, const Icon(Icons.groups_outlined)),
          selectedIcon: pending(3, const Icon(Icons.groups)),
          label: 'Community',
        ),
        NavigationDestination(
          key: const ValueKey('profile-navigation'),
          icon: pending(
            4,
            _ProfileNavigationIcon(selected: false, onLongPress: holdProfile),
          ),
          selectedIcon: pending(
            4,
            _ProfileNavigationIcon(selected: true, onLongPress: holdProfile),
          ),
          label: 'Profile',
        ),
      ],
    );
  }
}

class _ProfileNavigationIcon extends StatelessWidget {
  const _ProfileNavigationIcon({required this.selected, this.onLongPress});
  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Semantics(
    hint: onLongPress == null ? null : 'Hold to choose Normal or Job mode',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onLongPress!();
            },
      child: SizedBox(
        width: 52,
        height: 36,
        child: Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(selected ? Icons.person : Icons.person_outline),
              if (onLongPress != null)
                Positioned(
                  right: -8,
                  bottom: -3,
                  child: Container(
                    padding: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      color: context.khidma.card,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      size: 12,
                      color: context.khidma.accent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key, this.modeService});
  final AppModeService? modeService;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  late final _mode = widget.modeService ?? AppModeService.instance;
  String? _roleError;
  int _selectedIndex = MainTab.home.index;
  final Set<int> _visited = {MainTab.home.index};
  bool _isDriver = false;
  bool _roleLoaded = false;

  @override
  void initState() {
    super.initState();
    _mode.addListener(_modeChanged);
    _loadRole();
  }

  void _modeChanged() {
    if (!mounted || !_mode.ready) return;
    final driver = _mode.isDriverMode;
    if (_isDriver == driver && _roleLoaded) return;
    setState(() {
      _isDriver = driver;
      _roleLoaded = true;
      _selectedIndex = MainTab.home.index;
      _visited
        ..clear()
        ..add(MainTab.home.index);
    });
  }

  Future<void> _loadRole() async {
    if (mounted) setState(() => _roleError = null);
    try {
      await _mode.load();
      _modeChanged();
    } catch (_) {
      if (mounted) setState(() => _roleError = 'Unable to load your account.');
    }
  }

  void _selectIndex(int index) => setState(() {
    _selectedIndex = index;
    _visited.add(index);
  });

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  // Home's existing service shortcut IDs are independent of bottom-tab positions.
  void _openHomeService(int service) {
    switch (service) {
      case 1:
        _open(const TransportPage());
      case 2:
        if (!_isDriver) _selectIndex(MainTab.marketplace.index);
      case 3:
        _open(const DeliveryPage());
      case 4:
        _selectIndex(MainTab.profile.index);
      case 5:
        _open(const CarpoolPage());
    }
  }

  Future<void> _openJobs() async {
    try {
      if (!_mode.isDriverMode) await _mode.switchTo(AppMode.driver);
      if (mounted) _selectIndex(DriverTab.jobs.index);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open Job mode. Try again.')),
        );
      }
    }
  }

  List<Widget> get _pages => [
    HomePage(
      key: ValueKey(_isDriver),
      isDriverMode: _isDriver,
      onOpenExplore: () => _open(const ExplorePage()),
      onOpenCommunity: () => _selectIndex(MainTab.community.index),
      onOpenJobs: _openJobs,
      onOpenEarnings: () => _selectIndex(DriverTab.earnings.index),
      onNavigateToTab: _openHomeService,
    ),
    if (_isDriver)
      DriverJobsPage(
        asWorkHome: true,
        trackLocation: false,
        modeService: _mode,
        onOpenProfile: () => _selectIndex(DriverTab.earnings.index),
      )
    else
      const TransportHubPage(),
    if (_isDriver)
      EarningsDetailPage(
        onOpenProfile: () => _selectIndex(DriverTab.profile.index),
      )
    else
      const MarketplacePage(),
    const CommunityPage(),
    const ProfilePage(),
  ];

  @override
  void dispose() {
    _mode.removeListener(_modeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_roleError != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_roleError!),
              TextButton(onPressed: _loadRole, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (!_roleLoaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final pages = _pages;
    return Scaffold(
      bottomNavigationBar: MainNavigationBar(
        isDriver: _isDriver,
        selectedIndex: _selectedIndex,
        onSelected: _selectIndex,
      ),
      body: AppBannerHost(
        key: ValueKey(_isDriver),
        isDriver: _isDriver,
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            for (var i = 0; i < pages.length; i++)
              _visited.contains(i)
                  ? TickerMode(enabled: i == _selectedIndex, child: pages[i])
                  : const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}
