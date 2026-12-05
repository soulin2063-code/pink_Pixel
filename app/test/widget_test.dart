import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/core/theme.dart';
import 'package:r6_events/features/public_portal/public_portal_screen.dart';
import 'package:r6_events/shared/app_scaffold.dart';
import 'package:r6_events/shared/empty_view.dart';
import 'package:r6_events/shared/error_view.dart';
import 'package:r6_events/shared/loading_view.dart';
import 'package:r6_events/shared/responsive_table.dart';
import 'package:r6_events/shared/status_chip.dart';
import 'package:r6_events/shared/timeline.dart';

class _DemoRow {
  const _DemoRow(this.title, this.status);
  final String title;
  final String status;
}

Widget _wrapAtSize(Size size, Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: child,
      ),
    ),
  );
}

void main() {
  const navItems = [
    AppNavItem(route: '/', label: 'Accueil', icon: Icons.home_outlined),
    AppNavItem(route: '/events', label: 'Manifestations', icon: Icons.event_note_outlined),
    AppNavItem(route: '/notifications', label: 'Notifications', icon: Icons.notifications_outlined),
  ];

  final sampleRows = [
    const _DemoRow('Journée IA & Systèmes', 'approved'),
    const _DemoRow('Atelier Sécurité', 'draft'),
  ];

  testWidgets('AppScaffold shows bottom bar at 360px, rail at 768px, side menu at 1366px',
      (WidgetTester tester) async {
    Future<void> pumpAt(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapAtSize(
          size,
          AppScaffold(
            title: 'Test U.events',
            currentRoute: '/',
            navItems: navItems,
            onNavigate: (_) {},
            body: const Center(child: Text('Contenu')),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpAt(const Size(360, 800));
    expect(find.byKey(const ValueKey('app_scaffold_bottom_bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('app_scaffold_rail')), findsNothing);
    expect(find.byKey(const ValueKey('app_scaffold_side_menu')), findsNothing);

    await pumpAt(const Size(768, 1024));
    expect(find.byKey(const ValueKey('app_scaffold_rail')), findsOneWidget);
    expect(find.byKey(const ValueKey('app_scaffold_bottom_bar')), findsNothing);
    expect(find.byKey(const ValueKey('app_scaffold_side_menu')), findsNothing);

    await pumpAt(const Size(1366, 768));
    expect(find.byKey(const ValueKey('app_scaffold_side_menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('app_scaffold_bottom_bar')), findsNothing);
    expect(find.byKey(const ValueKey('app_scaffold_rail')), findsNothing);
  });

  testWidgets('ResponsiveTable shows cards at 360px and DataTable at 768px and 1366px',
      (WidgetTester tester) async {
    Future<void> pumpTableAt(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapAtSize(
          size,
          Scaffold(
            body: ResponsiveTable<_DemoRow>(
              items: sampleRows,
              columns: [
                ResponsiveColumn(
                  label: 'Titre',
                  cellBuilder: (_, item) => Text(item.title),
                ),
                ResponsiveColumn(
                  label: 'Statut',
                  cellBuilder: (_, item) => StatusChip(status: item.status),
                ),
              ],
              cardBuilder: (_, item) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title),
                  const SizedBox(height: 6),
                  StatusChip(status: item.status),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpTableAt(const Size(360, 800));
    expect(find.byKey(const ValueKey('responsive_table_cards')), findsOneWidget);
    expect(find.byKey(const ValueKey('responsive_table_datatable')), findsNothing);

    await pumpTableAt(const Size(768, 1024));
    expect(find.byKey(const ValueKey('responsive_table_datatable')), findsOneWidget);
    expect(find.byKey(const ValueKey('responsive_table_cards')), findsNothing);

    await pumpTableAt(const Size(1366, 768));
    expect(find.byKey(const ValueKey('responsive_table_datatable')), findsOneWidget);
    expect(find.byKey(const ValueKey('responsive_table_cards')), findsNothing);
  });

  testWidgets('Shared state widgets render cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrapAtSize(
        const Size(360, 800),
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const LoadingView(),
                const EmptyView(),
                ErrorView(message: 'Erreur réseau', onRetry: () {}),
                Timeline(
                  entries: [
                    TimelineEntry(
                      title: 'Soumission créée',
                      timestamp: DateTime.utc(2026, 12, 4, 10, 0),
                      actor: 'Directeur',
                      subtitle: 'Dossier complet',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.text('Soumission créée'), findsOneWidget);
  });

  testWidgets('Seeded event covers resolve to loadable bundled assets',
      (WidgetTester tester) async {
    const cases = <(String?, String, String)>[
      ('/media/icnas-2021.jpg', 'icnas-2021', 'assets/events/icnas-2021.jpg'),
      ('/media/acm-skyway-2023.jpg', 'acm-skyway-2023', 'assets/events/acm-skyway-2023.jpg'),
      ('/media/cyber-2025.jpg', 'cybersecurite-2025', 'assets/events/cyber-2025.jpg'),
      ('/media/icfmd-2025.jpg', 'icfmd-2025', 'assets/events/icfmd-2025.jpg'),
      ('/media/innovation-2026.jpg', 'innovation-annaba-2026', 'assets/events/innovation-2026.jpg'),
      ('/media/microbio-2026.jpg', 'microbiologie-innovations-2026', 'assets/events/microbio-2026.jpg'),
      (null, 'icnas-2027-proposition', 'assets/events/icnas-2021.jpg'),
      (null, 'icfmd-2027-proposition', 'assets/events/icfmd-2025.jpg'),
      (null, 'microbiologie-2027-proposition', 'assets/events/microbio-2026.jpg'),
      (null, 'cybersecurite-2027-proposition', 'assets/events/cyber-2025.jpg'),
      (null, 'cca-2027-proposition', 'assets/events/cyber-2025.jpg'),
      (null, 'innovation-annaba-2027-proposition', 'assets/events/innovation-2026.jpg'),
      (null, 'ecole-reseaux-securite-2027', 'assets/events/icnas-2021.jpg'),
      ('/media/ubma-campus.jpg', 'journee-doctorale-ubma-2027', 'assets/brand/ubma-campus.jpg'),
      (null, 'workshop-iot-2027', 'assets/events/innovation-2026.jpg'),
      (null, 'table-ronde-ethique-ia-2027', 'assets/brand/ubma-campus.jpg'),
      (null, 'colloque-port-annaba-2027', 'assets/brand/ubma-campus.jpg'),
      (null, 'journee-droit-numerique-2027', 'assets/brand/ubma-campus.jpg'),
    ];

    for (final (coverUrl, slug, expectedAsset) in cases) {
      final resolved = resolveEventCoverAsset(
        coverImageUrl: coverUrl,
        slug: slug,
      );
      expect(resolved, expectedAsset, reason: 'slug=$slug cover=$coverUrl');
      final data = await rootBundle.load(resolved!);
      expect(data.lengthInBytes, greaterThan(0), reason: resolved);
    }

    expect(
      resolveEventCoverAsset(
        coverImageUrl: 'https://example.com/poster.jpg',
        slug: 'custom-event',
      ),
      isNull,
    );
  });

  test('matchesPublicEventFilter handles accents, multi-word search, English titles, and periods', () {
    final now = DateTime.utc(2026, 12, 5, 12);
    final upcoming = PublicEventSummary(
      id: '1',
      slug: 'cybersecurite-2027-proposition',
      titleFr: 'Proposition — séminaire cybersécurité 2027',
      titleEn: 'Proposed Cybersecurity Seminar 2027',
      eventTypeFr: 'Séminaire',
      disciplineFr: 'Informatique et IA',
      institutionName: 'Université Badji Mokhtar – Annaba',
      venue: 'Auditorium Guellalti, Sidi Amar',
      startsAt: DateTime.utc(2027, 5, 27, 8, 30),
      endsAt: DateTime.utc(2027, 5, 27, 15, 30),
      callStatus: 'closed',
      registrationStatus: 'open',
      phase: 'upcoming',
      hasCallForPapers: true,
    );
    final pastByDate = PublicEventSummary(
      id: '2',
      slug: 'icnas-2021',
      titleFr: '5e conférence internationale ICNAS 2021',
      titleEn: '5th International Conference on Networking',
      eventTypeFr: 'Conférence internationale',
      disciplineFr: 'Informatique et IA',
      institutionName: 'Laboratoire Réseaux et Systèmes (LRS)',
      venue: 'En ligne — Annaba',
      startsAt: DateTime.utc(2021, 10, 27, 8),
      endsAt: DateTime.utc(2021, 10, 28, 16),
      callStatus: 'closed',
      registrationStatus: 'closed',
      phase: 'upcoming',
      hasCallForPapers: true,
    );

    expect(
      matchesPublicEventFilter(
        upcoming,
        query: 'seminaire cybersecurite',
        typeFilter: '',
        disciplineFilter: '',
        periodFilter: 'a_venir',
        yearFilter: 2027,
        now: now,
      ),
      isTrue,
    );
    expect(
      matchesPublicEventFilter(
        upcoming,
        query: 'Proposed Cybersecurity',
        typeFilter: 'Séminaire',
        disciplineFilter: 'Informatique et IA',
        periodFilter: 'toutes',
        yearFilter: null,
        now: now,
      ),
      isTrue,
    );
    expect(
      matchesPublicEventFilter(
        pastByDate,
        query: 'networking lrs',
        typeFilter: '',
        disciplineFilter: '',
        periodFilter: 'passees',
        yearFilter: 2021,
        now: now,
      ),
      isTrue,
    );
    expect(
      matchesPublicEventFilter(
        pastByDate,
        query: '',
        typeFilter: '',
        disciplineFilter: '',
        periodFilter: 'a_venir',
        yearFilter: null,
        now: now,
      ),
      isFalse,
    );
  });
}
