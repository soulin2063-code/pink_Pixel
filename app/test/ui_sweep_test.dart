import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/core/auth_provider.dart';
import 'package:r6_events/core/theme.dart';
import 'package:r6_events/data/models/event_models.dart';
import 'package:r6_events/data/models/role_assignment.dart';
import 'package:r6_events/data/models/submission_models.dart';
import 'package:r6_events/features/chair/chair_dashboard_screen.dart';
import 'package:r6_events/features/demo/demo_mailbox_screen.dart';
import 'package:r6_events/features/events/events_providers.dart';
import 'package:r6_events/features/events/my_events_screen.dart';
import 'package:r6_events/features/home/home_screen.dart';
import 'package:r6_events/features/notifications/notifications_screen.dart';
import 'package:r6_events/features/public_portal/public_portal_screen.dart';
import 'package:r6_events/features/registration/my_registration_screen.dart';
import 'package:r6_events/features/review/reviewer_submissions_screen.dart';
import 'package:r6_events/features/submissions/my_submissions_screen.dart';
import 'package:r6_events/features/submissions/submissions_providers.dart';
import 'package:r6_events/features/validation/validation_inbox_screen.dart';

void main() {
  const testRoles = [
    RoleAssignment(
      personId: 'p1',
      fullName: 'Dr. Karim Benali',
      email: 'directeur@demo.r6.test',
      role: 'A2',
      institutionId: 'i1',
      institutionName: 'Laboratoire RIIMA (Univ A)',
    ),
    RoleAssignment(
      personId: 'p1',
      fullName: 'Dr. Karim Benali',
      email: 'directeur@demo.r6.test',
      role: 'N2',
      institutionId: 'i1',
      institutionName: 'Faculté des Sciences (Univ A)',
    ),
  ];

  final sampleEvent = EventItem(
    id: 'e1',
    eventTypeId: 't1',
    eventTypeFr: 'Journée d\'étude',
    institutionId: 'i1',
    institutionName: 'Laboratoire RIIMA',
    titleFr: 'Journée IA & Systèmes 2026',
    slug: 'journee-ia-2026',
    objectives: 'Objectifs scientifiques de démonstration',
    venue: 'Grand Amphithéâtre',
    startsAt: DateTime.utc(2026, 12, 20, 9, 0),
    endsAt: DateTime.utc(2026, 12, 21, 17, 0),
    plannedBudget: 250000,
    allocatedBudget: 240000,
    budgetCode: 'BUD-2026-01',
    currency: 'DZD',
    status: 'approved',
    callStatus: 'open',
    registrationStatus: 'open',
    phase: 'upcoming',
  );

  final sampleSubmission = MySubmissionItem(
    id: 's1',
    eventId: 'e1',
    eventTitle: 'Journée IA 2026',
    number: 'journee-ia-2026-001',
    title: 'Détection d\'anomalies distribuée',
    abstractText: 'Résumé scientifique de démonstration suffisamment long.',
    keywords: const ['IA', 'Systèmes'],
    status: 'accepted',
    decision: 'accepted',
    reportReleasedAt: DateTime.utc(2026, 12, 10),
    version: 1,
    createdAt: DateTime.utc(2026, 12, 4),
  );

  final screens = <String, Widget>{
    'PublicPortalScreen': const PublicPortalScreen(),
    'HomeScreen': const HomeScreen(),
    'MyEventsScreen': const MyEventsScreen(),
    'ValidationInboxScreen': const ValidationInboxScreen(),
    'MySubmissionsScreen': const MySubmissionsScreen(),
    'ReviewerSubmissionsScreen': const ReviewerSubmissionsScreen(),
    'ChairDashboardScreen': const ChairDashboardScreen(),
    'NotificationsScreen': const NotificationsScreen(),
    'DemoMailboxScreen': const DemoMailboxScreen(),
    'MyRegistrationScreen': const MyRegistrationScreen(),
  };

  for (final size in const [
    Size(360, 800),
    Size(768, 1024),
    Size(1366, 768),
  ]) {
    testWidgets('All primary screens render without overflow at ${size.width.toInt()}x${size.height.toInt()}',
        (WidgetTester tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final entry in screens.entries) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              myRolesProvider.overrideWith((_) async => testRoles),
              myEventsProvider.overrideWith((_) async => [sampleEvent]),
              validationInboxProvider.overrideWith((_) async => const <ValidationInboxItem>[]),
              mySubmissionsProvider.overrideWith((_) async => [sampleSubmission]),
              reviewerSubmissionsProvider.overrideWith((_) async => const <ReviewerSubmissionItem>[]),
              myChairEventsProvider.overrideWith(
                (_) async => [
                  ChairEventItem(
                    id: 'e1',
                    titleFr: 'Journée IA 2026',
                    slug: 'journee-ia-2026',
                    status: 'approved',
                    callStatus: 'open',
                    registrationStatus: 'open',
                    phase: 'upcoming',
                    startsAt: DateTime.utc(2026, 12, 20),
                    isOrganizer: true,
                    isChair: true,
                  ),
                ],
              ),
              chairDashboardProvider('e1').overrideWith(
                (_) async => const [
                  ChairSubmissionRow(
                    submissionId: 's1',
                    number: 'journee-ia-2026-001',
                    title: 'Détection d\'anomalies distribuée',
                    status: 'under_review',
                    hasVerifiedAnonFile: true,
                    assignedCount: 2,
                    submittedReviewsCount: 1,
                    hasUnknownAffiliation: false,
                    isCallerAuthor: false,
                  ),
                ],
              ),
              myNotificationsProvider.overrideWith((_) async => const <AppNotificationItem>[]),
              demoMailboxProvider.overrideWith((_) async => const <DemoMailboxItem>[]),
              publicEventsFeedProvider.overrideWith(
                (_) async => [
                  PublicEventSummary(
                    id: 'e1',
                    slug: 'journee-ia-2026',
                    titleFr: 'Journée IA & Systèmes 2026',
                    eventTypeFr: 'Journée d\'étude',
                    institutionName: 'Laboratoire RIIMA',
                    venue: 'Grand Amphithéâtre',
                    startsAt: DateTime.utc(2026, 12, 20),
                    endsAt: DateTime.utc(2026, 12, 21),
                    callStatus: 'open',
                    registrationStatus: 'open',
                    phase: 'upcoming',
                    hasCallForPapers: true,
                  ),
                  PublicEventSummary(
                    id: 'e0',
                    slug: 'colloque-passe-2025',
                    titleFr: 'Colloque Passé 2025',
                    eventTypeFr: 'Conférence',
                    institutionName: 'Université A',
                    venue: 'Amphi B',
                    startsAt: DateTime.utc(2025, 11, 10),
                    endsAt: DateTime.utc(2025, 11, 11),
                    callStatus: 'closed',
                    registrationStatus: 'closed',
                    phase: 'ended',
                    hasCallForPapers: true,
                  ),
                ],
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: entry.value,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${entry.key} threw layout/render exception at ${size.width}x${size.height}',
        );
      }
    });
  }
}
