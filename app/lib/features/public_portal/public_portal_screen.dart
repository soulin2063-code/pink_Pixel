import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth_provider.dart';
import '../../core/design_tokens.g.dart';
import '../../core/env.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/status_chip.dart';

class PublicEventSummary {
  const PublicEventSummary({
    required this.id,
    required this.slug,
    required this.titleFr,
    required this.eventTypeFr,
    required this.institutionName,
    required this.venue,
    required this.startsAt,
    required this.endsAt,
    required this.callStatus,
    required this.registrationStatus,
    required this.phase,
    required this.hasCallForPapers,
    this.coverImageUrl,
  });

  final String id;
  final String slug;
  final String titleFr;
  final String eventTypeFr;
  final String institutionName;
  final String venue;
  final DateTime startsAt;
  final DateTime endsAt;
  final String callStatus;
  final String registrationStatus;
  final String phase;
  final bool hasCallForPapers;
  final String? coverImageUrl;

  factory PublicEventSummary.fromMap(Map<String, dynamic> map) {
    return PublicEventSummary(
      id: map['id'] as String,
      slug: map['slug'] as String,
      titleFr: map['title_fr'] as String,
      eventTypeFr: map['event_type_fr'] as String? ?? '',
      institutionName: map['institution_name'] as String? ?? '',
      venue: map['venue'] as String? ?? '',
      startsAt: DateTime.parse(map['starts_at'] as String),
      endsAt: DateTime.parse(map['ends_at'] as String),
      callStatus: map['call_status'] as String? ?? 'not_open',
      registrationStatus: map['registration_status'] as String? ?? 'not_open',
      phase: map['phase'] as String? ?? 'upcoming',
      hasCallForPapers: map['has_call_for_papers'] as bool? ?? false,
      coverImageUrl: map['cover_image_url'] as String?,
    );
  }
}

class PublicEventPopularity {
  const PublicEventPopularity({
    required this.eventId,
    required this.paidRegistrationCount,
    required this.acceptedSubmissionCount,
  });

  final String eventId;
  final int paidRegistrationCount;
  final int acceptedSubmissionCount;

  factory PublicEventPopularity.fromMap(Map<String, dynamic> map) {
    return PublicEventPopularity(
      eventId: map['event_id'] as String,
      paidRegistrationCount:
          (map['paid_registration_count'] as num?)?.toInt() ?? 0,
      acceptedSubmissionCount:
          (map['accepted_submission_count'] as num?)?.toInt() ?? 0,
    );
  }
}

final publicEventsFeedProvider = FutureProvider<List<PublicEventSummary>>((
  ref,
) async {
  final client = ref.watch(supabaseClientProvider);
  final res = await client
      .from('v_public_events')
      .select(
        'id, slug, title_fr, event_type_fr, institution_name, venue, '
        'starts_at, ends_at, call_status, registration_status, phase, '
        'has_call_for_papers, cover_image_url',
      )
      .order('starts_at');
  final rows = res as List<dynamic>;
  return rows
      .map(
        (e) => PublicEventSummary.fromMap(Map<String, dynamic>.from(e as Map)),
      )
      .toList(growable: false);
});

final publicEventPopularityProvider =
    FutureProvider<List<PublicEventPopularity>>((ref) async {
      final client = ref.watch(supabaseClientProvider);
      final rows = await client
          .from('v_public_event_popularity')
          .select(
            'event_id, paid_registration_count, accepted_submission_count',
          );
      return (rows as List<dynamic>)
          .map(
            (row) => PublicEventPopularity.fromMap(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList(growable: false);
    });

class PublicPortalScreen extends ConsumerWidget {
  const PublicPortalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authStateProvider).valueOrNull;
    final feedAsync = ref.watch(publicEventsFeedProvider);
    final theme = Theme.of(context);
    final base = Env.effectivePublicBaseUrl;
    final isCompact = MediaQuery.sizeOf(context).width < 560;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: AlignmentDirectional.center,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'R6',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (!isCompact)
              const Expanded(
                child: Text(
                  StringsFr.appTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: StringsFr.myRegistrationTitle,
            onPressed: () => context.go('/registration'),
            icon: const Icon(Icons.badge_outlined),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(
              onPressed: () => context.go(session == null ? '/login' : '/'),
              child: Text(
                session == null ? StringsFr.signInButton : 'Mon espace',
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: feedAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: Env.supabaseAnonKey.isEmpty
                ? 'Configuration manquante : lancez avec --dart-define-from-file=../.env.hosted'
                : err.toString(),
            onRetry: () => ref.invalidate(publicEventsFeedProvider),
          ),
          data: (events) {
            final popularityAsync = ref.watch(publicEventPopularityProvider);
            final popularity =
                popularityAsync.valueOrNull ?? const <PublicEventPopularity>[];
            final popularityById = {
              for (final item in popularity) item.eventId: item,
            };
            final upcoming = events
                .where((e) => e.phase != 'ended')
                .toList(growable: false);
            final past = events
                .where((e) => e.phase == 'ended')
                .toList(growable: false);
            final popular = [...events]
              ..sort(
                (a, b) => (popularityById[b.id]?.paidRegistrationCount ?? 0)
                    .compareTo(
                      popularityById[a.id]?.paidRegistrationCount ?? 0,
                    ),
              );

            return SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 24, 16, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: DesignTokens.contentPublic,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsetsDirectional.all(24),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: AlignmentDirectional.topStart,
                            end: AlignmentDirectional.bottomEnd,
                            colors: [
                              theme.colorScheme.primary,
                              DesignTokens.primaryDark,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(
                            DesignTokens.radiusCard,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PORTAIL UNIVERSITAIRE',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.onPrimary.withValues(
                                  alpha: 0.8,
                                ),
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              StringsFr.publicPortalTitle,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              StringsFr.appSubtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onPrimary.withValues(
                                  alpha: 0.85,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Manifestations à venir (${upcoming.length})',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (upcoming.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsetsDirectional.all(16),
                            child: Text(StringsFr.publicUpcomingEmpty),
                          ),
                        )
                      else
                        ...upcoming.map(
                          (ev) => _PublicEventCard(
                            ev: ev,
                            publicBase: base,
                            isSignedIn: session != null,
                            popularity: popularityById[ev.id],
                          ),
                        ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Les plus populaires',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (popularityAsync.isLoading)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (popularityAsync.hasError)
                        ErrorView(
                          message:
                              'Les statistiques sont momentanément indisponibles.',
                          onRetry: () =>
                              ref.invalidate(publicEventPopularityProvider),
                        )
                      else if (popular.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsetsDirectional.all(16),
                            child: Text(
                              'Aucune manifestation publiée pour le moment.',
                            ),
                          ),
                        )
                      else
                        ...popular
                            .take(3)
                            .map(
                              (ev) => _PublicEventCard(
                                ev: ev,
                                publicBase: base,
                                isSignedIn: session != null,
                                popularity: popularityById[ev.id],
                              ),
                            ),
                      const SizedBox(height: 24),
                      Text(
                        '${StringsFr.publicPastHeading} (${past.length})',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (past.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsetsDirectional.all(16),
                            child: Text(StringsFr.publicPastEmpty),
                          ),
                        )
                      else
                        ...past.map(
                          (ev) => _PublicEventCard(
                            ev: ev,
                            publicBase: base,
                            isSignedIn: session != null,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PublicEventCard extends StatelessWidget {
  const _PublicEventCard({
    required this.ev,
    required this.publicBase,
    required this.isSignedIn,
    this.popularity,
  });

  final PublicEventSummary ev;
  final String publicBase;
  final bool isSignedIn;
  final PublicEventPopularity? popularity;

  @override
  Widget build(BuildContext context) {
    final eventUrl =
        '$publicBase/web-public/event.html?slug=${Uri.encodeComponent(ev.slug)}';
    final registerUrl =
        '$publicBase/web-public/register.html?slug=${Uri.encodeComponent(ev.slug)}';

    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsetsDirectional.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = constraints.maxWidth >= 640;
          final media = _EventMedia(imageUrl: ev.coverImageUrl);
          final details = Padding(
            padding: const EdgeInsetsDirectional.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusChip(
                      status: ev.phase == 'ended' ? 'ended' : 'approved',
                      customLabel: ev.phase == 'ended'
                          ? StringsFr.statusEnded
                          : ev.eventTypeFr,
                    ),
                    if (popularity != null)
                      Text(
                        '${popularity!.paidRegistrationCount} inscriptions',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  ev.titleFr,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text('${ev.institutionName} • ${ev.venue}'),
                const SizedBox(height: 4),
                Text(
                  '${AppFormatters.formatDate(ev.startsAt)} — ${AppFormatters.formatDate(ev.endsAt)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (ev.phase != 'ended' &&
                    (ev.registrationStatus == 'open' ||
                        (ev.hasCallForPapers && ev.callStatus == 'open'))) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (ev.registrationStatus == 'open')
                        FilledButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(registerUrl),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.how_to_reg),
                          label: const Text("S'inscrire"),
                        ),
                      if (ev.hasCallForPapers && ev.callStatus == 'open')
                        OutlinedButton.icon(
                          onPressed: () {
                            if (isSignedIn) {
                              context.go('/submissions/new');
                            } else {
                              final next = Uri.encodeComponent(
                                '/submissions/new',
                              );
                              context.go('/login?next=$next');
                            }
                          },
                          icon: const Icon(Icons.upload_file_outlined),
                          label: const Text('Soumettre un article'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(eventUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Plus de détails'),
                ),
              ],
            ),
          );
          if (!horizontal) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [media, details],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: constraints.maxWidth * 0.44, child: media),
              Expanded(child: details),
            ],
          );
        },
      ),
    );
  }
}

class _EventMedia extends StatelessWidget {
  const _EventMedia({required this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      height: 180,
      color: Theme.of(context).colorScheme.primaryContainer,
      alignment: AlignmentDirectional.center,
      child: Icon(
        Icons.account_balance_outlined,
        size: 48,
        color: Theme.of(context).colorScheme.primary,
      ),
    );

    if (imageUrl == null || imageUrl!.isEmpty) return placeholder;
    return Image.network(
      imageUrl!,
      height: 180,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}
