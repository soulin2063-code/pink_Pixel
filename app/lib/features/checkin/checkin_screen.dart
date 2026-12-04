import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/auth_provider.dart';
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
import '../registration/registration_providers.dart';

class CheckinScreen extends ConsumerStatefulWidget {
  const CheckinScreen({super.key});

  @override
  ConsumerState<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends ConsumerState<CheckinScreen> {
  final _codeCtrl = TextEditingController();
  String? _selectedEventId;
  bool _showCamera = false;
  bool _busy = false;
  CheckInOutcome? _lastOutcome;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _performScan(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _showCamera = false;
    });
    try {
      final outcome = await ref
          .read(registrationsRepositoryProvider)
          .checkIn(trimmed, eventId: _selectedEventId);
      setState(() => _lastOutcome = outcome);
      if (_selectedEventId != null) {
        ref.invalidate(eventAttendeesProvider(_selectedEventId!));
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final eventsAsync = ref.watch(approvedEventsProvider);

    return AppScaffold(
      title: StringsFr.checkinTitle,
      currentRoute: '/checkin',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      availableSpaces: availableSpacesForRoles(roles),
      selectedSpace: ref.watch(activeSpaceProvider),
      onSpaceChanged: (sp) => ref.read(activeSpaceProvider.notifier).state = sp,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: eventsAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorView(
          message: err.toString(),
          onRetry: () => ref.invalidate(approvedEventsProvider),
        ),
        data: (events) {
          if (events.isEmpty) {
            return const EmptyView(message: 'Aucune manifestation approuvée.');
          }
          _selectedEventId ??= events.first.id;
          final attendeesAsync = ref.watch(eventAttendeesProvider(_selectedEventId!));

          return SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _selectedEventId,
                          decoration: const InputDecoration(labelText: 'Manifestation contrôlée'),
                          items: events
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.id,
                                  child: Text(e.titleFr, overflow: TextOverflow.ellipsis),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) => setState(() {
                            _selectedEventId = v;
                            _lastOutcome = null;
                          }),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          StringsFr.cameraWebFallback,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        if (!kIsWeb)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(bottom: 10),
                            child: OutlinedButton.icon(
                              onPressed: () => setState(() => _showCamera = !_showCamera),
                              icon: const Icon(Icons.qr_code_scanner),
                              label: Text(_showCamera ? StringsFr.close : StringsFr.toggleCameraScan),
                            ),
                          ),
                        if (_showCamera && !kIsWeb)
                          SizedBox(
                            height: 220,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: MobileScanner(
                                onDetect: (capture) {
                                  final code = capture.barcodes.firstOrNull?.rawValue;
                                  if (code != null && code.isNotEmpty) {
                                    _codeCtrl.text = code;
                                    _performScan(code);
                                  }
                                },
                                errorBuilder: (ctx, err, _) => Center(
                                  child: Text('Caméra indisponible : ${err.errorCode.name}'),
                                ),
                              ),
                            ),
                          ),
                        TextField(
                          controller: _codeCtrl,
                          decoration: const InputDecoration(
                            labelText: StringsFr.scanCodeHint,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _performScan(_codeCtrl.text),
                          icon: const Icon(Icons.verified_user),
                          label: const Text(StringsFr.validateScanAction),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        ],
                        if (_lastOutcome != null) ...[
                          const SizedBox(height: 14),
                          _ScanResultBanner(outcome: _lastOutcome!),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                attendeesAsync.when(
                  loading: () => const LoadingView(),
                  error: (err, _) => ErrorView(message: err.toString()),
                  data: (attendees) => Card(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Liste des participants (${attendees.length})',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          if (attendees.isEmpty)
                            const Text('Aucun participant inscrit.')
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
                                    label: 'Check-in',
                                    cellBuilder: (_, a) => Text(
                                      a.checkedInAt != null
                                          ? AppFormatters.formatDateTime(a.checkedInAt!)
                                          : 'Non pointé',
                                    ),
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
                                    Text(a.categoryName),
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
            ),
          );
        },
      ),
    );
  }
}

class _ScanResultBanner extends StatelessWidget {
  const _ScanResultBanner({required this.outcome});

  final CheckInOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    late final Color bg;
    late final Color fg;
    late final String title;

    switch (outcome.result) {
      case 'ok':
        bg = Colors.green.shade100;
        fg = Colors.green.shade900;
        title = StringsFr.scanResultOk;
        break;
      case 'already_checked_in':
        bg = Colors.amber.shade100;
        fg = Colors.amber.shade900;
        title = StringsFr.scanResultAlready;
        break;
      case 'not_paid':
        bg = cs.errorContainer;
        fg = cs.onErrorContainer;
        title = StringsFr.scanResultNotPaid;
        break;
      case 'wrong_event':
        bg = cs.errorContainer;
        fg = cs.onErrorContainer;
        title = StringsFr.scanResultWrongEvent;
        break;
      default:
        bg = cs.errorContainer;
        fg = cs.onErrorContainer;
        title = StringsFr.scanResultInvalid;
    }

    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: fg)),
          if (outcome.participantName != null)
            Text('${outcome.participantName} — ${outcome.categoryName ?? ""}',
                style: TextStyle(color: fg)),
        ],
      ),
    );
  }
}
