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
import '../events/events_providers.dart';

class DemoMailboxScreen extends ConsumerWidget {
  const DemoMailboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final mailAsync = ref.watch(demoMailboxProvider);

    return AppScaffold(
      title: StringsFr.navDemoMailbox,
      currentRoute: '/demo-mailbox',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: mailAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(demoMailboxProvider),
          ),
          data: (emails) {
            if (emails.isEmpty) {
              return const EmptyView(message: StringsFr.demoMailboxEmpty);
            }
            return ResponsiveTable<DemoMailboxItem>(
              items: emails,
              columns: [
                ResponsiveColumn(
                  label: 'Destinataire',
                  cellBuilder: (_, m) => Text('${m.recipientName}\n${m.recipientEmail}'),
                ),
                ResponsiveColumn(
                  label: 'Objet',
                  cellBuilder: (_, m) => Text(m.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                ResponsiveColumn(
                  label: 'Contenu',
                  cellBuilder: (_, m) => Text(m.body),
                ),
                ResponsiveColumn(
                  label: 'Date',
                  cellBuilder: (_, m) => Text(AppFormatters.formatDateTime(m.createdAt)),
                ),
                ResponsiveColumn(
                  label: StringsFr.actions,
                  cellBuilder: (ctx, m) {
                    final token = m.payload['token'] as String?;
                    if (token == null || token.isEmpty) return const SizedBox.shrink();
                    return FilledButton(
                      onPressed: () => ctx.go('/invite?token=$token'),
                      child: const Text(StringsFr.openInviteAction),
                    );
                  },
                ),
              ],
              cardBuilder: (ctx, m) {
                final token = m.payload['token'] as String?;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${m.recipientName} (${m.recipientEmail})',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(m.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(m.body),
                    if (token != null && token.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: () => ctx.go('/invite?token=$token'),
                        child: const Text(StringsFr.openInviteAction),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
