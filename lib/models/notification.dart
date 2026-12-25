class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    this.body,
    this.referenceType,
    this.referenceId,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String? body;
  final String? referenceType;
  final String? referenceId;
  final bool isRead;
  final DateTime createdAt;

  NotificationCategory get category {
    final key = '$type ${referenceType ?? ''}'.toLowerCase();
    if (key.contains('handoff')) return NotificationCategory.jobs;
    if (key.contains('transport') ||
        key.contains('carpool') ||
        key.contains('booking') ||
        key.contains('ride'))
      return NotificationCategory.rides;
    if (key.contains('delivery')) return NotificationCategory.delivery;
    if (key.contains('marketplace') ||
        key.contains('listing') ||
        key.contains('order'))
      return NotificationCategory.marketplace;
    if (key.contains('community') ||
        key.contains('circle') ||
        key.contains('chat') ||
        key.contains('message'))
      return NotificationCategory.community;
    if (key.contains('withdrawal') || key.contains('earning'))
      return NotificationCategory.earnings;
    if (key.contains('driver_application') ||
        key.contains('account') ||
        key.contains('profile'))
      return NotificationCategory.account;
    return NotificationCategory.other;
  }

  String get englishTitle {
    if (type == 'marketplace_shipping_ready')
      return 'Payment received · arrange delivery';
    if (type == 'marketplace_shipping_arranged') return 'Delivery arranged';
    if (type == 'admin_driver_application_approved')
      return 'Driver application approved';
    if (type == 'admin_driver_application_rejected')
      return 'Driver application declined';
    if (type == 'driver_changed') return 'Your driver has changed';
    if (type == 'carpool_passenger_cancelled')
      return 'Passenger left your carpool';
    if (type == 'job_handoff_offer') return 'Job handover request';
    if (type == 'job_handoff_accepted') return 'Job handover accepted';
    if (type == 'community_review') return 'New review';
    if (type == 'community_follow') return 'New follower';
    if (type == 'circle_invitation') return 'Group invitation';
    if (type.startsWith('job_handoff')) {
      if (type.contains('cancel')) return 'Job handover cancelled';
      if (type.contains('reject') || type.contains('declin'))
        return 'Job handover declined';
      if (type.contains('expire')) return 'Job handover expired';
      return 'Job handover update';
    }
    if (type.startsWith('withdrawal_')) {
      if (type.contains('paid')) return 'Withdrawal paid';
      if (type.contains('reject')) return 'Withdrawal declined';
      if (type.contains('approv')) return 'Withdrawal approved';
      return 'Withdrawal update';
    }
    if (type.contains('driver') && type.contains('approv'))
      return 'Driver application update';

    final subject = switch (category) {
      NotificationCategory.jobs => 'Job',
      NotificationCategory.rides =>
        referenceType == 'carpool_ride' || type.contains('carpool')
            ? 'Carpool'
            : 'Private ride',
      NotificationCategory.delivery => 'Delivery',
      NotificationCategory.marketplace => 'Marketplace',
      NotificationCategory.community => 'Community',
      NotificationCategory.earnings => 'Withdrawal',
      NotificationCategory.account => 'Account',
      NotificationCategory.other => 'KHIDMA',
    };
    if (type.contains('payment')) {
      if (type.contains('cancel')) return '$subject payment cancelled';
      if (type.contains('fail')) return '$subject payment failed';
      if (type.contains('pending')) return '$subject payment pending';
      if (type.contains('paid') ||
          type.contains('received') ||
          type.contains('success') ||
          type.contains('complete'))
        return '$subject payment confirmed';
      return '$subject payment update';
    }
    if (type.contains('cancel')) return '$subject cancelled';
    if (type.contains('reject') || type.contains('declin'))
      return '$subject request declined';
    if (type.contains('payment') || type.contains('paid'))
      return '$subject payment update';
    if (type.contains('complete')) return '$subject completed';
    if (type.contains('accept') || type.contains('confirm'))
      return '$subject confirmed';
    if (type.contains('approv')) return '$subject approved';
    if (type.contains('expire')) return '$subject request expired';
    if (type.contains('like') || type.contains('saved'))
      return 'Someone saved your listing';
    if (type.contains('message') || referenceType == 'chat')
      return 'New message';
    if (type.contains('request') ||
        type.contains('offer') ||
        type.startsWith('new_'))
      return 'New ${subject.toLowerCase()} request';
    return '$subject update';
  }

  String get englishBody {
    if (type == 'marketplace_shipping_ready')
      return 'Payment received. Open this order to choose KHIDMA delivery or send the item yourself. The delivery fee is already paid.';
    if (type == 'marketplace_shipping_arranged')
      return 'Your seller has arranged delivery. Open the order to check the details. No additional delivery payment is needed.';
    if (type.startsWith('admin_') && body?.trim().isNotEmpty == true)
      return body!.trim();
    if (type == 'carpool_passenger_cancelled')
      return 'A passenger cancelled their seat. Open the carpool to check your passenger list.';
    if (type == 'driver_changed')
      return 'Open your booking for the new driver. Your route and agreed price are unchanged.';
    if (type == 'job_handoff_offer')
      return 'A driver has sent you a job handover. Open the chat to review, accept or decline it.';
    if (type.startsWith('job_handoff'))
      return 'Open the handover chat to check the latest job assignment.';
    if (type == 'community_review')
      return 'You received feedback from a completed experience. Open your profile to read it.';
    if (type == 'community_follow')
      return 'Someone followed your public profile. Open their profile to view it.';
    if (type == 'circle_invitation')
      return 'Open Community to review this group invitation.';
    if (type.contains('message') || referenceType == 'chat')
      return 'You have a new message. Open Community to reply.';
    return switch (category) {
      NotificationCategory.jobs =>
        'Open the job or handover chat to check its latest status.',
      NotificationCategory.rides => 'Open the ride to check the latest booking, driver and payment details.',
      NotificationCategory.delivery =>
        'Open the delivery to check its latest progress and details.',
      NotificationCategory.marketplace =>
        'Open the item or order to view the latest update.',
      NotificationCategory.community => 'Open Community to view this update.',
      NotificationCategory.earnings => 'Open Earnings to check the current withdrawal status and payment record.',
      NotificationCategory.account =>
        'Open your profile to check the latest account update.',
      NotificationCategory.other => 'You have a new KHIDMA update.',
    };
  }

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    return AppNotification(
      id: map['id'] as String,
      type: map['type'] as String? ?? '',
      title: map['title'] as String? ?? '',
      body: map['body'] as String?,
      referenceType: map['reference_type'] as String?,
      referenceId: map['reference_id'] as String?,
      isRead: map['is_read'] as bool? ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

enum NotificationCategory {
  jobs,
  rides,
  delivery,
  marketplace,
  community,
  earnings,
  account,
  other,
}

extension NotificationCategoryLabel on NotificationCategory {
  String get label => switch (this) {
    NotificationCategory.jobs => 'Jobs',
    NotificationCategory.rides => 'Transport',
    NotificationCategory.delivery => 'Delivery',
    NotificationCategory.marketplace => 'Marketplace',
    NotificationCategory.community => 'Community',
    NotificationCategory.earnings => 'Earnings',
    NotificationCategory.account => 'Account',
    NotificationCategory.other => 'Updates',
  };
}
