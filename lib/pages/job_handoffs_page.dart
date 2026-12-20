import 'package:flutter/material.dart';

import '../services/job_handoff_service.dart';
import 'community_page.dart';

/// Kept for existing shortcuts; handovers now live in personal conversations.
class JobHandoffsPage extends StatelessWidget {
  const JobHandoffsPage({super.key, this.service});
  final JobHandoffService? service;
  @override
  Widget build(BuildContext context) => const CommunityPage();
}
