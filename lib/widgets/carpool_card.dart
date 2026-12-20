import 'package:flutter/material.dart';

import 'khidma_design.dart';

class CarpoolCard extends StatelessWidget {
  const CarpoolCard({
    super.key,
    required this.driver,
    required this.car,
    required this.plate,
    required this.fare,
    required this.pickup,
    required this.destination,
    required this.seats,
    required this.time,
  });

  final String driver;
  final String car;
  final String plate;
  final String fare;
  final String pickup;
  final String destination;
  final String seats;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.cardRadius,
      child: InkWell(
        onTap: () {},
        borderRadius: KhidmaLayout.cardRadius,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            borderRadius: KhidmaLayout.cardRadius,
            boxShadow: KhidmaLayout.cardShadow,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: context.khidma.softGreen,
                    child: Text(
                      driver.substring(0, 1),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: context.khidma.primary,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          driver,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: context.khidma.ink,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          time,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: context.khidma.mutedInk),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    fare,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: context.khidma.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.directions_car_filled_rounded,
                    size: 19,
                    color: context.khidma.primary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '$car · $plate',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.khidma.ink,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.event_seat_rounded,
                    size: 19,
                    color: context.khidma.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    seats,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.khidma.mutedInk,
                    ),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1),
              ),
              _RouteLine(
                icon: Icons.trip_origin_rounded,
                label: pickup,
                color: context.khidma.primary,
              ),
              const SizedBox(height: 10),
              _RouteLine(
                icon: Icons.location_on_rounded,
                label: destination,
                color: context.khidma.deepGreen,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteLine extends StatelessWidget {
  const _RouteLine({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.khidma.ink),
          ),
        ),
      ],
    );
  }
}
