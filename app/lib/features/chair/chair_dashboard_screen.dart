import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/strings_fr.dart';
import '../../data/models/role_assignment.dart';
import '../../data/models/submission_models.dart';
import '../../data/repositories/submissions_repository.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/responsive_table.dart';
import '../../shared/status_chip.dart';
import '../submissions/submissions_providers.dart';

class ChairDashboardScreen extends ConsumerStatefulWidget {
  const ChairDashboardScreen({super.key});

  @override
  ConsumerState<ChairDashboardScreen> createState() =>
      _ChairDashboardScreenState();
}

class _ChairDashboardScreenState extends ConsumerState<ChairDashboardScreen> {
  String? _selectedEventId;
  String? _statusMsg;

  Future<void> _runAction(Future<void> Function() fn, String successMsg) async {
    try {
      await fn();
      if (_selectedEventId != null) {
        ref.invalidate(chairDashboardProvider(_selectedEventId!));
      }
      ref.invalidate(myChairEventsProvider);
      setState(() => _statusMsg = successMsg);
    } catch (e) {
      setState(() => _statusMsg = e.toString());
    }
  }

  Future<void> _showManualAssignDialog(ChairSubmissionRow row) async {
    final reviewers = await ref.read(
      eventReviewersProvider(_selectedEventId!).future,
    );
    if (!mounted) return;
    String? pickedId = reviewers.isNotEmpty ? reviewers.first.memberId : null;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('${StringsFr.manualAssignAction} — ${row.number}'),
          content: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: pickedId,
            items: reviewers
                .map(
                  (r) => DropdownMenuItem(
                    value: r.memberId,
                    child: Text(
                      '${r.fullName} (${r.affiliationText})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(growable: false),
            onChanged: (v) => setLocal(() => pickedId = v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(StringsFr.cancel),
            ),
            FilledButton(
              onPressed: pickedId == null
                  ? null
                  : () async {
                      Navigator.of(ctx).pop();
                      await _runAction(
                        () => ref
                            .read(submissionsRepositoryProvider)
                            .manualAssign(
                              submissionId: row.submissionId,
                              memberId: pickedId!,
                            ),
                        'Évaluateur affecté.',
                      );
                    },
              child: const Text(StringsFr.confirm),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDecideDialog(ChairSubmissionRow row) async {
    String decision = 'accepted';
    final commentCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('${StringsFr.decideAction} — ${row.number}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: decision,
                items: const [
                  DropdownMenuItem(
                    value: 'accepted',
                    child: Text(StringsFr.statusAccepted),
                  ),
                  DropdownMenuItem(
                    value: 'minor_revision',
                    child: Text(StringsFr.statusMinorRevision),
                  ),
                  DropdownMenuItem(
                    value: 'rejected',
                    child: Text(StringsFr.statusRejected),
                  ),
                ],
                onChanged: (v) => setLocal(() => decision = v ?? 'accepted'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Commentaire de décision',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(StringsFr.cancel),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _runAction(
                  () => ref
                      .read(submissionsRepositoryProvider)
                      .decideSubmission(
                        submissionId: row.submissionId,
                        decision: decision,
                        comment: commentCtrl.text.trim(),
                      ),
                  'Décision enregistrée ($decision).',
                );
              },
              child: const Text(StringsFr.confirm),
            ),
          ],
        ),
      ),
    );
    commentCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roles =
        ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final eventsAsync = ref.watch(myChairEventsProvider);

    return AppScaffold(
      title: StringsFr.navChair,
      currentRoute: '/chair',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: eventsAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(myChairEventsProvider),
          ),
          data: (events) {
            if (events.isEmpty) {
              return const EmptyView(
                message: 'Aucune manifestation sous votre présidence.',
              );
            }
            _selectedEventId ??= events.first.id;
            final current = events.firstWhere(
              (e) => e.id == _selectedEventId,
              orElse: () => events.first,
            );
            final rowsAsync = ref.watch(chairDashboardProvider(current.id));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: current.id,
                  decoration: const InputDecoration(labelText: 'Manifestation'),
                  items: events
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.id,
                          child: Text(
                            e.titleFr,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) => setState(() => _selectedEventId = v),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _runAction(
                        () => ref
                            .read(submissionsRepositoryProvider)
                            .confirmAllAnonymized(current.id),
                        'Toutes les copies anonymisées ont été confirmées.',
                      ),
                      child: const Text(StringsFr.confirmAllAnonAction),
                    ),
                    if (current.callStatus == 'open')
                      FilledButton(
                        onPressed: () => _runAction(
                          () => ref
                              .read(submissionsRepositoryProvider)
                              .closeCall(
                                eventId: current.id,
                                confirmAllAnonymized: false,
                              ),
                          'Appel clôturé et affectation automatique lancée.',
                        ),
                        child: const Text(StringsFr.closeCallNowAction),
                      ),
                    OutlinedButton(
                      onPressed: () => _runAction(
                        () => ref
                            .read(submissionsRepositoryProvider)
                            .sendReminders(current.id),
                        'Rappels envoyés aux évaluateurs en attente.',
                      ),
                      child: const Text(StringsFr.sendRemindersAction),
                    ),
                  ],
                ),
                if (_statusMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _statusMsg!,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 12),
                Expanded(
                  child: rowsAsync.when(
                    loading: () => const LoadingView(),
                    error: (err, _) => ErrorView(
                      message: err.toString(),
                      onRetry: () =>
                          ref.invalidate(chairDashboardProvider(current.id)),
                    ),
                    data: (rows) {
                      if (rows.isEmpty) {
                        return const EmptyView(message: StringsFr.chairEmpty);
                      }
                      return ResponsiveTable<ChairSubmissionRow>(
                        items: rows,
                        columns: [
                          ResponsiveColumn(
                            label: 'N°',
                            cellBuilder: (_, r) => Text(r.number),
                          ),
                          ResponsiveColumn(
                            label: 'Titre',
                            cellBuilder: (_, r) => Text(r.title),
                          ),
                          ResponsiveColumn(
                            label: 'Statut',
                            cellBuilder: (_, r) => StatusChip(status: r.status),
                          ),
                          ResponsiveColumn(
                            label: 'Éval.',
                            cellBuilder: (_, r) => Text(
                              '${r.submittedReviewsCount}/${r.assignedCount}'
                              '${r.avgOverallScore != null ? ' (${r.avgOverallScore})' : ''}',
                            ),
                          ),
                          ResponsiveColumn(
                            label: StringsFr.actions,
                            cellBuilder: (_, r) => Padding(
                              padding: const EdgeInsetsDirectional.symmetric(
                                vertical: 8,
                              ),
                              child: SizedBox(
                                width: 220,
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    if (!r.hasVerifiedAnonFile &&
                                        r.anonFileId != null)
                                      OutlinedButton(
                                        onPressed: () => _runAction(
                                          () => ref
                                              .read(
                                                submissionsRepositoryProvider,
                                              )
                                              .confirmAnonymized(
                                                r.submissionId,
                                              ),
                                          'Anonymisation confirmée (${r.number}).',
                                        ),
                                        child: const Text(
                                          StringsFr.confirmAnonAction,
                                        ),
                                      ),
                                    OutlinedButton(
                                      onPressed: () =>
                                          _showManualAssignDialog(r),
                                      child: const Text(
                                        StringsFr.manualAssignAction,
                                      ),
                                    ),
                                    if (!r.isCallerAuthor && r.decision == null)
                                      FilledButton(
                                        onPressed: () => _showDecideDialog(r),
                                        child: const Text(
                                          StringsFr.decideAction,
                                        ),
                                      ),
                                    if (!r.isCallerAuthor &&
                                        r.decision != null &&
                                        r.reportReleasedAt == null)
                                      FilledButton(
                                        onPressed: () => _runAction(
                                          () => ref
                                              .read(
                                                submissionsRepositoryProvider,
                                              )
                                              .releaseReport(r.submissionId),
                                          'Rapport publié (${r.number}).',
                                        ),
                                        child: const Text(
                                          StringsFr.releaseReportAction,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        cardBuilder: (_, r) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    r.number,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusChip(status: r.status),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              r.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Évaluations : ${r.submittedReviewsCount}/${r.assignedCount}',
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (!r.hasVerifiedAnonFile &&
                                    r.anonFileId != null)
                                  OutlinedButton(
                                    onPressed: () => _runAction(
                                      () => ref
                                          .read(submissionsRepositoryProvider)
                                          .confirmAnonymized(r.submissionId),
                                      'Anonymisation confirmée (${r.number}).',
                                    ),
                                    child: const Text(
                                      StringsFr.confirmAnonAction,
                                    ),
                                  ),
                                OutlinedButton(
                                  onPressed: () => _showManualAssignDialog(r),
                                  child: const Text(
                                    StringsFr.manualAssignAction,
                                  ),
                                ),
                                if (!r.isCallerAuthor && r.decision == null)
                                  FilledButton(
                                    onPressed: () => _showDecideDialog(r),
                                    child: const Text(StringsFr.decideAction),
                                  ),
                                if (!r.isCallerAuthor &&
                                    r.decision != null &&
                                    r.reportReleasedAt == null)
                                  FilledButton(
                                    onPressed: () => _runAction(
                                      () => ref
                                          .read(submissionsRepositoryProvider)
                                          .releaseReport(r.submissionId),
                                      'Rapport publié (${r.number}).',
                                    ),
                                    child: const Text(
                                      StringsFr.releaseReportAction,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
