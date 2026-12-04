import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/core/auth_provider.dart';
import 'package:r6_events/core/strings_fr.dart';
import 'package:r6_events/core/theme.dart';
import 'package:r6_events/data/models/event_models.dart';
import 'package:r6_events/data/models/role_assignment.dart';
import 'package:r6_events/features/events/event_form_screen.dart';
import 'package:r6_events/features/events/events_providers.dart';

void main() {
  test('EventFormValidator enforces title, budget, and future dates', () {
    expect(EventFormValidator.validateTitle('abc'), StringsFr.validationTitleMin);
    expect(EventFormValidator.validateTitle('Journée IA 2026'), isNull);

    expect(EventFormValidator.validateBudget('0'), StringsFr.validationBudgetPositive);
    expect(EventFormValidator.validateBudget('-10'), StringsFr.validationBudgetPositive);
    expect(EventFormValidator.validateBudget('150000'), isNull);

    final now = DateTime.utc(2026, 12, 4);
    expect(
      EventFormValidator.validateDates(
        DateTime.utc(2026, 12, 1),
        DateTime.utc(2026, 12, 2),
        now: now,
      ),
      StringsFr.validationStartFuture,
    );
    expect(
      EventFormValidator.validateDates(
        DateTime.utc(2026, 12, 10),
        DateTime.utc(2026, 12, 8),
        now: now,
      ),
      StringsFr.validationEndAfterStart,
    );
    expect(
      EventFormValidator.validateDates(
        DateTime.utc(2026, 12, 10),
        DateTime.utc(2026, 12, 11),
        now: now,
      ),
      isNull,
    );
  });

  testWidgets('EventFormScreen shows inline validation errors on empty submit at 360px',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          myRolesProvider.overrideWith(
            (_) async => const [
              RoleAssignment(
                personId: 'p1',
                fullName: 'Dr. Test',
                email: 'test@demo.r6.test',
                role: 'A2',
                institutionId: 'i1',
                institutionName: 'Lab A1',
              ),
            ],
          ),
          eventTypesProvider.overrideWith(
            (_) async => const [
              EventTypeItem(
                id: 't1',
                code: 'study_day',
                nameFr: 'Journée d\'étude',
                nameEn: 'Study Day',
                hasCallForPapers: true,
                requiresPeerReview: true,
                defaultReviewersCount: 2,
                hasPaidRegistration: true,
              ),
            ],
          ),
          institutionsProvider.overrideWith(
            (_) async => const [
              InstitutionItem(id: 'i1', name: 'Lab A1', kind: 'lab'),
            ],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const EventFormScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final submitBtn = find.text(StringsFr.submit);
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.text(StringsFr.validationTitleMin), findsOneWidget);
    expect(find.text(StringsFr.validationBudgetPositive), findsOneWidget);
  });
}
