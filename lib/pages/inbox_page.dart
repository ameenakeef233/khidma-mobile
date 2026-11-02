import 'package:flutter/material.dart';

import 'notifications_page.dart';

class InboxPage extends StatelessWidget {
  const InboxPage({super.key, required this.isDriver});

  final bool isDriver;

  @override
  Widget build(BuildContext context) => NotificationsPage(isDriver: isDriver);
}