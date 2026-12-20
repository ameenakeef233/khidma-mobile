import '../services/theme_service.dart';
import '../widgets/page_refresh.dart';
import '../widgets/attention_badge.dart';
import '../widgets/app_mode_host.dart';
import '../services/app_mode_service.dart';
import '../widgets/driver_work_panel.dart';
import '../services/campus_service.dart';
import 'campus_private_share_page.dart';
import 'campus_resource_page.dart';
import '../models/shared_resource.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../services/earnings_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/service_state.dart';
import '../widgets/campus_ui.dart';
import '../services/social_service.dart';
import 'social_page.dart';
import 'edit_profile_dialog.dart';

import 'dart:async';

import 'wishlist_page.dart';
import '../widgets/app_overlay.dart';
import 'loginpage.dart';
import 'register_driver_page.dart';
import 'my_listings_page.dart';
import 'driver_jobs_page.dart';
import 'notifications_page.dart';
import '../models/notification.dart';
import '../services/notification_service.dart';

import 'dart:io';

import 'package:image_picker/image_picker.dart';

import 'earnings_detail_page.dart';
import 'my_activity_page.dart';
import 'chatbot_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.socialService, this.profileService});
  final ProfileService? profileService;
  final SocialService? socialService;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> with WidgetsBindingObserver {
  final _authService = AuthService();
  late final _profileService = widget.profileService ?? ProfileService();
  late final _social = widget.socialService ?? SocialService();
  StreamSubscription<AuthState>? _authChanges;
  String? _pendingEmail;
  final _earningsService = EarningsService();

  String _name = '';
  String _email = '';
  String? _avatarUrl;
  int _role = 1;
  bool _isLoading = true;
  bool _profileFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authChanges = Supabase.instance.client.auth.onAuthStateChange.listen((
      event,
    ) {
      final user = event.session?.user;
      if (mounted && user != null)
        setState(() {
          _email = user.email ?? _email;
          _pendingEmail = user.newEmail?.isNotEmpty == true
              ? user.newEmail
              : null;
        });
    });
    _loadProfile();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshEmail();
  }

  Future<void> _refreshEmail() async {
    try {
      final user = (await Supabase.instance.client.auth.getUser()).user;
      if (mounted && user != null)
        setState(() {
          _email = user.email ?? _email;
          _pendingEmail = user.newEmail?.isNotEmpty == true
              ? user.newEmail
              : null;
        });
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authChanges?.cancel();
    super.dispose();
  }

  Future<void> _loadProfile({bool refreshing = false}) async {
    if (mounted)
      setState(() {
        _isLoading = !refreshing;
        _profileFailed = false;
      });
    final userId = Supabase.instance.client.auth.currentUser?.id;
    try {
      if (userId == null) throw StateError('No session');
      final profile = await _profileService.getProfile(userId);
      if (profile == null) throw StateError('Profile unavailable');
      await AppModeService.instance.load();
      final role = AppModeService.instance.role;
      final row = await Supabase.instance.client
          .from('profiles')
          .select('avatar_url')
          .eq('id', userId)
          .single();
      if (mounted) {
        setState(() => _avatarUrl = row['avatar_url'] as String?);
      }
      if (!mounted) return;
      setState(() {
        _name = profile.name;
        _email = profile.email;
        _pendingEmail = Supabase.instance.client.auth.currentUser?.newEmail;
        _role = role;
      });
    } catch (_) {
      if (mounted) setState(() => _profileFailed = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _uploadAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (picked == null) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final file = File(picked.path);
      final ext = picked.path.split('.').last;
      final path = '$userId/avatar.$ext';
      await Supabase.instance.client.storage
          .from('avatars')
          .upload(path, file, fileOptions: const FileOptions(upsert: true));
      final publicUrl = Supabase.instance.client.storage
          .from('avatars')
          .getPublicUrl(path);
      await Supabase.instance.client
          .from('profiles')
          .update({'avatar_url': publicUrl})
          .eq('id', userId);
      if (mounted) setState(() => _avatarUrl = publicUrl);
    } catch (error) {
      if (mounted)
        AppOverlay.error(
          'Failed to upload profile photo',
          'Check your connection and try again.',
        );
    }
  }

  bool get _driverMode =>
      _role == 2 && AppModeService.currentMode == AppMode.driver;

  String get _roleLabel {
    switch (_role) {
      case 2:
        return _driverMode ? 'Driver mode' : 'Student · Driver approved';
      case 3:
        return 'Admin';
      default:
        return 'Student';
    }
  }

  Future<void> _editProfile() async {
    final result = await showDialog<ProfileUpdate>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditProfileDialog(
        name: _name,
        email: _pendingEmail ?? _email,
        service: _profileService,
      ),
    );
    if (result != null && mounted)
      setState(() {
        _name = result.name;
        _email = result.email;
        _pendingEmail = result.pendingEmail;
      });
  }

  Future<void> _registerAsDriver() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const RegisterDriverPage()),
    );
    if (result == true) {
      await _loadProfile();
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Account'),
        content: const Text(
          'Delete your account permanently? All data will be lost. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _authService.deleteAccount();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      }
    } on AuthServiceException catch (error) {
      if (mounted) AppOverlay.error('Failed to delete account', error.message);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await Supabase.instance.client.auth.signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_profileFailed) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Profile'),
          actions: const [ThemeToggleButton()],
        ),
        body: PageRefresh(
          onRefresh: () => _loadProfile(refreshing: true),
          child: ServiceState(
            icon: Icons.person_outline,
            title: 'Unable to load your profile',
            message: 'Check your connection and try again.',
            actionLabel: 'Try again',
            onAction: _loadProfile,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('My profile'),
        actions: const [ThemeToggleButton(), SizedBox(width: 8)],
      ),
      body: ListTileTheme.merge(
        textColor: context.khidma.ink,
        iconColor: context.khidma.primary,
        titleTextStyle: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(color: context.khidma.ink),
        subtitleTextStyle: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: context.khidma.mutedInk),
        child: PageRefresh(
          onRefresh: () async {
            await _loadProfile(refreshing: true);
            await _refreshEmail();
          },
          child: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: KhidmaLayout.pagePadding,
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      const SizedBox(height: KhidmaLayout.itemGap),
                      ProfileIdentityCard(
                        name: _name,
                        email: _email,
                        roleLabel: _roleLabel,
                        avatarUrl: _avatarUrl,
                        onTapAvatar: _uploadAvatar,
                        onEdit: _editProfile,
                        pendingEmail: _pendingEmail,
                        userId: Supabase.instance.client.auth.currentUser?.id,
                        social:
                            (CampusService.enabled ||
                                widget.socialService != null)
                            ? _social
                            : null,
                      ),
                      const SizedBox(height: 16),
                      const AccountModeCard(),
                      if (_driverMode) ...[
                        const SizedBox(height: 24),
                        const DriverAvailabilityCard(),
                        const SizedBox(height: 24),
                        const _SectionTitle('Earnings'),
                        const SizedBox(height: KhidmaLayout.itemGap),
                        _DriverEarningsCard(earningsService: _earningsService),
                      ],
                      if (CampusService.enabled ||
                          widget.socialService != null) ...[
                        const SizedBox(height: KhidmaLayout.sectionGap),
                        const _SectionTitle('Community'),
                        const SizedBox(height: KhidmaLayout.itemGap),
                        CampusGroup(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.rate_review_outlined),
                              title: const Text('Reviews & feedback'),
                              subtitle: const Text(
                                'Rate completed rides, deliveries and purchases',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => SocialPage(
                                    service: _social,
                                    initialReviews: true,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 24),
                      const _SectionTitle('Activity'),
                      const SizedBox(height: KhidmaLayout.itemGap),
                      CampusGroup(
                        children: [
                          Column(
                            children: [
                              if (_role != 3) ...[
                                ListTile(
                                  leading: Icon(
                                    Icons.support_agent_rounded,
                                    color: context.khidma.primary,
                                  ),
                                  title: const Text('Help & Support'),
                                  subtitle: const Text('Ask the assistant'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ChatBotPage(isDriver: _driverMode),
                                    ),
                                  ),
                                ),
                                const Divider(height: 1),
                              ],
                              ListTile(
                                leading: PendingPaymentsBuilder(
                                  builder: (context, pending) => AttentionBadge(
                                    count: pending.total,
                                    child: Icon(
                                      Icons.receipt_long_outlined,
                                      color: context.khidma.primary,
                                    ),
                                  ),
                                ),
                                title: const Text('My Activity'),
                                subtitle: const Text(
                                  'Activity and purchases on this account',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const MyActivityPage(),
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              ListTile(
                                leading: Icon(
                                  Icons.notifications_outlined,
                                  color: context.khidma.primary,
                                ),
                                title: const Text('Notifications'),
                                subtitle: const Text(
                                  'Booking updates and campus alerts',
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    RefreshStreamBuilder<List<AppNotification>>(
                                      createStream: NotificationService()
                                          .watchNotifications,
                                      builder: (context, snapshot) {
                                        final count =
                                            snapshot.data
                                                ?.where((n) => !n.isRead)
                                                .length ??
                                            0;
                                        if (count == 0)
                                          return const SizedBox.shrink();
                                        return Container(
                                          margin: const EdgeInsets.only(
                                            right: 6,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.red,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Text(
                                            count > 9 ? '9+' : '$count',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    const Icon(Icons.chevron_right),
                                  ],
                                ),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => NotificationsPage(
                                        isDriver: _driverMode,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              if (_driverMode) ...[
                                const Divider(height: 1),
                                ListTile(
                                  leading: Icon(
                                    Icons.work_outline,
                                    color: context.khidma.primary,
                                  ),
                                  title: const Text('Driver Hub'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const DriverJobsPage(),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      if (!_driverMode) ...[
                        const _SectionTitle('Marketplace'),
                        const SizedBox(height: KhidmaLayout.itemGap),
                        CampusGroup(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.storefront_outlined),
                              title: const Text('My Listings'),
                              subtitle: const Text(
                                'Items for sale and incoming orders',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => const MyListingsPage(),
                                ),
                              ),
                            ),
                            ListTile(
                              leading: const Icon(Icons.receipt_long_outlined),
                              title: const Text('My Purchases'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const MarketplacePurchasesPage(),
                                ),
                              ),
                            ),
                            ListTile(
                              leading: const Icon(
                                Icons.favorite_border_rounded,
                              ),
                              title: const Text('Wishlist'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => const WishlistPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                      ],
                      const _SectionTitle('Account'),
                      const SizedBox(height: KhidmaLayout.itemGap),
                      _AccountMenu(
                        onLogout: _logout,
                        isDriverEligible: _role == 1,
                        onRegisterAsDriver: _registerAsDriver,
                        onDeleteAccount: _deleteAccount,
                      ),
                      const SizedBox(height: 32),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: context.khidma.ink,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class ProfileIdentityCard extends StatelessWidget {
  const ProfileIdentityCard({
    super.key,
    required this.name,
    required this.email,
    required this.roleLabel,
    required this.avatarUrl,
    required this.onTapAvatar,
    required this.onEdit,
    this.pendingEmail,
    this.userId,
    this.social,
  });
  final String name, email, roleLabel;
  final String? avatarUrl, pendingEmail, userId;
  final VoidCallback onTapAvatar, onEdit;
  final SocialService? social;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    textStyle: Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: context.khidma.ink),
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                button: true,
                label: 'Change profile photo',
                child: GestureDetector(
                  onTap: onTapAvatar,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: context.khidma.softGreen,
                        backgroundImage: avatarUrl?.isNotEmpty == true
                            ? NetworkImage(avatarUrl!)
                            : null,
                        onBackgroundImageError: avatarUrl?.isNotEmpty == true
                            ? (_, _) {}
                            : null,
                        child: avatarUrl?.isNotEmpty != true
                            ? Icon(
                                Icons.person_outline,
                                size: 32,
                                color: context.khidma.primary,
                              )
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: context.khidma.actionSurface,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.camera_alt_outlined,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        color: context.khidma.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      email,
                      style: campusCaption.copyWith(
                        fontSize: 12,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      roleLabel,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit profile',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            ],
          ),
          if (pendingEmail?.isNotEmpty == true) ...[
            const SizedBox(height: 14),
            Text(
              'Confirm $pendingEmail using the verification email.',
              style: campusCaption.copyWith(
                fontSize: 12,
                color: context.khidma.mutedInk,
              ),
            ),
          ],
          if (social != null && userId != null) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            CampusFeed<Map<String, dynamic>?>(
              service: social!.updates,
              load: () => social!.profile(userId!),
              builder: (context, data) {
                if (data == null) return const SizedBox.shrink();
                return Row(
                  children: [
                    Expanded(
                      child: _ProfileCount(
                        value: '${data['followers']}',
                        label: 'Followers',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => SocialPeoplePage(
                              service: social,
                              scope: 'followers',
                              owner: userId,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _ProfileCount(
                        value: '${data['following']}',
                        label: 'Following',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => SocialPeoplePage(
                              service: social,
                              scope: 'following',
                              owner: userId,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    ),
  );
}

class _ProfileCount extends StatelessWidget {
  const _ProfileCount({
    required this.value,
    required this.label,
    required this.onTap,
  });
  final String value, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: context.khidma.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: campusCaption.copyWith(
              fontSize: 12,
              color: context.khidma.mutedInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _DriverEarningsCard extends StatefulWidget {
  const _DriverEarningsCard({required this.earningsService});
  final EarningsService earningsService;
  @override
  State<_DriverEarningsCard> createState() => _DriverEarningsCardState();
}

class _DriverEarningsCardState extends State<_DriverEarningsCard> {
  int _generation = 0;
  Future<void> _open() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const EarningsDetailPage()),
    );
    if (mounted)
      setState(() {
        _generation++;
      });
  }

  @override
  Widget build(BuildContext context) => RefreshStreamBuilder(
    streamKey: _generation,
    createStream: () => widget.earningsService.getDashboard().asStream(),
    builder: (context, snapshot) => KhidmaMenuCard(
      child: ListTile(
        onTap: _open,
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(
          snapshot.hasData
              ? 'Available: RM ${snapshot.data!.available.toStringAsFixed(2)}'
              : 'Earnings & withdrawals',
        ),
        subtitle: const Text(
          'View income, request a withdrawal and track admin review',
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    ),
  );
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.khidma.mutedInk),
      ),
    );
  }
}

class _AccountMenu extends StatelessWidget {
  const _AccountMenu({
    required this.onLogout,
    required this.isDriverEligible,
    required this.onRegisterAsDriver,
    required this.onDeleteAccount,
  });
  final VoidCallback onLogout;
  final bool isDriverEligible;
  final VoidCallback onRegisterAsDriver;
  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    return CampusGroup(
      children: [
        if (CampusService.enabled) ...[
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Public profile'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              final id = Supabase.instance.client.auth.currentUser?.id;
              if (id != null)
                openCampusResource(context, SharedResource('profile', id));
            },
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Private shares'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CampusPrivateSharesPage(),
              ),
            ),
          ),
        ],
        if (isDriverEligible) ...[
          ListTile(
            leading: Icon(
              Icons.drive_eta_outlined,
              color: context.khidma.primary,
            ),
            title: const Text('Register as Driver'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onRegisterAsDriver,
          ),
        ],
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.red),
          title: const Text('Log Out', style: TextStyle(color: Colors.red)),
          onTap: onLogout,
        ),
        ListTile(
          leading: const Icon(Icons.delete_forever, color: Colors.red),
          title: const Text(
            'Delete Account',
            style: TextStyle(color: Colors.red),
          ),
          onTap: onDeleteAccount,
        ),
      ],
    );
  }
}
