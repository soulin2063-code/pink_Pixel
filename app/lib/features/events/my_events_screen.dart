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
import 'events_providers.dart';

class MyEventsScreen extends ConsumerWidget {
  const MyEventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final eventsAsync = ref.watch(myEventsProvider);

    return AppScaffold(
      title: StringsFr.navEvents,
      currentRoute: '/events',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/events/new'),
        icon: const Icon(Icons.add),
        label: const Text(StringsFr.create),
      ),
      body: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: eventsAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(myEventsProvider),
          ),
          data: (events) {
            if (events.isEmpty) {
              return EmptyView(
                message: StringsFr.myEventsEmpty,
                action: FilledButton.icon(
                  onPressed: () => context.go('/events/new'),
                  icon: const Icon(Icons.add),
                  label: const Text(StringsFr.create),
                ),
              );
            }

            return ResponsiveTable<EventItem>(
              items: events,
              onTap: (ev) => context.go('/events/${ev.id}'),
              columns: [
                ResponsiveColumn(
                  label: 'Titre',
                  cellBuilder: (ctx, ev) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(ev.titleFr, style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (ev.status == 'returned' && ev.latestReturnReason != null)
                        Text(
                          '${StringsFr.returnReasonBanner} ${ev.latestReturnReason}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
                ResponsiveColumn(
                  label: 'Type',
                  cellBuilder: (_, ev) => Text(ev.eventTypeFr),
                ),
                ResponsiveColumn(
                  label: 'Dates',
                  cellBuilder: (_, ev) => Text(AppFormatters.formatDate(ev.startsAt)),
                ),
                ResponsiveColumn(
                  label: 'Budget',
                  cellBuilder: (_, ev) => Text(
                    AppFormatters.formatDzd(ev.allocatedBudget ?? ev.plannedBudget),
                  ),
                ),
                ResponsiveColumn(
                  label: 'Statut',
                  cellBuilder: (_, ev) => StatusChip(status: ev.status),
                ),
                ResponsiveColumn(
                  label: StringsFr.actions,
                  cellBuilder: (ctx, ev) => Wrap(
                    spacing: 6,
                    children: [
                      if (ev.status == 'draft' || ev.status == 'returned')
                        TextButton(
                          onPressed: () => context.go('/events/${ev.id}/edit', extra: ev),
                          child: const Text(StringsFr.edit),
                        ),
                      TextButton(
                        onPressed: () => context.go('/events/${ev.id}/committee'),
                        child: const Text(StringsFr.navCommittee),
                      ),
                      if (ev.status == 'approved') ...[
                        TextButton(
                          onPressed: () => context.go('/events/${ev.id}/call'),
                          child: const Text('Appel'),
                        ),
                        TextButton(
                          onPressed: () => context.go('/events/${ev.id}/control'),
                          child: const Text('Pilotage'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              cardBuilder: (ctx, ev) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          ev.titleFr,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusChip(status: ev.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('${ev.eventTypeFr} • ${AppFormatters.formatDate(ev.startsAt)}'),
                  Text('${ev.venue} • ${AppFormatters.formatDzd(ev.allocatedBudget ?? ev.plannedBudget)}'),
                  if (ev.status == 'returned' && ev.latestReturnReason != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsetsDirectional.all(8),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${StringsFr.returnReasonBanner} ${ev.latestReturnReason}',
                        style: TextStyle(color: Theme.of(ctx).colorScheme.onErrorContainer),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (ev.status == 'draft' || ev.status == 'returned')
                        OutlinedButton(
                          onPressed: () => context.go('/events/${ev.id}/edit', extra: ev),
                          child: const Text(StringsFr.edit),
                        ),
                      OutlinedButton(
                        onPressed: () => context.go('/events/${ev.id}/committee'),
                        child: const Text(StringsFr.navCommittee),
                      ),
                      if (ev.status == 'approved') ...[
                        OutlinedButton(
                          onPressed: () => context.go('/events/${ev.id}/call'),
                          child: const Text('Appel'),
                        ),
                        OutlinedButton(
                          onPressed: () => context.go('/events/${ev.id}/control'),
                          child: const Text('Pilotage'),
                        ),
                      ],
                    ],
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
