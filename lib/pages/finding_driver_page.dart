import 'package:flutter/material.dart';

import 'booking_detail_page.dart';

class FindingDriverPage extends StatelessWidget {
  const FindingDriverPage({super.key, required this.bookingId});
  final String bookingId;
  @override
  Widget build(BuildContext context) =>
      BookingDetailPage(bookingId: bookingId, isDriver: false);
}
