import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models/role_assignment.dart';
import '../data/repositories/auth_repository.dart';
import '../shared/app_scaffold.dart';
import 'env.dart';
import 'strings_fr.dart';

const String kDemoSharedPassword = 'DemoR6!2026';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(supabaseClientProvider));
});

final authStateProvider = StreamProvider<Session?>((ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  yield repo.currentSession;
  await for (final state in repo.onAuthStateChange) {
    yield state.session;
  }
});

final myRolesProvider = FutureProvider<List<RoleAssignment>>((ref) async {
  final session = ref.watch(authStateProvider).valueOrNull;
  if (session == null) {
    return const <RoleAssignment>[];
  }
  final repo = ref.watch(authRepositoryProvider);
  return repo.fetchMyRoles();
});

final activeSpaceProvider = StateProvider<String?>((ref) => null);

List<String> availableSpacesForRoles(List<RoleAssignment> roles) {
  final spaces = <String>{'Participant / Auteur'};
  final roleCodes = roles.map((r) => r.role).whereType<String>().toSet();
  if (roleCodes.contains('A2') || roleCodes.contains('N4') || roleCodes.contains('ADMIN')) {
    spaces.add('Organisateur');
  }
  if (roleCodes.contains('N1') || roleCodes.contains('N2') || roleCodes.contains('N3')) {
    spaces.add('Validation');
  }
  if (roleCodes.contains('ATS') || roleCodes.contains('A3')) {
    spaces.add('ATS / Accueil');
  }
  spaces.add('Comité / Évaluateur');
  return spaces.toList(growable: false);
}

List<AppNavItem> navItemsForRoles(List<RoleAssignment> roles) {
  final roleCodes = roles.map((r) => r.role).whereType<String>().toSet();
  final items = <AppNavItem>[
    const AppNavItem(
      route: '/',
      label: StringsFr.navHome,
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
    ),
  ];

  if (roleCodes.contains('A2') || roleCodes.contains('N4') || roleCodes.contains('ADMIN')) {
    items.add(
      const AppNavItem(
        route: '/events',
        label: StringsFr.navEvents,
        icon: Icons.event_note_outlined,
        selectedIcon: Icons.event_note,
      ),
    );
  }

  if (roleCodes.contains('N1') ||
      roleCodes.contains('N2') ||
      roleCodes.contains('N3') ||
      roleCodes.contains('ADMIN')) {
    items.add(
      const AppNavItem(
        route: '/validations',
        label: StringsFr.navValidations,
        icon: Icons.verified_outlined,
        selectedIcon: Icons.verified,
      ),
    );
  }

  items.addAll(const [
    AppNavItem(
      route: '/submissions',
      label: StringsFr.navSubmissions,
      icon: Icons.article_outlined,
      selectedIcon: Icons.article,
    ),
    AppNavItem(
      route: '/reviews',
      label: StringsFr.navReviews,
      icon: Icons.rate_review_outlined,
      selectedIcon: Icons.rate_review,
    ),
    AppNavItem(
      route: '/chair',
      label: StringsFr.navChair,
      icon: Icons.gavel_outlined,
      selectedIcon: Icons.gavel,
    ),
  ]);

  if (roleCodes.contains('ATS') ||
      roleCodes.contains('A3') ||
      roleCodes.contains('A2') ||
      roleCodes.contains('N4')) {
    items.add(
      const AppNavItem(
        route: '/checkin',
        label: StringsFr.navCheckin,
        icon: Icons.qr_code_scanner_outlined,
        selectedIcon: Icons.qr_code_scanner,
      ),
    );
  }

  items.add(
    const AppNavItem(
      route: '/notifications',
      label: StringsFr.navNotifications,
      icon: Icons.notifications_outlined,
      selectedIcon: Icons.notifications,
    ),
  );

  if (Env.isDemo) {
    items.add(
      const AppNavItem(
        route: '/demo-mailbox',
        label: StringsFr.navDemoMailbox,
        icon: Icons.mark_email_read_outlined,
        selectedIcon: Icons.mark_email_read,
      ),
    );
  }

  return items;
}
