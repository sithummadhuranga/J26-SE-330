import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/connection.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../assessment/assessment_detail_screen.dart';
import '../assessment/assessment_view.dart';
import '../assessment/new_assessment_screen.dart';
import '../sync/data/app_database.dart';
import '../sync/engine/sync_scheduler.dart';
import '../sync/ui/sign_in_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.services, required this.onViewAll});

  final AppServices services;
  final VoidCallback onViewAll;

  static String greeting(DateTime now) => now.hour < 12
      ? 'Good morning'
      : now.hour < 17
      ? 'Good afternoon'
      : 'Good evening';

  static const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// The date above the greeting, such as "Thursday 10 December".
  static String dateLine(DateTime d) => '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final now = DateTime.now();
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: services.scheduler.syncNow,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          dateLine(now).toUpperCase(),
                          style: WoundText.eyebrow.copyWith(fontSize: 12.5, color: t.tint),
                        ),
                      ),
                      ValueListenableBuilder<SyncStatus>(
                        valueListenable: services.scheduler.status,
                        builder: (context, status, _) => ConnectionPill(
                          connection: connectionOf(status),
                          onTap: () => connectionOf(status) == Connection.signInNeeded
                              ? SignInScreen.again(context, services)
                              : services.scheduler.syncNow(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FutureBuilder<AuthLocalData?>(
                    future: services.cachedClinician(),
                    builder: (context, snap) => Semantics(
                      header: true,
                      child: Text(
                        '${greeting(now)}${snap.data == null ? '' : ', ${snap.data!.username}'}',
                        key: const Key('greeting'),
                        style: WoundText.largeTitle.copyWith(color: t.label),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Clinical assessment support',
                    style: WoundText.subhead.copyWith(fontSize: 15, color: t.secondaryLabel),
                  ),
                ],
              ),
            ),
            _NewAssessmentCard(
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => NewAssessmentScreen(services: services))),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Recent assessments',
                        style: WoundText.title3.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: t.label),
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('viewAll'),
                    style: TextButton.styleFrom(minimumSize: const Size(44, 40)),
                    onPressed: onViewAll,
                    child: const Text('View all'),
                  ),
                ],
              ),
            ),
            RecentAssessments(services: services, limit: 3),
          ],
        ),
      ),
    );
  }
}

/// The New Assessment hero (§2): dusty blue, 28 radius, an ink tile with a plus, the title in Outfit, a white
/// round chevron. Ink text on dusty blue keeps 4.5:1.
class _NewAssessmentCard extends StatelessWidget {
  const _NewAssessmentCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return OuterShadow(
      shadows: t.raisedCardShadow,
      borderRadius: BorderRadius.circular(WoundRadii.l),
      child: Material(
        color: t.brand,
        borderRadius: BorderRadius.circular(WoundRadii.l),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('newAssessment'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(color: t.primary, borderRadius: BorderRadius.circular(18)),
                  child: Icon(Icons.add_rounded, size: 28, color: t.onPrimary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('New Assessment', style: WoundText.heroTitle.copyWith(color: t.onBrand)),
                      const SizedBox(height: 2),
                      Text(
                        'Capture and analyze a wound image',
                        style: WoundText.subhead.copyWith(color: const Color(0xFF1F2937)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: Icon(WoundIcons.chevronRight, color: t.onBrand),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Still placeholder cards while the list loads (the design's skeleton: no shimmer).
class _LoadingCards extends StatelessWidget {
  const _LoadingCards();

  @override
  Widget build(BuildContext context) {
    const strong = Color(0xFFE6EAF0), soft = Color(0xFFEEF1F5);
    Widget bar(double width, double height, Color c) => FractionallySizedBox(
      widthFactor: width,
      child: Container(
        height: height,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(height / 2)),
      ),
    );
    return Semantics(
      label: 'Loading assessments',
      excludeSemantics: true,
      child: Column(
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(color: strong, borderRadius: BorderRadius.circular(14)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bar(0.55, 12, strong),
                          const SizedBox(height: 8),
                          bar(0.75, 10, soft),
                          const SizedBox(height: 8),
                          bar(0.3, 18, soft),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The latest assessments, newest first. Leave [limit] null to show all of them,
/// and set [scrollable] to build a lazy scrolling list.
class RecentAssessments extends StatelessWidget {
  const RecentAssessments({
    super.key,
    required this.services,
    this.limit,
    this.patientRef,
    this.scrollable = false,
    this.padding = EdgeInsets.zero,
  });

  final bool scrollable;
  final EdgeInsetsGeometry padding;

  final AppServices services;
  final int? limit;

  /// Only this patient's assessments.
  final String? patientRef;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<PatientLocalData>>(
    stream: services.patients.watchAll(),
    builder: (context, patientsSnap) {
      final labels = {for (final p in patientsSnap.data ?? const <PatientLocalData>[]) p.patientRef: p.displayAlias};
      return StreamBuilder<List<QueuedEvent>>(
        stream: services.queue.watchRecent(limit: 500),
        builder: (context, snap) {
          // When the list scrolls, the loading and empty states scroll too, so pull-to-refresh still works on them.
          Widget fixed(Widget child) => scrollable
              ? ListView(physics: const AlwaysScrollableScrollPhysics(), padding: padding, children: [child])
              : child;
          if (!snap.hasData) {
            return fixed(const _LoadingCards());
          }
          var views = AssessmentView.latestPerAssessment(snap.data!);
          if (patientRef != null) views = views.where((v) => v.patientRef == patientRef).toList();
          if (limit != null) views = views.take(limit!).toList();
          if (views.isEmpty) {
            return fixed(
              StateCard.empty(
                icon: WoundIcons.camera,
                title: patientRef == null ? 'No assessments yet' : 'No assessments linked yet',
                body: patientRef == null
                    ? 'Start a new assessment to capture and analyze a wound.'
                    : 'Assessments you link to this patient appear here.',
              ),
            );
          }
          Widget card(AssessmentView v) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AssessmentCard(
              view: v,
              media: services.media,
              patientLabel: labels[v.patientRef] ?? 'Unlinked case',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AssessmentDetailScreen(services: services, assessmentId: v.assessmentId),
                ),
              ),
            ),
          );
          if (scrollable) {
            return ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: padding,
              itemCount: views.length,
              itemBuilder: (_, i) => card(views[i]),
            );
          }
          return Column(children: [for (final v in views) card(v)]);
        },
      );
    },
  );
}
