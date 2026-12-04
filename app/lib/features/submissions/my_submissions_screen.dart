import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../data/models/role_assignment.dart';
import '../../data/models/submission_models.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/responsive_table.dart';
import '../../shared/status_chip.dart';
import 'submissions_providers.dart';

class MySubmissionsScreen extends ConsumerWidget {
  const MySubmissionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final subsAsync = ref.watch(mySubmissionsProvider);

    return AppScaffold(
      title: StringsFr.navSubmissions,
      currentRoute: '/submissions',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/submissions/new'),
        icon: const Icon(Icons.upload_file),
        label: const Text(StringsFr.submitPaperAction),
      ),
      body: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: subsAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(mySubmissionsProvider),
          ),
          data: (subs) {
            if (subs.isEmpty) {
              return EmptyView(
                message: StringsFr.mySubmissionsEmpty,
                action: FilledButton.icon(
                  onPressed: () => context.go('/submissions/new'),
                  icon: const Icon(Icons.upload_file),
                  label: const Text(StringsFr.submitPaperAction),
                ),
              );
            }

            return ResponsiveTable<MySubmissionItem>(
              items: subs,
              columns: [
                ResponsiveColumn(label: 'Numéro', cellBuilder: (_, s) => Text(s.number)),
                ResponsiveColumn(
                  label: 'Article',
                  cellBuilder: (_, s) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(s.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(s.eventTitle, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                ResponsiveColumn(
                  label: 'Date',
                  cellBuilder: (_, s) => Text(AppFormatters.formatDate(s.createdAt)),
                ),
                ResponsiveColumn(
                  label: 'Statut',
                  cellBuilder: (_, s) => StatusChip(status: s.status),
                ),
                ResponsiveColumn(
                  label: StringsFr.actions,
                  cellBuilder: (ctx, s) => s.reportReleasedAt != null
                      ? OutlinedButton(
                          onPressed: () => _showReportDialog(ctx, ref, s.id),
                          child: const Text(StringsFr.viewReportAction),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
              cardBuilder: (ctx, s) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          s.number,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusChip(status: s.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(s.title, style: Theme.of(ctx).textTheme.titleMedium),
                  Text(s.eventTitle),
                  if (s.reportReleasedAt != null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => _showReportDialog(ctx, ref, s.id),
                      child: const Text(StringsFr.viewReportAction),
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

  Future<void> _showReportDialog(BuildContext context, WidgetRef ref, String submissionId) async {
    final report = await ref.read(authorReviewsProvider(submissionId).future);
    if (!context.mounted) return;
    final reviews = (report['reviews'] as List<dynamic>? ?? const []);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${report['number']} — Rapport anonymisé'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Décision : ${report['decision'] ?? '-'}'),
              if (report['average_score'] != null)
                Text('Score moyen : ${report['average_score']} / 10'),
              if ((report['decision_comment'] as String? ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 6),
                  child: Text('Motif / Commentaire comité : ${report['decision_comment']}'),
                ),
              const Divider(height: 20),
              ...reviews.map((raw) {
                final rv = Map<String, dynamic>.from(raw as Map);
                return Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${rv['reviewer_label']} — ${rv['overall_score']}/10',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(rv['comment_to_authors'] as String? ?? ''),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text(StringsFr.close)),
        ],
      ),
    );
  }
}
