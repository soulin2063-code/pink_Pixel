import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../data/models/event_models.dart';
import '../../data/models/role_assignment.dart';
import '../../data/repositories/events_repository.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/responsive_table.dart';
import '../../shared/status_chip.dart';
import '../events/events_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final notifAsync = ref.watch(myNotificationsProvider);

    return AppScaffold(
      title: StringsFr.navNotifications,
      currentRoute: '/notifications',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: notifAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(myNotificationsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyView(message: StringsFr.notificationsEmpty);
            }
            return ResponsiveTable<AppNotificationItem>(
              items: items,
              columns: [
                ResponsiveColumn(
                  label: 'Titre',
                  cellBuilder: (_, n) => Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                ResponsiveColumn(
                  label: 'Message',
                  cellBuilder: (_, n) => Text(n.body),
                ),
                ResponsiveColumn(
                  label: 'Date',
                  cellBuilder: (_, n) => Text(AppFormatters.formatDateTime(n.createdAt)),
                ),
                ResponsiveColumn(
                  label: StringsFr.actions,
                  cellBuilder: (_, n) => n.readAt != null
                      ? const StatusChip(status: 'closed', customLabel: 'Lu')
                      : OutlinedButton(
                          onPressed: () async {
                            await ref.read(eventsRepositoryProvider).markNotificationRead(n.id);
                            ref.invalidate(myNotificationsProvider);
                          },
                          child: const Text(StringsFr.markAsRead),
                        ),
                ),
              ],
              cardBuilder: (_, n) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(n.body),
                  const SizedBox(height: 6),
                  Text(AppFormatters.formatDateTime(n.createdAt)),
                  if (n.readAt == null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () async {
                        await ref.read(eventsRepositoryProvider).markNotificationRead(n.id);
                        ref.invalidate(myNotificationsProvider);
                      },
                      child: const Text(StringsFr.markAsRead),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
