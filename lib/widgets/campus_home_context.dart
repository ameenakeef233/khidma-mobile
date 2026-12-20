import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../pages/campus_resource_page.dart';
import 'campus_ui.dart';

class CampusHomeContext extends StatelessWidget {
  const CampusHomeContext({super.key});
  @override
  Widget build(BuildContext context) => CampusFeed(
    load: CampusService().dashboard,
    builder: (context, data) {
      final invitations = data['invites'] as List,
          plans = data['plans'] as List;
      final invite = invitations.firstOrNull, plan = plans.firstOrNull;
      if (invite == null && plan == null) return const SizedBox.shrink();
      return Column(
        children: [
          const CampusSection('On campus'),
          CampusGroup(
            children: [
              if (plan != null)
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: Text(plan['destination']),
                  subtitle: Text(campusDate(context, plan['departure_at'])),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openCampusResource(
                    context,
                    SharedResource('plan', plan['id']),
                  ),
                ),
              if (invite != null)
                ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: Text(invite['name'] ?? 'Circle invitation'),
                  subtitle: Text(
                    invitations.length == 1
                        ? 'Circle invitation'
                        : 'Circle invitation · ${invitations.length - 1} more in Community',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openCampusResource(
                    context,
                    SharedResource('invite', invite['id']),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}
