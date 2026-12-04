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
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/status_chip.dart';
import '../../shared/timeline.dart';
import '../events/events_providers.dart';

class EventFileScreen extends ConsumerStatefulWidget {
  const EventFileScreen({
    super.key,
    required this.eventId,
    this.inboxItem,
  });

  final String eventId;
  final ValidationInboxItem? inboxItem;

  @override
  ConsumerState<EventFileScreen> createState() => _EventFileScreenState();
}

class _EventFileScreenState extends ConsumerState<EventFileScreen> {
  final _opinionCtrl = TextEditingController();
  final _resourcesCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  final _budgetCodeCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.inboxItem != null) {
      _budgetCtrl.text = widget.inboxItem!.plannedBudget.toString();
    }
  }

  @override
  void dispose() {
    _opinionCtrl.dispose();
    _resourcesCtrl.dispose();
    _budgetCtrl.dispose();
    _budgetCodeCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _decide({required bool approve, required bool isN3}) async {
    setState(() => _error = null);
    if (!approve && _reasonCtrl.text.trim().length < 10) {
      setState(() => _error = StringsFr.validationReturnReasonMin);
      return;
    }
    if (approve && isN3) {
      final amt = int.tryParse(_budgetCtrl.text.trim());
      if (amt == null || amt <= 0 || _budgetCodeCtrl.text.trim().length < 2) {
        setState(() => _error = StringsFr.validationAllocatedRequired);
        return;
      }
    }

    setState(() => _submitting = true);
    try {
      await ref.read(eventsRepositoryProvider).validateEvent(
            eventId: widget.eventId,
            decision: approve ? 'approved' : 'returned',
            opinion: _opinionCtrl.text.trim().isEmpty ? null : _opinionCtrl.text.trim(),
            reason: approve ? null : _reasonCtrl.text.trim(),
            allocatedAmount: approve && isN3 ? int.parse(_budgetCtrl.text.trim()) : null,
            allocatedResources:
                _resourcesCtrl.text.trim().isEmpty ? null : _resourcesCtrl.text.trim(),
            budgetCode:
                approve && isN3 ? _budgetCodeCtrl.text.trim() : null,
          );
      ref.invalidate(validationInboxProvider);
      ref.invalidate(eventTimelineProvider(widget.eventId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(StringsFr.validationSavedMessage)),
        );
        context.go('/validations');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final timelineAsync = ref.watch(eventTimelineProvider(widget.eventId));
    final item = widget.inboxItem;
    final canAct = item != null && (item.canValidateN2 || item.canValidateN3);
    final isN3 = item?.canValidateN3 ?? false;

    return AppScaffold(
      title: item?.titleFr ?? StringsFr.eventFileTitle,
      currentRoute: '/validations',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (item != null)
              Card(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                            item.titleFr,
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          StatusChip(status: item.status),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('${item.eventTypeFr} • ${item.institutionName}'),
                      Text('Organisateur : ${item.organizerName}'),
                      Text('Lieu : ${item.venue}'),
                      Text(
                        'Dates : ${AppFormatters.formatDate(item.startsAt)} - ${AppFormatters.formatDate(item.endsAt)}',
                      ),
                      Text('Budget prévisionnel : ${AppFormatters.formatDzd(item.plannedBudget)}'),
                      if (item.budgetCode != null)
                        Text('Code budgétaire : ${item.budgetCode}'),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              StringsFr.timelineTitle,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            timelineAsync.when(
              loading: () => const LoadingView(),
              error: (err, _) => ErrorView(
                message: err.toString(),
                onRetry: () => ref.invalidate(eventTimelineProvider(widget.eventId)),
              ),
              data: (entries) => Timeline(
                entries: entries
                    .map(
                      (e) => TimelineEntry(
                        title: e.title,
                        timestamp: e.createdAt,
                        actor: e.actorName,
                        subtitle: e.details,
                        isError: e.isError,
                        isSuccess: e.isSuccess,
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
            if (canAct) ...[
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        StringsFr.decisionTitle,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _opinionCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.opinionLabel),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _resourcesCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.resourcesLabel),
                      ),
                      if (isN3) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _budgetCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: StringsFr.allocatedBudgetLabel),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _budgetCodeCtrl,
                          decoration: const InputDecoration(labelText: StringsFr.budgetCodeLabel),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _reasonCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(labelText: StringsFr.returnReasonLabel),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          OutlinedButton(
                            onPressed: _submitting ? null : () => _decide(approve: false, isN3: isN3),
                            child: const Text(StringsFr.returnAction),
                          ),
                          FilledButton(
                            onPressed: _submitting ? null : () => _decide(approve: true, isN3: isN3),
                            child: const Text(StringsFr.approveAction),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
