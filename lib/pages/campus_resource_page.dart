import '../widgets/attention_viewed.dart';
import '../widgets/page_refresh.dart';
import 'delivery_request_page.dart';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'campus_radar_page.dart';

import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../services/marketplace_service.dart';
import '../widgets/campus_ui.dart';
import '../widgets/campus_sharing.dart';
import 'carpool_ride_detail_page.dart';
import 'listing_detail_page.dart';
import 'community_page.dart';
import 'public_profile_page.dart';

Future<void> openCampusResource(
  BuildContext context,
  SharedResource resource,
) async {
  if (resource.kind == 'carpool') {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CarpoolRideDetailPage(rideId: resource.id),
      ),
    );
  } else if (resource.kind == 'listing') {
    try {
      final listing = await MarketplaceService().getListing(resource.id);
      if (listing == null) throw StateError('Listing unavailable.');
      if (context.mounted)
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ListingDetailPage(listing: listing),
          ),
        );
    } catch (_) {
      await campusRun('Opening listing…', () async {
        throw StateError('Listing unavailable.');
      });
    }
  } else {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CampusResourcePage(resource: resource)),
    );
  }
}

class CampusResourcePage extends StatelessWidget {
  const CampusResourcePage({super.key, required this.resource});
  final SharedResource resource;
  @override
  Widget build(BuildContext context) {
    if (resource.kind == 'profile')
      return PublicProfilePage(userId: resource.id);
    final service = CampusService();
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          resource.kind == 'profile'
              ? 'Community profile'
              : campusKind(resource.kind).$2,
        ),
        actions: [
          if (resource.kind == 'plan' || resource.kind == 'location')
            CampusPublishButton(resource: resource),
          if (!{'invite', 'private'}.contains(resource.kind))
            IconButton(
              tooltip: 'Share in Khidma',
              icon: const Icon(Icons.send_outlined),
              onPressed: () => showCampusShare(context, resource),
            ),
        ],
      ),
      body: PageRefresh(
        child: CampusFeed(
          load: () => service.preview(resource),
          builder: (context, data) {
            if (data == null) {
              return ListView(
                children: const [
                  CampusEmpty(
                    Icons.lock_outline,
                    'Content unavailable',
                    'This item has expired, was removed or is no longer shared with you.',
                  ),
                ],
              );
            }
            final detail = campusDetail(context, resource.kind, data);
            return ListView(
              padding: campusPadding,
              children: [
                const SizedBox(height: 12),
                AttentionViewed(
                  kind: resource.kind == 'invite' ? 'invite' : '',
                  id: resource.id,
                  child: CampusHero(
                    title: data['title'] ?? data['name'] ?? 'Shared content',
                    subtitle: detail,
                    icon: campusKind(resource.kind).$1,
                  ),
                ),
                if (resource.kind == 'invite' && data['status'] == 'pending')
                  Text(
                    'Expires ${campusDate(context, data['expires_at'])}',
                    style: campusCaption,
                  ),
                if (resource.kind == 'private') ...[
                  const SizedBox(height: 20),
                  if (data['scope'] == 'receipt')
                    CampusGroup(
                      children: [
                        ListTile(
                          title: const Text('Recorded fee'),
                          subtitle: Text(
                            'RM ${(data['fee'] as num).toStringAsFixed(2)}',
                          ),
                        ),
                        if (data['item_cost'] != null)
                          ListTile(
                            title: const Text('Item cost'),
                            subtitle: Text(
                              'RM ${(data['item_cost'] as num).toStringAsFixed(2)}',
                            ),
                          ),
                        ListTile(
                          title: const Text('Payment status'),
                          subtitle: Text(campusLabel(data['payment_status'])),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Shared privately in Khidma. Only the sender and recipient can view this update.',
                    style: campusCaption,
                  ),
                ],
                const SizedBox(height: 20),
                if (resource.kind == 'invite') ...[
                  const Text(
                    'Joining gives current members access to your public name and Circle contributions. Removed members lose access to Circle history.',
                  ),
                  const SizedBox(height: 16),
                  if (data['status'] == 'pending')
                    FilledButton(
                      onPressed: () async {
                        Map<String, dynamic>? result;
                        final ok = await campusRun('Joining Circle…', () async {
                          result = await service.action('accept_invite', {
                            'id': resource.id,
                          });
                        });
                        if (ok && context.mounted)
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CirclePage(id: result!['id']),
                            ),
                          );
                      },
                      child: const Text('Accept invitation'),
                    ),
                  if (data['status'] == 'pending')
                    TextButton(
                      onPressed: () async {
                        if (data['direct'] == true &&
                            !await campusRun(
                              'Declining…',
                              () => service.action('decline_invite', {
                                'id': resource.id,
                              }),
                            ))
                          return;
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Decline'),
                    ),
                ],
                if (resource.kind == 'service')
                  FilledButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DeliveryRequestPage(
                          initialCategory: data['category'],
                        ),
                      ),
                    ),
                    child: const Text('Create delivery request'),
                  ),
                if (resource.kind == 'plan') _PlanDetails(id: resource.id),
                if (resource.kind == 'location')
                  FilledButton.icon(
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Open public meeting point'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CampusRadarPage(
                          initialCenter: LatLng(
                            (data['lat'] as num).toDouble(),
                            (data['lng'] as num).toDouble(),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PlanDetails extends StatelessWidget {
  const _PlanDetails({required this.id});
  final String id;
  @override
  Widget build(BuildContext context) {
    final service = CampusService();
    return CampusFeed(
      load: () async {
        final plan = await service.client
            .from('campus_plans')
            .select()
            .eq('id', id)
            .single();
        return {
          ...plan,
          'responses': await service.client
              .from('campus_responses')
              .select()
              .eq('plan_id', id),
        };
      },
      builder: (context, plan) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((plan['description'] ?? '') != '')
            Text(plan['description'], style: campusTitle),
          if ((plan['meeting'] ?? '') != '')
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: Text(plan['meeting']),
              subtitle: const Text('Meeting point'),
            ),
          const CampusSection('Your response'),
          const SizedBox(height: 12),
          const Text(
            'Your response won’t reserve a seat. Book your ride separately.',
            style: campusCaption,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final response in ['interested', 'joining', 'declined'])
                ChoiceChip(
                  selected: (plan['responses'] as List).any(
                    (r) =>
                        r['user_id'] == service.userId &&
                        r['response'] == response,
                  ),
                  onSelected: (_) => campusRun(
                    'Updating response…',
                    () => service.action('respond', {
                      'id': id,
                      'response': response,
                    }),
                  ),
                  label: Text(
                    response[0].toUpperCase() + response.substring(1),
                  ),
                ),
            ],
          ),
          if (plan['carpool_id'] != null)
            SharedContentCard(
              resource: SharedResource('carpool', plan['carpool_id']),
            ),
          if ((plan['responses'] as List).isNotEmpty)
            const CampusSection('Responses'),
          for (final response in plan['responses'])
            ListTile(
              title: PublicName(id: response['user_id']),
              subtitle: Text(campusLabel(response['response'])),
            ),
        ],
      ),
    );
  }
}
