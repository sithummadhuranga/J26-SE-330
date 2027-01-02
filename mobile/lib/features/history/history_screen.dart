import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../home/home_screen.dart';

/// Every assessment on this phone, newest first, showing how far each one has got in the sync.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 10),
          child: BandHeader(title: 'Assessment History'),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: services.scheduler.syncNow,
            child: RecentAssessments(
              services: services,
              scrollable: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            ),
          ),
        ),
      ],
    ),
  );
}
