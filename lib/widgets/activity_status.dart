String activityStatusLabel(
  String status, {
  bool marketplace = false,
  String? dealMethod,
  String? paymentStatus,
}) {
  if (status == 'cancelled') return 'Cancelled';
  if (status == 'completed') return 'Completed';
  if (marketplace) {
    if (dealMethod == null && paymentStatus != 'paid') return 'Chat only';
    if (paymentStatus == 'paid' && (status == 'pending' || status == 'paid')) {
      return 'Confirmed';
    }
    if (dealMethod == 'meetup' && paymentStatus != 'paid') {
      return 'Arrange meetup';
    }
    if (status == 'pending' && paymentStatus != 'paid') {
      return 'Awaiting payment';
    }
  }
  return switch (status) {
    'finding_driver' => 'Finding a driver',
    'pending_payment' => 'Awaiting payment',
    'accepted' || 'paid' => 'Confirmed',
    'in_progress' => 'In progress',
    'open' => 'Seats available',
    'full' => 'Fully booked',
    'pending' => 'Pending',
    'rejected' => 'Rejected',
    'expired' => 'Expired',
    _ =>
      status.isEmpty
          ? 'Pending'
          : status[0].toUpperCase() + status.substring(1).replaceAll('_', ' '),
  };
}

String activityPaymentLabel(String? status) => switch (status) {
  'paid' => 'Paid',
  'unpaid' => 'Not paid',
  'refunded' => 'Refunded',
  _ => 'Not recorded',
};
