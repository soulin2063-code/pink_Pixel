import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth_provider.dart';
import '../../core/formatters.dart';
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

class ReviewerSubmissionsScreen extends ConsumerWidget {
  const ReviewerSubmissionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final itemsAsync = ref.watch(reviewerSubmissionsProvider);

    return AppScaffold(
      title: StringsFr.navReviews,
      currentRoute: '/reviews',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: itemsAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(reviewerSubmissionsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyView(message: StringsFr.reviewerEmpty);
            }

            return ResponsiveTable<ReviewerSubmissionItem>(
              items: items,
              onTap: (item) => context.go('/reviews/${item.assignmentId}', extra: item),
              columns: [
                ResponsiveColumn(label: 'Numéro', cellBuilder: (_, i) => Text(i.submissionNumber)),
                ResponsiveColumn(
                  label: 'Article (anonymisé)',
                  cellBuilder: (_, i) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(i.themeTitle ?? i.eventTitle, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                ResponsiveColumn(
                  label: 'Échéance',
                  cellBuilder: (_, i) =>
                      Text(i.dueAt != null ? AppFormatters.formatDate(i.dueAt!) : '-'),
                ),
                ResponsiveColumn(
                  label: 'Statut',
                  cellBuilder: (_, i) => StatusChip(
                    status: i.assignmentStatus == 'submitted' ? 'accepted' : 'under_review',
                    customLabel: i.assignmentStatus == 'submitted'
                        ? 'Évaluation soumise (${i.myOverallScore ?? '-'}/10)'
                        : 'À évaluer',
                  ),
                ),
                ResponsiveColumn(
                  label: StringsFr.actions,
                  cellBuilder: (_, i) => FilledButton(
                    onPressed: () => context.go('/reviews/${i.assignmentId}', extra: i),
                    child: const Text('Évaluer'),
                  ),
                ),
              ],
              cardBuilder: (_, i) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          i.submissionNumber,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusChip(
                        status: i.assignmentStatus == 'submitted' ? 'accepted' : 'under_review',
                        customLabel: i.assignmentStatus == 'submitted' ? 'Soumise' : 'À évaluer',
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => context.go('/reviews/${i.assignmentId}', extra: i),
                    child: const Text('Ouvrir'),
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

class ReviewFormScreen extends ConsumerStatefulWidget {
  const ReviewFormScreen({
    super.key,
    required this.assignmentId,
    this.item,
  });

  final String assignmentId;
  final ReviewerSubmissionItem? item;

  @override
  ConsumerState<ReviewFormScreen> createState() => _ReviewFormScreenState();
}

class _ReviewFormScreenState extends ConsumerState<ReviewFormScreen> {
  final Map<String, double> _scores = {};
  final _commentAuthorsCtrl = TextEditingController();
  final _confidentialCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final it = widget.item;
    if (it != null) {
      _commentAuthorsCtrl.text = it.myCommentToAuthors ?? '';
      _confidentialCtrl.text = it.myConfidentialComment ?? '';
      it.myScores?.forEach((k, v) {
        if (v is num) _scores[k] = v.toDouble();
      });
    }
  }

  @override
  void dispose() {
    _commentAuthorsCtrl.dispose();
    _confidentialCtrl.dispose();
    super.dispose();
  }

  double _computePreview(List<ReviewCriterionItem> criteria) {
    if (criteria.isEmpty) return 0;
    double sum = 0;
    double weight = 0;
    for (final c in criteria) {
      sum += (_scores[c.id] ?? 5.0) * c.weight;
      weight += c.weight;
    }
    return weight == 0 ? 0 : sum / weight;
  }

  Future<void> _openPdf(String fileId) async {
    try {
      final url = await ref.read(submissionsRepositoryProvider).getSignedFileUrl(fileId);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  Future<void> _submit(List<ReviewCriterionItem> criteria) async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final payload = {
        for (final c in criteria) c.id: _scores[c.id] ?? 5.0,
      };
      await ref.read(submissionsRepositoryProvider).submitReview(
            assignmentId: widget.assignmentId,
            scores: payload,
            commentToAuthors: _commentAuthorsCtrl.text.trim(),
            confidentialComment: _confidentialCtrl.text.trim(),
          );
      ref.invalidate(reviewerSubmissionsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Évaluation enregistrée et verrouillée.')),
        );
        context.go('/reviews');
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final item = widget.item;
    if (item == null) {
      return AppScaffold(
        title: StringsFr.navReviews,
        currentRoute: '/reviews',
        navItems: navItemsForRoles(roles),
        onNavigate: (r) => context.go(r),
        body: const EmptyView(message: 'Affectation introuvable.'),
      );
    }

    final criteriaAsync = ref.watch(reviewCriteriaProvider(item.eventId));
    final locked = item.assignmentStatus == 'submitted';

    return AppScaffold(
      title: '${item.submissionNumber} — Évaluation',
      currentRoute: '/reviews',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: criteriaAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorView(
          message: err.toString(),
          onRetry: () => ref.invalidate(reviewCriteriaProvider(item.eventId)),
        ),
        data: (criteria) {
          for (final c in criteria) {
            _scores.putIfAbsent(c.id, () => 5.0);
          }
          final preview = _computePreview(criteria);

          return SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        Text(item.abstractText),
                        if (item.anonymizedFileId != null) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => _openPdf(item.anonymizedFileId!),
                            icon: const Icon(Icons.picture_as_pdf),
                            label: const Text(StringsFr.openAnonymizedPdf),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${StringsFr.overallPreviewLabel} : ${preview.toStringAsFixed(2)} / 10',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 12),
                        ...criteria.map((c) {
                          final val = _scores[c.id] ?? 5.0;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${c.label} (${c.weight}%) : ${val.toStringAsFixed(1)} / 10'),
                              Slider(
                                value: val,
                                min: 0,
                                max: 10,
                                divisions: 20,
                                label: val.toStringAsFixed(1),
                                onChanged: locked ? null : (v) => setState(() => _scores[c.id] = v),
                              ),
                            ],
                          );
                        }),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _commentAuthorsCtrl,
                          enabled: !locked,
                          maxLines: 3,
                          decoration: const InputDecoration(labelText: StringsFr.commentToAuthorsLabel),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confidentialCtrl,
                          enabled: !locked,
                          maxLines: 2,
                          decoration:
                              const InputDecoration(labelText: StringsFr.confidentialCommentLabel),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        ],
                        if (!locked) ...[
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _submitting ? null : () => _submit(criteria),
                            child: const Text(StringsFr.submitReviewAction),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
