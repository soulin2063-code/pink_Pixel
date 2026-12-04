import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../data/models/event_models.dart';
import '../../data/models/role_assignment.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/responsive_table.dart';
import '../../shared/status_chip.dart';
import '../events/events_providers.dart';

class ValidationInboxScreen extends ConsumerWidget {
  const ValidationInboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final inboxAsync = ref.watch(validationInboxProvider);

    return AppScaffold(
      title: StringsFr.navValidations,
      currentRoute: '/validations',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: inboxAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(validationInboxProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyView(message: StringsFr.validationInboxEmpty);
            }

            return ResponsiveTable<ValidationInboxItem>(
              items: items,
              onTap: (item) => context.go('/validations/${item.id}', extra: item),
              columns: [
                ResponsiveColumn(
                  label: 'Manifestation',
                  cellBuilder: (_, item) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(item.titleFr, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(item.institutionName, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                ResponsiveColumn(
                  label: 'Organisateur',
                  cellBuilder: (_, item) => Text(item.organizerName),
                ),
                ResponsiveColumn(
                  label: 'Budget',
                  cellBuilder: (_, item) => Text(
                    AppFormatters.formatDzd(item.allocatedBudget ?? item.plannedBudget),
                  ),
                ),
                ResponsiveColumn(
                  label: 'Statut',
                  cellBuilder: (_, item) => StatusChip(status: item.status),
                ),
                ResponsiveColumn(
                  label: StringsFr.actions,
                  cellBuilder: (_, item) => TextButton(
                    onPressed: () => context.go('/validations/${item.id}', extra: item),
                    child: const Text(StringsFr.openFile),
                  ),
                ),
              ],
              cardBuilder: (ctx, item) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item.titleFr,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusChip(status: item.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('${item.institutionName} • ${item.organizerName}'),
                  Text(AppFormatters.formatDzd(item.allocatedBudget ?? item.plannedBudget)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => context.go('/validations/${item.id}', extra: item),
                    child: const Text(StringsFr.openFile),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
