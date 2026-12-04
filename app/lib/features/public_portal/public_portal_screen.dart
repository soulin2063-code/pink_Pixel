import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth_provider.dart';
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
    );
  }
}

final publicEventsFeedProvider = FutureProvider<List<PublicEventSummary>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  final res = await client
      .from('v_public_events')
      .select(
        'id, slug, title_fr, event_type_fr, institution_name, venue, '
        'starts_at, ends_at, call_status, registration_status, phase, has_call_for_papers',
      )
      .order('starts_at');
  final rows = res as List<dynamic>;
  return rows
      .map((e) => PublicEventSummary.fromMap(Map<String, dynamic>.from(e as Map)))
      .toList(growable: false);
});

class PublicPortalScreen extends ConsumerWidget {
  const PublicPortalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authStateProvider).valueOrNull;
    final feedAsync = ref.watch(publicEventsFeedProvider);
    final theme = Theme.of(context);
    final base = Env.publicBaseUrl.replaceAll(RegExp(r'/$'), '');

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          StringsFr.appTitle,
          overflow: TextOverflow.ellipsis,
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
              child: Text(session == null ? StringsFr.signInButton : 'Mon espace'),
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
            final upcoming = events.where((e) => e.phase != 'ended').toList(growable: false);
            final past = events.where((e) => e.phase == 'ended').toList(growable: false);

            return SingleChildScrollView(
              padding: const EdgeInsetsDirectional.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        StringsFr.publicPortalTitle,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        StringsFr.appSubtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        '${StringsFr.publicUpcomingHeading} (${upcoming.length})',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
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
                          (ev) => _PublicEventCard(ev: ev, publicBase: base),
                        ),
                      const SizedBox(height: 24),
                      Text(
                        '${StringsFr.publicPastHeading} (${past.length})',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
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
                          (ev) => _PublicEventCard(ev: ev, publicBase: base),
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
  const _PublicEventCard({required this.ev, required this.publicBase});

  final PublicEventSummary ev;
  final String publicBase;

  @override
  Widget build(BuildContext context) {
    final eventUrl = '$publicBase/web-public/event.html?slug=${Uri.encodeComponent(ev.slug)}';
    final registerUrl = '$publicBase/web-public/register.html?slug=${Uri.encodeComponent(ev.slug)}';

    return Card(
      margin: const EdgeInsetsDirectional.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    ev.titleFr,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  status: ev.phase == 'ended' ? 'ended' : 'approved',
                  customLabel: ev.phase == 'ended' ? StringsFr.statusEnded : ev.eventTypeFr,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('${ev.institutionName} • ${ev.venue}'),
            Text(
              '${AppFormatters.formatDate(ev.startsAt)} — ${AppFormatters.formatDate(ev.endsAt)}',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(eventUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.public),
                  label: const Text(StringsFr.openPublicPageAction),
                ),
                if (ev.phase != 'ended' && ev.registrationStatus == 'open')
                  FilledButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse(registerUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.how_to_reg),
                    label: const Text("S'inscrire"),
                  ),
                if (ev.phase != 'ended' && ev.hasCallForPapers && ev.callStatus == 'open')
                  FilledButton.tonal(
                    onPressed: () => context.go('/login'),
                    child: const Text('Soumettre un article'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
