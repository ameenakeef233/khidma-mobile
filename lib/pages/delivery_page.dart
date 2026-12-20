import 'package:flutter/material.dart';

import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/khidma_design.dart';
import 'delivery_request_page.dart';

class DeliveryPage extends StatelessWidget {
  const DeliveryPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver) {
      return const ModeRestrictedPage(requiredMode: AppMode.normal);
    }
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(centerTitle: true, title: const Text('Delivery')),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: KhidmaLayout.pagePadding,
          child: const DeliveryRequestPage(),
        ),
      ),
    );
  }
}
