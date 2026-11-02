import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/transport_booking.dart';
import '../models/withdrawal_request.dart';
import '../services/auth_service.dart';
import '../services/booking_service.dart';
import '../services/earnings_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import 'loginpage.dart';
import '../services/driver_status_service.dart';
import 'register_driver_page.dart';
import 'my_listings_page.dart';
import 'driver_jobs_page.dart';
import 'earnings_detail_page.dart';
import 'inbox_page.dart';
import '../models/notification.dart';
import '../services/notification_service.dart';

import 'dart:io';

import 'package:image_picker/image_picker.dart';

import 'earnings_detail_page.dart';
import 'my_activity_page.dart';
import 'chatbot_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _authService = AuthService();
  final _profileService = ProfileService();
  final _bookingService = BookingService();
  final _earningsService = EarningsService();

  String _name = '';
  String _email = '';
  String? _avatarUrl;
  int _role = 1;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final profile = await _profileService.getProfile(userId);
    final role = await _authService.getCurrentUserRole();
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('avatar_url')
          .eq('id', userId)
          .single();
      if (mounted) {
        setState(() => _avatarUrl = row['avatar_url'] as String?);
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _name = profile?.name ?? 'User';
        _email = profile?.email ?? '';
        _role = role;
        _isLoading = false;
      });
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
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Gagal upload gambar.')));
      }
    }
  }

  String get _roleLabel {
    switch (_role) {
      case 2:
        return 'Driver';
      case 3:
        return 'Admin';
      default:
        return 'Student';
    }
  }

  Future<void> _editProfile() async {
    final controller = TextEditingController(text: _name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Profile'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName == null || newName.isEmpty || !mounted) return;
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;
      await Supabase.instance.client
          .from('profiles')
          .update({'name': newName})
          .eq('id', userId);
      if (mounted) setState(() => _name = newName);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal kemas kini profil.')),
        );
      }
    }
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
          'Padam akaun kau SECARA KEKAL? Semua data akan hilang, tindakan ini TIDAK BOLEH DIBATALKAN.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Ya, Padam'),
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
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log Out'),
        content: const Text('Anda pasti mahu log keluar?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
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

    return Scaffold(
      backgroundColor: KhidmaColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: KhidmaLayout.pagePadding,
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  const SizedBox(height: 12),
                  _ProfileHeader(
                    name: _name,
                    email: _email,
                    roleLabel: _roleLabel,
                    avatarUrl: _avatarUrl,
                    onTapAvatar: _uploadAvatar,
                  ),
                  if (_role == 2) ...[
                    const SizedBox(height: 24),
                    _DriverActiveToggle(onDeactivated: _loadProfile),
                    const SizedBox(height: 24),
                    const _SectionTitle('Earnings'),
                    const SizedBox(height: 12),
                    _DriverEarningsCard(earningsService: _earningsService),
                    _WithdrawalHistory(earningsService: _earningsService),
                    const SizedBox(height: 24),
                  ],
                  const SizedBox(height: 24),
                  const _SectionTitle('Activity'),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: KhidmaColors.card,
                      borderRadius: KhidmaLayout.cardRadius,
                      boxShadow: KhidmaLayout.cardShadow,
                    ),
                    child: Column(
                      children: [
                        if (_role != 3) ...[
                          ListTile(
                            leading: Icon(
                              Icons.support_agent_rounded,
                              color: KhidmaColors.primary,
                            ),
                            title: const Text('Help & Support'),
                            subtitle: const Text('Ask the assistant'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ChatBotPage(isDriver: _role == 2),
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                        ],
                        ListTile(
                          leading: Icon(
                            Icons.receipt_long_outlined,
                            color: KhidmaColors.primary,
                          ),
                          title: const Text('My Activity'),
                          subtitle: const Text('Rides, carpool, delivery & pembelian'),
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
                            Icons.inbox_outlined,
                            color: KhidmaColors.primary,
                          ),
                          title: const Text('Inbox'),
                          subtitle: const Text('Notifikasi & chat'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StreamBuilder<List<AppNotification>>(
                                stream: NotificationService()
                                    .watchNotifications(),
                                builder: (context, snapshot) {
                                  final count = snapshot.data
                                          ?.where((n) => !n.isRead)
                                          .length ??
                                      0;
                                  if (count == 0) return const SizedBox.shrink();
                                  return Container(
                                    margin: const EdgeInsets.only(right: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(12),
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
                                builder: (_) => InboxPage(isDriver: _role == 2),
                              ),
                            );
                          },
                        ),
                        if (_role == 2) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: Icon(
                              Icons.work_outline,
                              color: KhidmaColors.primary,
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
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('Marketplace'),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: KhidmaColors.card,
                      borderRadius: KhidmaLayout.cardRadius,
                      boxShadow: KhidmaLayout.cardShadow,
                    ),
                    child: ListTile(
                      leading: Icon(
                        Icons.storefront_outlined,
                        color: KhidmaColors.primary,
                      ),
                      title: const Text('My Listings'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MyListingsPage(),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('Account'),
                  const SizedBox(height: 12),
                  _AccountMenu(
                    onEdit: _editProfile,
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
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: KhidmaColors.ink, fontWeight: FontWeight.w800),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.email,
    required this.roleLabel,
    required this.avatarUrl,
    required this.onTapAvatar,
  });

  final String name;
  final String email;
  final String roleLabel;
  final String? avatarUrl;
  final VoidCallback onTapAvatar;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: onTapAvatar,
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 44,
                  backgroundColor: KhidmaColors.softGreen,
                  backgroundImage: avatarUrl != null
                      ? NetworkImage(avatarUrl!)
                      : null,
                  child: avatarUrl == null
                      ? Icon(
                          Icons.person,
                          size: 44,
                          color: KhidmaColors.primary,
                        )
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: KhidmaColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(
                      Icons.camera_alt,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            name,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: KhidmaColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            email,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: KhidmaColors.mutedInk),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: KhidmaColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              roleLabel,
              style: TextStyle(
                color: KhidmaColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverEarningsCard extends StatefulWidget {
  const _DriverEarningsCard({required this.earningsService});
  final EarningsService earningsService;

  @override
  State<_DriverEarningsCard> createState() => _DriverEarningsCardState();
}

class _DriverEarningsCardState extends State<_DriverEarningsCard> {
  double _earned = 0;
  double _claimed = 0;
  bool _loading = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final earned = await widget.earningsService.getTotalEarned();
    final claimed = await widget.earningsService.getTotalClaimed();
    if (mounted) {
      setState(() {
        _earned = earned;
        _claimed = claimed;
        _loading = false;
      });
    }
  }

  double get _available => (_earned - _claimed).clamp(0, double.infinity);

  Future<void> _openWithdrawDialog() async {
    final amountController = TextEditingController();
    final bankController = TextEditingController();
    final accountController = TextEditingController();
    final nameController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Request Withdrawal'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Available: RM ${_available.toStringAsFixed(2)}'),
              const SizedBox(height: 12),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                decoration: const InputDecoration(labelText: 'Amount (RM)'),
              ),
              TextField(
                controller: bankController,
                decoration: const InputDecoration(labelText: 'Bank Name'),
              ),
              TextField(
                controller: accountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Account Number'),
              ),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Account Holder Name',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Submit'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final amount = double.tryParse(amountController.text.trim());
    if (amount == null ||
        amount <= 0 ||
        amount > _available ||
        bankController.text.trim().isEmpty ||
        accountController.text.trim().isEmpty ||
        nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sila isi maklumat dengan lengkap dan sah.'),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await widget.earningsService.requestWithdrawal(
        amount: amount,
        bankName: bankController.text.trim(),
        accountNumber: accountController.text.trim(),
        accountHolderName: nameController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permintaan withdrawal dihantar.')),
        );
      }
      await _load();
    } on EarningsException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: KhidmaLayout.cardRadius,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EarningsDetailPage()),
        );
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              KhidmaColors.primary,
              KhidmaColors.primary.withValues(alpha: 0.8),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: KhidmaLayout.cardRadius,
        ),
        child: _loading
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Available Balance',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'RM ${_available.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Total earned: RM ${_earned.toStringAsFixed(2)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: (_isSubmitting || _available <= 0)
                          ? null
                          : _openWithdrawDialog,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: KhidmaColors.primary,
                      ),
                      child: Text(
                        _isSubmitting ? 'Submitting...' : 'Request Withdrawal',
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _WithdrawalHistory extends StatelessWidget {
  const _WithdrawalHistory({required this.earningsService});
  final EarningsService earningsService;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<WithdrawalRequest>>(
      stream: earningsService.watchMyWithdrawals(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final requests = snapshot.data!;
        if (requests.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text(
              'Withdrawal Requests',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: KhidmaColors.mutedInk,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            ...requests.map(
              (r) => Column(
                children: [
                  _HistoryTile(
                    title: 'RM ${r.amount.toStringAsFixed(2)} · ${r.bankName}',
                    subtitle: r.accountNumber,
                    trailing: r.status,
                    trailingColor: r.status == 'processed'
                        ? Colors.green
                        : r.status == 'rejected' || r.status == 'cancelled'
                        ? Colors.red
                        : Colors.orange,
                  ),
                  if (r.status == 'pending')
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () async {
                          await earningsService.cancelWithdrawal(r.id);
                        },
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: Colors.red, fontSize: 12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DriverJobsHistory extends StatelessWidget {
  const _DriverJobsHistory({required this.bookingService});
  final BookingService bookingService;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransportBooking>>(
      stream: bookingService.watchMyAcceptedJobs(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final bookings = snapshot.data!;
        if (bookings.isEmpty) {
          return const _EmptyHint(text: 'Belum ada job diterima.');
        }
        return Column(
          children: [
            ...bookings
                .take(6)
                .map(
                  (b) => _HistoryTile(
                    title: '${b.pickupName} → ${b.destinationName}',
                    subtitle: 'RM ${b.fare.toStringAsFixed(2)} · ${b.status}',
                    trailing: b.paymentStatus == 'paid' ? 'Paid' : 'Unpaid',
                    trailingColor: b.paymentStatus == 'paid'
                        ? Colors.green
                        : Colors.orange,
                  ),
                ),
            if (bookings.length > 6)
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const DriverJobsPage()),
                  );
                },
                child: const Text('Lihat semua dalam Inbox'),
              ),
          ],
        );
      },
    );
  }
}

class _RiderBookingHistory extends StatelessWidget {
  const _RiderBookingHistory({required this.bookingService});
  final BookingService bookingService;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransportBooking>>(
      stream: bookingService.watchMyBookingsAsRider(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final bookings = snapshot.data!;
        if (bookings.isEmpty) {
          return const _EmptyHint(text: 'Tiada booking lagi.');
        }
        return Column(
          children: bookings
              .map(
                (b) => _HistoryTile(
                  title: '${b.pickupName} → ${b.destinationName}',
                  subtitle: 'RM ${b.fare.toStringAsFixed(2)} · ${b.status}',
                  trailing: b.paymentStatus == 'paid' ? 'Paid' : 'Unpaid',
                  trailingColor: b.paymentStatus == 'paid'
                      ? Colors.green
                      : Colors.orange,
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.trailingColor,
  });

  final String title;
  final String subtitle;
  final String trailing;
  final Color trailingColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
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
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: trailingColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              trailing,
              style: TextStyle(
                color: trailingColor,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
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
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: KhidmaColors.mutedInk),
      ),
    );
  }
}

class _AccountMenu extends StatelessWidget {
  const _AccountMenu({
    required this.onEdit,
    required this.onLogout,
    required this.isDriverEligible,
    required this.onRegisterAsDriver,
    required this.onDeleteAccount,
  });
  final VoidCallback onEdit;
  final VoidCallback onLogout;
  final bool isDriverEligible;
  final VoidCallback onRegisterAsDriver;
  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.edit_outlined, color: KhidmaColors.primary),
            title: const Text('Edit Profile'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onEdit,
          ),
          if (isDriverEligible) ...[
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                Icons.drive_eta_outlined,
                color: KhidmaColors.primary,
              ),
              title: const Text('Register as Driver'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onRegisterAsDriver,
            ),
          ],
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Log Out', style: TextStyle(color: Colors.red)),
            onTap: onLogout,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text(
              'Delete Account',
              style: TextStyle(color: Colors.red),
            ),
            onTap: onDeleteAccount,
          ),
        ],
      ),
    );
  }
}

class _DriverActiveToggle extends StatefulWidget {
  const _DriverActiveToggle({required this.onDeactivated});

  final VoidCallback onDeactivated;

  @override
  State<_DriverActiveToggle> createState() => _DriverActiveToggleState();
}

class _DriverActiveToggleState extends State<_DriverActiveToggle> {
  final _driverStatusService = DriverStatusService();
  bool _isActive = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final active = await _driverStatusService.getMyActiveStatus();
    if (mounted) {
      setState(() {
        _isActive = active;
        _loading = false;
      });
    }
  }

  Future<void> _toggle(bool value) async {
    setState(() => _isActive = value);
    await _driverStatusService.setActive(value);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                _isActive ? Icons.circle : Icons.circle_outlined,
                color: _isActive ? Colors.green : Colors.grey,
                size: 14,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _isActive
                      ? 'Active — terima tempahan'
                      : 'Offline — tak terima tempahan',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Switch(value: _isActive, onChanged: _toggle),
            ],
          ),
          const Divider(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Deactivate as Driver'),
                    content: const Text(
                      'Kau akan bertukar balik jadi student biasa. Boleh register semula bila-bila masa nanti.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Batal'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                        child: const Text('Deactivate'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await _driverStatusService.deactivateDriverRole();
                  widget.onDeactivated();
                }
              },
              child: const Text(
                'Deactivate as Driver',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
