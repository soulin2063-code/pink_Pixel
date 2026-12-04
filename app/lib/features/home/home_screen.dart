import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/strings_fr.dart';
import '../../data/models/role_assignment.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/responsive_table.dart';
import '../../shared/status_chip.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rolesAsync = ref.watch(myRolesProvider);
    final selectedSpace = ref.watch(activeSpaceProvider);

    return rolesAsync.when(
      loading: () => AppScaffold(
        title: StringsFr.homeWelcome,
        currentRoute: '/',
        navItems: const [],
        onNavigate: (r) => context.go(r),
        onSignOut: () => ref.read(authRepositoryProvider).signOut(),
        body: const LoadingView(),
      ),
      error: (err, _) => AppScaffold(
        title: StringsFr.homeWelcome,
        currentRoute: '/',
        navItems: const [],
        onNavigate: (r) => context.go(r),
        onSignOut: () => ref.read(authRepositoryProvider).signOut(),
        body: ErrorView(
          message: err.toString(),
          onRetry: () => ref.invalidate(myRolesProvider),
        ),
      ),
      data: (roles) {
        final navItems = navItemsForRoles(roles);
        final spaces = availableSpacesForRoles(roles);
        final userName = roles.isNotEmpty ? roles.first.fullName : null;
        final activeRoles = roles.where((r) => r.role != null).toList(growable: false);

        return AppScaffold(
          title: StringsFr.homeWelcome,
          currentRoute: '/',
          navItems: navItems,
          userLabel: userName,
          availableSpaces: spaces,
          selectedSpace: selectedSpace ?? (spaces.isNotEmpty ? spaces.first : null),
          onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
          onNavigate: (r) => context.go(r),
          onSignOut: () => ref.read(authRepositoryProvider).signOut(),
          body: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  userName ?? StringsFr.appTitle,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  StringsFr.appSubtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 20),
                Text(
                  StringsFr.homeRolesTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 12),
                if (activeRoles.isEmpty)
                  const EmptyView(message: StringsFr.homeNoRoles)
                else
                  ResponsiveTable<RoleAssignment>(
                    shrinkWrap: true,
                    items: activeRoles,
                    columns: [
                      ResponsiveColumn(
                        label: 'Rôle',
                        cellBuilder: (ctx, item) => StatusChip(
                          status: 'approved',
                          customLabel: item.role ?? '-',
                        ),
                      ),
                      ResponsiveColumn(
                        label: 'Portée',
                        cellBuilder: (ctx, item) => Text(
                          item.institutionName ?? StringsFr.scopeGlobal,
                        ),
                      ),
                    ],
                    cardBuilder: (ctx, item) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusChip(
                          status: 'approved',
                          customLabel: item.role ?? '-',
                        ),
                        const SizedBox(height: 8),
                        Text(item.institutionName ?? StringsFr.scopeGlobal),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ModulePlaceholderScreen extends ConsumerWidget {
  const ModulePlaceholderScreen({
    super.key,
    required this.title,
    required this.route,
  });

  final String title;
  final String route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final navItems = navItemsForRoles(roles);
    final spaces = availableSpacesForRoles(roles);
    final userName = roles.isNotEmpty ? roles.first.fullName : null;

    return AppScaffold(
      title: title,
      currentRoute: route,
      navItems: navItems,
      userLabel: userName,
      availableSpaces: spaces,
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: EmptyView(
        title: title,
        message: StringsFr.moduleUnderConstruction,
        icon: Icons.construction_outlined,
      ),
    );
  }
}
