import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/core/theme.dart';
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
            title: 'Test R6',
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
}
