import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/core/auth_provider.dart';
import 'package:r6_events/core/theme.dart';
import 'package:r6_events/data/models/role_assignment.dart';
import 'package:r6_events/data/models/submission_models.dart';
import 'package:r6_events/features/review/reviewer_submissions_screen.dart';
import 'package:r6_events/features/submissions/submissions_providers.dart';

void main() {
  testWidgets('ReviewFormScreen displays anonymized item and weighted preview at 360px',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final item = ReviewerSubmissionItem(
      assignmentId: 'a1',
      submissionId: 's1',
      eventId: 'e1',
      eventTitle: 'Journée IA 2026',
      submissionNumber: 'je-ia-2026-001',
      title: 'Détection d\'anomalies par graphes',
      abstractText: 'Résumé scientifique complètement anonymisé sans aucune affiliation.',
      keywords: const ['IA', 'Graphes'],
      assignmentStatus: 'assigned',
      anonymizedFileId: 'f1',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          myRolesProvider.overrideWith(
            (_) async => const [
              RoleAssignment(
                personId: 'm2',
                fullName: 'Dr. Reviewer M2',
                email: 'm2@demo.r6.test',
                role: 'A2',
              ),
            ],
          ),
          reviewCriteriaProvider('e1').overrideWith(
            (_) async => const [
              ReviewCriterionItem(id: 'c1', eventId: 'e1', label: 'Originalité', weight: 60, sortOrder: 1),
              ReviewCriterionItem(id: 'c2', eventId: 'e1', label: 'Qualité', weight: 40, sortOrder: 2),
            ],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReviewFormScreen(assignmentId: 'a1', item: item),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.textContaining('je-ia-2026-001'), findsOneWidget);
    expect(find.textContaining('5.00 / 10'), findsOneWidget);
    expect(find.text('Originalité (60%) : 5.0 / 10'), findsOneWidget);
  });
}
