import 'activity_status.dart' show activityStatusLabel;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_ride.dart';
import '../services/campus_service.dart';
import 'adaptive_amount_row.dart';
import 'khidma_design.dart';
import 'rated_profile_name.dart';

const kBlue = Color(0xFF2F6BFF);
const kGreen = Color(0xFF2FB36D);

String fmtDateTime(DateTime dt) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final l = dt.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final p = l.hour >= 12 ? 'PM' : 'AM';
  final m = l.minute.toString().padLeft(2, '0');
  return '${l.day} ${months[l.month - 1]} · $h:$m $p';
}

Color statusColorOf(String s) {
  switch (s) {
    case 'open':
    case 'accepted':
    case 'in_progress':
    case 'completed':
    case 'paid':
      return Colors.green;
    case 'full':
      return kBlue;
    case 'cancelled':
    case 'rejected':
    case 'expired':
      return Colors.red;
    default:
      return Colors.orange;
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.color});
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? statusColorOf(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        activityStatusLabel(label),
        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 11),
      ),
    );
  }
}

// ---------- Muka + nama ----------
class _Person {
  const _Person(this.name, this.avatarUrl);
  final String name;
  final String? avatarUrl;
}

final Map<String, Future<_Person>> _personCache = {};

Future<_Person> _loadPerson(String id) {
  return _personCache.putIfAbsent(id, () async {
    try {
      final row = await Supabase.instance.client
          .from('profile_directory')
          .select('name, avatar_url')
          .eq('id', id)
          .single();
      return _Person(
        row['name'] as String? ?? 'User',
        row['avatar_url'] as String?,
      );
    } catch (_) {
      return const _Person('User', null);
    }
  });
}

class PersonChip extends StatelessWidget {
  const PersonChip({
    super.key,
    required this.userId,
    this.subtitle,
    this.radius = 20,
    this.trailing,
    this.reputationRole = 'driver',
  });

  final String userId;
  final String? subtitle;
  final double radius;
  final Widget? trailing;
  final String reputationRole;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Person>(
      future: _loadPerson(userId),
      builder: (context, snap) {
        final p = snap.data;
        final url = p?.avatarUrl;
        return Row(
          children: [
            CircleAvatar(
              radius: radius,
              backgroundColor: context.khidma.softGreen,
              backgroundImage: url != null && url.isNotEmpty
                  ? NetworkImage(url)
                  : null,
              onBackgroundImageError: url != null && url.isNotEmpty
                  ? (_, _) {}
                  : null,
              child: url == null || url.isEmpty
                  ? Icon(
                      Icons.person,
                      size: radius,
                      color: context.khidma.primary,
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (CampusService.enabled)
                    RatedProfileName(
                      userId: userId,
                      role: reputationRole,
                      name: p?.name,
                    )
                  else
                    Text(
                      p?.name ?? '...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.khidma.ink,
                      ),
                    ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        );
      },
    );
  }
}

// ---------- Route pickup -> destination ----------
class RouteBlock extends StatelessWidget {
  const RouteBlock({
    super.key,
    required this.pickup,
    required this.destination,
  });
  final String pickup;
  final String destination;

  Widget _dot(Color c) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: c, width: 2.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: context.khidma.ink,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            const SizedBox(height: 4),
            _dot(kBlue),
            Container(width: 2, height: 22, color: const Color(0xFFD9DDDA)),
            _dot(kGreen),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pickup,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
              const SizedBox(height: 14),
              Text(
                destination,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SeatMeter extends StatelessWidget {
  const SeatMeter({super.key, required this.joined, required this.total});
  final int joined;
  final int total;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: total <= 0 ? 0 : (joined / total).clamp(0.0, 1.0).toDouble(),
        minHeight: 6,
        backgroundColor: const Color(0xFFE6EAE7),
      ),
    );
  }
}

// ---------- Kad carpool (list) ----------
class CarpoolRideCard extends StatelessWidget {
  const CarpoolRideCard({super.key, required this.ride, required this.onTap});
  final CarpoolRide ride;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final joined = ride.totalSeats - ride.seatsRemaining;
    final full = ride.seatsRemaining <= 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: InkWell(
        borderRadius: KhidmaLayout.cardRadius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: PersonChip(
                      userId: ride.driverId,
                      subtitle: 'Driver',
                    ),
                  ),
                  Flexible(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'RM ${ride.pricePerSeat.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                            color: context.khidma.ink,
                          ),
                        ),
                        Text(
                          'per seat',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.khidma.mutedInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              RouteBlock(
                pickup: ride.pickupName,
                destination: ride.destinationName,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.schedule,
                    size: 16,
                    color: context.khidma.mutedInk,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    fmtDateTime(ride.departureAt),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                  const Spacer(),
                  if (ride.status != 'open')
                    StatusChip(ride.status)
                  else
                    Text(
                      full ? 'Full' : '${ride.seatsRemaining} seats available',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: full ? Colors.red : context.khidma.primary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SeatMeter(joined: joined, total: ride.totalSeats),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Stepper progress booking ----------
int tripStepIndex(String status) {
  switch (status) {
    case 'accepted':
    case 'full':
    case 'purchased':
    case 'awaiting_approval':
      return 1;
    case 'in_progress':
      return 2;
    case 'completed':
      return 3;
    default:
      return 0;
  }
}

class TripStepper extends StatelessWidget {
  const TripStepper({
    super.key,
    required this.status,
    this.labels = const ['Booked', 'Driver found', 'On trip', 'Done'],
    this.currentStep,
  });
  final String status;
  final List<String> labels;
  final int? currentStep;

  @override
  Widget build(BuildContext context) {
    final idx = currentStep ?? tripStepIndex(status);
    Widget dot(int i) => Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: i <= idx ? context.khidma.actionSurface : context.khidma.card,
        border: Border.all(
          color: i <= idx ? context.khidma.primary : const Color(0xFFD9DDDA),
          width: 2,
        ),
      ),
      child: i <= idx
          ? const Icon(Icons.check, size: 9, color: Colors.white)
          : null,
    );
    return Column(
      children: [
        Row(
          children: [
            for (int i = 0; i < labels.length; i++) ...[
              if (i > 0)
                Expanded(
                  child: Container(
                    height: 3,
                    color: i <= idx
                        ? context.khidma.actionSurface
                        : const Color(0xFFE6EAE7),
                  ),
                ),
              dot(i),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (int i = 0; i < labels.length; i++)
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: i == 0
                      ? TextAlign.left
                      : i == labels.length - 1
                      ? TextAlign.right
                      : TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: i == idx ? FontWeight.w800 : FontWeight.w500,
                    color: i <= idx
                        ? context.khidma.ink
                        : context.khidma.mutedInk,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// Layout kad Active trip yang dikongsi passenger dan driver
class TripCardShell extends StatelessWidget {
  const TripCardShell({
    super.key,
    required this.title,
    required this.color,
    required this.fare,
    required this.status,
    required this.pickup,
    required this.destination,
    this.personId,
    this.personSubtitle,
    this.serviceIcon,
    this.serviceLabel,
    this.onTap,
    this.navigationAction,
  });

  final String title;
  final Color color;
  final double fare;
  final String status;
  final String pickup;
  final String destination;
  final String? personId;
  final String? personSubtitle;
  final IconData? serviceIcon;
  final String? serviceLabel;
  final VoidCallback? onTap;
  final Widget? navigationAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: InkWell(
        borderRadius: KhidmaLayout.cardRadius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (serviceLabel != null) ...[
                Row(
                  children: [
                    Icon(
                      serviceIcon ?? Icons.route_outlined,
                      size: 17,
                      color: context.khidma.primary,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        serviceLabel!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: context.khidma.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              AdaptiveAmountRow(
                leading: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                label: title,
                amount: 'RM ${fare.toStringAsFixed(2)}',
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: context.khidma.ink,
                ),
                amountStyle: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (personId != null) ...[
                const SizedBox(height: 14),
                PersonChip(
                  userId: personId!,
                  subtitle: personSubtitle,
                  reputationRole:
                      personSubtitle?.toLowerCase().contains('passenger') ==
                          true
                      ? 'passenger'
                      : personSubtitle?.toLowerCase().contains('customer') ==
                            true
                      ? 'customer'
                      : personSubtitle?.toLowerCase().contains('runner') == true
                      ? 'runner'
                      : 'driver',
                ),
              ],
              const SizedBox(height: 14),
              RouteBlock(pickup: pickup, destination: destination),
              if (navigationAction != null) ...[
                const SizedBox(height: 14),
                SizedBox(width: double.infinity, child: navigationAction!),
              ],
              if (onTap != null) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: onTap,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('View details'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
