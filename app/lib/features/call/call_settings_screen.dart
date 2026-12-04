import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../data/models/role_assignment.dart';
import '../../data/repositories/submissions_repository.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/status_chip.dart';
import '../events/events_providers.dart';
import '../submissions/submissions_providers.dart';

class CallSettingsScreen extends ConsumerStatefulWidget {
  const CallSettingsScreen({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<CallSettingsScreen> createState() => _CallSettingsScreenState();
}

class _CallSettingsScreenState extends ConsumerState<CallSettingsScreen> {
  final _themesCtrl = TextEditingController();
  DateTime _deadline = DateTime.now().add(const Duration(days: 15));
  bool _prefilled = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _themesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _deadline = DateTime(picked.year, picked.month, picked.day, 23, 59);
      });
    }
  }

  Future<void> _openCall() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final themes = _themesCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      await ref.read(submissionsRepositoryProvider).openCall(
            eventId: widget.eventId,
            callClosesAt: _deadline,
            themes: themes.isEmpty ? null : themes,
          );
      ref.invalidate(myEventsProvider);
      ref.invalidate(openCallsProvider);
      ref.invalidate(eventDetailsProvider(widget.eventId));
      setState(() => _message = 'Appel à communications ouvert.');
    } catch (e) {
      setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _closeCallNow() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final res = await ref.read(submissionsRepositoryProvider).closeCall(
            eventId: widget.eventId,
            confirmAllAnonymized: false,
          );
      ref.invalidate(myEventsProvider);
      ref.invalidate(eventDetailsProvider(widget.eventId));
      ref.invalidate(chairDashboardProvider(widget.eventId));
      setState(() => _message =
          'Appel clôturé. Assignés : ${res['assigned_submissions'] ?? 0}, manuels : ${res['needs_manual_submissions'] ?? 0}');
    } catch (e) {
      setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final detail = ref.watch(eventDetailsProvider(widget.eventId)).valueOrNull;
    if (detail != null && !_prefilled) {
      _prefilled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          if (_themesCtrl.text.isEmpty && detail.themes.isNotEmpty) {
            _themesCtrl.text = detail.themes.join(', ');
          }
          if (detail.callClosesAt != null) {
            _deadline = detail.callClosesAt!;
          }
        });
      });
    }

    return AppScaffold(
      title: StringsFr.callSettingsTitle,
      currentRoute: '/events',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(16),
        child: Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (detail != null) ...[
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        detail.titleFr,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      StatusChip(status: detail.callStatus),
                    ],
                  ),
                  const SizedBox(height: 12),
                ] else ...[
                  Text(
                    StringsFr.callSettingsTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: _themesCtrl,
                  decoration: const InputDecoration(labelText: StringsFr.themesLabel),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _pickDeadline,
                  icon: const Icon(Icons.event_available),
                  label: Text('${StringsFr.callDeadlineLabel}: ${AppFormatters.formatDate(_deadline)}'),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Text(_message!),
                ],
                const SizedBox(height: 18),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton(
                      onPressed: _busy ? null : _openCall,
                      child: const Text(StringsFr.openCallAction),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : _closeCallNow,
                      child: const Text(StringsFr.closeCallNowAction),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
