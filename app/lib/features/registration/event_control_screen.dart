import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth_provider.dart';
import '../../core/env.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../data/models/registration_models.dart';
import '../../data/models/role_assignment.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/responsive_table.dart';
import '../../shared/status_chip.dart';
import '../../data/repositories/submissions_repository.dart';
import '../events/events_providers.dart';
import 'registration_providers.dart';

class EventControlScreen extends ConsumerStatefulWidget {
  const EventControlScreen({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<EventControlScreen> createState() => _EventControlScreenState();
}

class _EventControlScreenState extends ConsumerState<EventControlScreen> {
  bool _busy = false;
  String? _statusMsg;

  Future<void> _runAction(Future<String> Function() fn) async {
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      final msg = await fn();
      ref.invalidate(myEventsProvider);
      ref.invalidate(eventAttendeesProvider(widget.eventId));
      ref.invalidate(eventCategoriesProvider(widget.eventId));
      if (mounted) setState(() => _statusMsg = msg);
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final eventsAsync = ref.watch(myEventsProvider);
    final categoriesAsync = ref.watch(eventCategoriesProvider(widget.eventId));
    final attendeesAsync = ref.watch(eventAttendeesProvider(widget.eventId));

    return AppScaffold(
      title: StringsFr.eventControlTitle,
      currentRoute: '/events',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(16),
        child: eventsAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(myEventsProvider),
          ),
          data: (events) {
            final ev = events.where((e) => e.id == widget.eventId).firstOrNull;
            if (ev == null) {
              return const EmptyView(message: 'Manifestation introuvable.');
            }
            final base = Env.publicBaseUrl.replaceAll(RegExp(r'/$'), '');
            final publicPageUrl = '$base/web-public/event.html?slug=${Uri.encodeComponent(ev.slug)}';
            final registerPageUrl = '$base/web-public/register.html?slug=${Uri.encodeComponent(ev.slug)}';

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ev.titleFr,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            StatusChip(status: ev.status),
                            StatusChip(
                              status: ev.registrationStatus,
                              customLabel: 'Inscriptions : ${ev.registrationStatus}',
                            ),
                            StatusChip(
                              status: ev.phase,
                              customLabel: ev.phase == 'ended' ? StringsFr.statusEnded : 'À venir / En cours',
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (ev.status == 'approved' && ev.registrationStatus != 'open')
                              FilledButton(
                                onPressed: _busy
                                    ? null
                                    : () => _runAction(() async {
                                          await ref
                                              .read(registrationsRepositoryProvider)
                                              .openRegistration(ev.id);
                                          return 'Inscriptions ouvertes et tarifs initialisés.';
                                        }),
                                child: const Text(StringsFr.openRegistrationAction),
                              ),
                            if (ev.status == 'approved' && ev.callStatus == 'open')
                              FilledButton.tonal(
                                onPressed: _busy
                                    ? null
                                    : () => _runAction(() async {
                                          final res = await ref
                                              .read(submissionsRepositoryProvider)
                                              .closeCall(eventId: ev.id);
                                          return 'Appel clôturé (${res['assigned'] ?? 0} affectations).';
                                        }),
                                child: const Text(StringsFr.closeCallNowAction),
                              ),
                            if (ev.status == 'approved' && ev.phase != 'ended')
                              FilledButton.tonal(
                                onPressed: _busy
                                    ? null
                                    : () => _runAction(() async {
                                          await ref
                                              .read(registrationsRepositoryProvider)
                                              .endEvent(ev.id);
                                          return 'Manifestation marquée comme terminée.';
                                        }),
                                child: const Text(StringsFr.endEventAction),
                              ),
                            if (ev.phase == 'ended')
                              FilledButton(
                                onPressed: _busy
                                    ? null
                                    : () => _runAction(() async {
                                          final count = await ref
                                              .read(registrationsRepositoryProvider)
                                              .issueAttestations(ev.id);
                                          return '$count attestation(s) émise(s) aux présents.';
                                        }),
                                child: const Text(StringsFr.issueAttestationsAction),
                              ),
                            if (ev.status == 'approved') ...[
                              OutlinedButton.icon(
                                onPressed: () => launchUrl(
                                  Uri.parse(publicPageUrl),
                                  mode: LaunchMode.externalApplication,
                                ),
                                icon: const Icon(Icons.public),
                                label: const Text(StringsFr.openPublicPageAction),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => launchUrl(
                                  Uri.parse(registerPageUrl),
                                  mode: LaunchMode.externalApplication,
                                ),
                                icon: const Icon(Icons.how_to_reg),
                                label: const Text(StringsFr.openPublicRegisterAction),
                              ),
                            ],
                          ],
                        ),
                        if (_statusMsg != null) ...[
                          const SizedBox(height: 10),
                          Text(_statusMsg!, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                categoriesAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorView(message: e.toString()),
                  data: (cats) => Card(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Catégories & tarifs', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          if (cats.isEmpty)
                            const Text('Les tarifs seront créés à l\'ouverture des inscriptions.')
                          else
                            ...cats.map(
                              (c) => ListTile(
                                dense: true,
                                title: Text(c.nameFr),
                                trailing: Text(
                                  AppFormatters.formatDzd(c.price),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                attendeesAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorView(message: e.toString()),
                  data: (attendees) => Card(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Inscrits (${attendees.length})',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          if (attendees.isEmpty)
                            const Text('Aucun participant inscrit pour le moment.')
                          else
                            SizedBox(
                              height: 360,
                              child: ResponsiveTable<AttendeeRow>(
                                items: attendees,
                                columns: [
                                  ResponsiveColumn(label: 'Nom', cellBuilder: (_, a) => Text(a.fullName)),
                                  ResponsiveColumn(label: 'Catégorie', cellBuilder: (_, a) => Text(a.categoryName)),
                                  ResponsiveColumn(
                                    label: 'Paiement',
                                    cellBuilder: (_, a) => StatusChip(status: a.status),
                                  ),
                                  ResponsiveColumn(
                                    label: 'Présence',
                                    cellBuilder: (_, a) => Text(
                                      a.checkedInAt != null
                                          ? AppFormatters.formatDateTime(a.checkedInAt!)
                                          : '-',
                                    ),
                                  ),
                                  ResponsiveColumn(
                                    label: 'Attestation',
                                    cellBuilder: (_, a) => Text(a.hasAttestation ? 'Émise' : '-'),
                                  ),
                                ],
                                cardBuilder: (_, a) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            a.fullName,
                                            style: const TextStyle(fontWeight: FontWeight.w700),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StatusChip(status: a.status),
                                      ],
                                    ),
                                    Text('${a.categoryName} • ${a.email}'),
                                    Text(
                                      a.checkedInAt != null
                                          ? 'Présent (${AppFormatters.formatDateTime(a.checkedInAt!)})'
                                          : 'Non pointé',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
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
