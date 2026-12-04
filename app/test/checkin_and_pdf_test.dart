import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/core/auth_provider.dart';
import 'package:r6_events/core/strings_fr.dart';
import 'package:r6_events/core/theme.dart';
import 'package:r6_events/data/models/registration_models.dart';
import 'package:r6_events/data/models/role_assignment.dart';
import 'package:r6_events/features/checkin/checkin_screen.dart';
import 'package:r6_events/features/registration/document_pdf_service.dart';
import 'package:r6_events/features/registration/registration_providers.dart';

void main() {
  test('DocumentPdfService builds valid receipt, badge QR, and attestation PDFs', () async {
    final details = RegistrationDetails(
      registrationId: 'r1',
      status: 'paid',
      fullName: 'Dr. Sara Benali',
      categoryName: 'Présentateur',
      amountDue: 5000,
      currency: 'DZD',
      checkedInAt: DateTime.utc(2026, 12, 5, 9, 0),
      eventTitle: 'Journée IA 2026',
      eventVenue: 'Amphi A',
      eventStartsAt: DateTime.utc(2026, 12, 5, 8, 30),
      eventEndsAt: DateTime.utc(2026, 12, 5, 17, 0),
      institutionName: 'Université A',
      documents: const [],
    );

    final receipt = RegistrationDocumentItem(
      id: 'd1',
      type: 'receipt',
      verificationCode: 'a1b2c3d4e5f60718293a4b5c6d7e8f90',
      metadata: const {'provider_ref': 'SATIM-TEST-01'},
      createdAt: DateTime.utc(2026, 12, 4, 10, 0),
    );
    final badge = RegistrationDocumentItem(
      id: 'd2',
      type: 'badge',
      verificationCode: 'badge99887766554433221100aabbccdd',
      metadata: const {},
      createdAt: DateTime.utc(2026, 12, 4, 10, 0),
    );
    final att = RegistrationDocumentItem(
      id: 'd3',
      type: 'attestation',
      verificationCode: 'att11223344556677889900aabbccdd',
      metadata: const {},
      createdAt: DateTime.utc(2026, 12, 5, 17, 30),
    );

    final rBytes = await DocumentPdfService.buildReceiptPdf(details: details, receiptDoc: receipt);
    final bBytes = await DocumentPdfService.buildBadgePdf(details: details, badgeDoc: badge);
    final aBytes = await DocumentPdfService.buildAttestationPdf(details: details, attestationDoc: att);

    expect(String.fromCharCodes(rBytes.take(4)), '%PDF');
    expect(String.fromCharCodes(bBytes.take(4)), '%PDF');
    expect(String.fromCharCodes(aBytes.take(4)), '%PDF');
  });

  testWidgets('CheckinScreen renders manual scan fallback and attendees at 360px',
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
                personId: 'ats1',
                fullName: 'Agent ATS',
                email: 'ats@demo.r6.test',
                role: 'ATS',
              ),
            ],
          ),
          approvedEventsProvider.overrideWith(
            (_) async => const [
              ApprovedEventOption(
                id: 'e1',
                titleFr: 'Journée IA 2026',
                slug: 'je-ia-2026',
                phase: 'upcoming',
                registrationStatus: 'open',
              ),
            ],
          ),
          eventAttendeesProvider('e1').overrideWith(
            (_) async => [
              AttendeeRow(
                registrationId: 'r1',
                fullName: 'Dr. Sara Benali',
                email: 'sara@demo.r6.test',
                categoryName: 'Présentateur',
                status: 'paid',
                checkedInAt: DateTime.utc(2026, 12, 5, 9, 0),
                badgeCode: 'code123',
                hasAttestation: false,
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const CheckinScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text(StringsFr.validateScanAction), findsOneWidget);
    expect(find.text('Dr. Sara Benali'), findsOneWidget);
  });
}
