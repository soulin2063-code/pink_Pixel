import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_provider.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../data/models/event_models.dart';
import '../../data/models/role_assignment.dart';
import '../../data/repositories/events_repository.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import 'events_providers.dart';

class EventFormValidator {
  const EventFormValidator._();

  static String? validateTitle(String? value) {
    if (value == null || value.trim().length < 5) {
      return StringsFr.validationTitleMin;
    }
    return null;
  }

  static String? validateVenue(String? value) {
    if (value == null || value.trim().length < 2) {
      return StringsFr.validationVenueRequired;
    }
    return null;
  }

  static String? validateObjectives(String? value) {
    if (value == null || value.trim().length < 5) {
      return StringsFr.validationObjectivesRequired;
    }
    return null;
  }

  static String? validateBudget(String? value) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null || parsed <= 0) {
      return StringsFr.validationBudgetPositive;
    }
    return null;
  }

  static String? validateDates(DateTime startsAt, DateTime endsAt, {DateTime? now}) {
    final refNow = now ?? DateTime.now();
    if (!startsAt.isAfter(refNow)) {
      return StringsFr.validationStartFuture;
    }
    if (endsAt.isBefore(startsAt)) {
      return StringsFr.validationEndAfterStart;
    }
    return null;
  }
}

class EventFormScreen extends ConsumerStatefulWidget {
  const EventFormScreen({
    super.key,
    this.existingEvent,
  });

  final EventItem? existingEvent;

  @override
  ConsumerState<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends ConsumerState<EventFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleFrCtrl;
  late final TextEditingController _titleEnCtrl;
  late final TextEditingController _venueCtrl;
  late final TextEditingController _objectivesCtrl;
  late final TextEditingController _budgetCtrl;
  late final TextEditingController _themesCtrl;

  String? _selectedTypeId;
  String? _selectedInstitutionId;
  late DateTime _startsAt;
  late DateTime _endsAt;
  bool _saving = false;
  bool _themesLoaded = false;
  String? _dateError;
  String? _submitError;
  String? _roomStatus;

  @override
  void initState() {
    super.initState();
    final ev = widget.existingEvent;
    _titleFrCtrl = TextEditingController(text: ev?.titleFr ?? '');
    _titleEnCtrl = TextEditingController(text: ev?.titleEn ?? '');
    _venueCtrl = TextEditingController(text: ev?.venue ?? '');
    _objectivesCtrl = TextEditingController(text: ev?.objectives ?? '');
    _budgetCtrl = TextEditingController(
      text: ev != null && ev.plannedBudget > 0 ? ev.plannedBudget.toString() : '',
    );
    _themesCtrl = TextEditingController();
    _selectedTypeId = ev?.eventTypeId;
    _selectedInstitutionId = ev?.institutionId;
    _startsAt = ev?.startsAt.toLocal() ?? DateTime.now().add(const Duration(days: 30));
    _endsAt = ev?.endsAt.toLocal() ?? DateTime.now().add(const Duration(days: 31));
  }

  @override
  void dispose() {
    _titleFrCtrl.dispose();
    _titleEnCtrl.dispose();
    _venueCtrl.dispose();
    _objectivesCtrl.dispose();
    _budgetCtrl.dispose();
    _themesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startsAt : _endsAt;
    final earliest = DateTime.now().subtract(const Duration(days: 1));
    final latest = DateTime.now().add(const Duration(days: 730));
    final firstDate = initial.isBefore(earliest) ? initial : earliest;
    final lastDate = initial.isAfter(latest) ? initial : latest;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked == null) return;
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'Heure Africa/Algiers',
    );
    if (time == null) return;
    setState(() {
      final updated =
          DateTime(picked.year, picked.month, picked.day, time.hour, time.minute);
      if (isStart) {
        _startsAt = updated;
        if (_endsAt.isBefore(_startsAt)) {
          _endsAt = DateTime(
            updated.year,
            updated.month,
            updated.day,
            17,
            0,
          );
        }
      } else {
        _endsAt =
            DateTime(picked.year, picked.month, picked.day, time.hour, time.minute);
      }
      _dateError = EventFormValidator.validateDates(_startsAt, _endsAt);
    });
  }

  Future<void> _checkRoomAvailability() async {
    if (_selectedInstitutionId == null) return;
    setState(() => _roomStatus = 'Vérification des salles disponibles…');
    try {
      final rooms = await ref.read(supabaseClientProvider).rpc(
            'available_rooms',
            params: {
              'p_entity': _selectedInstitutionId,
              'p_starts': _startsAt.toUtc().toIso8601String(),
              'p_ends': _endsAt.toUtc().toIso8601String(),
            },
          );
      final rows = rooms as List<dynamic>? ?? const <dynamic>[];
      if (!mounted) return;
      setState(() {
        _roomStatus = rows.isEmpty
            ? 'Aucune salle disponible sur ce créneau.'
            : '${rows.length} salle(s) disponible(s) sur ce créneau.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _roomStatus =
              'Disponibilité indisponible : SQL 0016 en attente.',
        );
      }
    }
  }

  Future<void> _save({required bool submit}) async {
    setState(() {
      _dateError = EventFormValidator.validateDates(_startsAt, _endsAt);
      _submitError = null;
    });

    final validForm = _formKey.currentState?.validate() ?? false;
    if (!validForm || _dateError != null || _selectedTypeId == null || _selectedInstitutionId == null) {
      setState(() {
        _submitError = _dateError ?? 'Veuillez corriger les champs obligatoires ci-dessus.';
      });
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(eventsRepositoryProvider);
      final themes = _themesCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);

      final eventId = await repo.upsertEventDraft(
        eventId: widget.existingEvent?.id,
        eventTypeId: _selectedTypeId!,
        institutionId: _selectedInstitutionId!,
        titleFr: _titleFrCtrl.text.trim(),
        titleEn: _titleEnCtrl.text.trim().isEmpty ? null : _titleEnCtrl.text.trim(),
        objectives: _objectivesCtrl.text.trim(),
        venue: _venueCtrl.text.trim(),
        startsAt: _startsAt,
        endsAt: _endsAt,
        plannedBudget: int.parse(_budgetCtrl.text.trim()),
        themes: themes.isEmpty ? null : themes,
      );

      if (submit) {
        final receipt = await repo.submitEvent(eventId);
        ref.invalidate(myEventsProvider);
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text(StringsFr.eventSubmittedTitle),
              content: Text('Récépissé : ${receipt['receipt_number']}'),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text(StringsFr.close),
                ),
              ],
            ),
          );
          if (mounted) context.go('/events');
        }
      } else {
        ref.invalidate(myEventsProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text(StringsFr.draftSavedMessage)),
          );
          context.go('/events');
        }
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => _submitError = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitError = e.toString());
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final typesAsync = ref.watch(eventTypesProvider);
    final instsAsync = ref.watch(institutionsProvider);
    final existing = widget.existingEvent;
    if (existing != null && !_themesLoaded) {
      final detail = ref.watch(eventDetailsProvider(existing.id)).valueOrNull;
      if (detail != null) {
        _themesLoaded = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _themesCtrl.text.isEmpty && detail.themes.isNotEmpty) {
            _themesCtrl.text = detail.themes.join(', ');
          }
        });
      }
    }

    return AppScaffold(
      title: widget.existingEvent == null
          ? StringsFr.eventFormTitleNew
          : StringsFr.eventFormTitleEdit,
      currentRoute: '/events',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: typesAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorView(
          message: err.toString(),
          onRetry: () => ref.invalidate(eventTypesProvider),
        ),
        data: (types) => instsAsync.when(
          loading: () => const LoadingView(),
          error: (err, _) => ErrorView(
            message: err.toString(),
            onRetry: () => ref.invalidate(institutionsProvider),
          ),
          data: (institutions) {
            if (_selectedTypeId == null ||
                !types.any((t) => t.id == _selectedTypeId)) {
              _selectedTypeId = types.isNotEmpty ? types.first.id : null;
            }
            final roleInst = roles
                .where((r) => (r.role == 'A2' || r.role == 'N4') && r.institutionId != null)
                .map((r) => r.institutionId!)
                .where((id) => institutions.any((i) => i.id == id))
                .firstOrNull;
            if (_selectedInstitutionId == null ||
                !institutions.any((i) => i.id == _selectedInstitutionId)) {
              _selectedInstitutionId =
                  roleInst ?? (institutions.isNotEmpty ? institutions.first.id : null);
            }

            return SingleChildScrollView(
              padding: const EdgeInsetsDirectional.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(20),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.existingEvent?.status == 'returned' &&
                            widget.existingEvent?.latestReturnReason != null) ...[
                          Container(
                            padding: const EdgeInsetsDirectional.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${StringsFr.returnReasonBanner} ${widget.existingEvent!.latestReturnReason}',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onErrorContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _selectedTypeId,
                          decoration: const InputDecoration(labelText: StringsFr.eventTypeLabel),
                          items: types
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t.id,
                                  child: Text(t.nameFr, overflow: TextOverflow.ellipsis),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) => setState(() => _selectedTypeId = v),
                          validator: (v) => v == null ? StringsFr.validationTypeRequired : null,
                        ),
                        Builder(
                          builder: (context) {
                            final selected = types
                                .where((t) => t.id == _selectedTypeId)
                                .firstOrNull;
                            if (selected == null) {
                              return const SizedBox.shrink();
                            }
                            final delay = selected.minDelayDays;
                            return Padding(
                              padding: const EdgeInsetsDirectional.only(top: 8),
                              child: Text(
                                'Portée : ${selected.scopeFr ?? 'À définir'} · '
                                'Circuit : ${selected.circuitFr ?? 'À définir'}'
                                '${delay == null ? '' : ' · Délai minimum : $delay jours'}',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _selectedInstitutionId,
                          decoration: const InputDecoration(labelText: StringsFr.institutionLabel),
                          items: institutions
                              .map(
                                (i) => DropdownMenuItem(
                                  value: i.id,
                                  child: Text(i.name, overflow: TextOverflow.ellipsis),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) => setState(() => _selectedInstitutionId = v),
                          validator: (v) =>
                              v == null ? StringsFr.validationInstitutionRequired : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _titleFrCtrl,
                          decoration: const InputDecoration(labelText: StringsFr.titleFrLabel),
                          validator: EventFormValidator.validateTitle,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _titleEnCtrl,
                          decoration: const InputDecoration(labelText: StringsFr.titleEnLabel),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _venueCtrl,
                          decoration: const InputDecoration(labelText: StringsFr.venueLabel),
                          validator: EventFormValidator.validateVenue,
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: _checkRoomAvailability,
                          icon: const Icon(Icons.meeting_room_outlined),
                          label: const Text('Vérifier la disponibilité des salles'),
                        ),
                        if (_roomStatus != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _roomStatus!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _objectivesCtrl,
                          maxLines: 3,
                          decoration: const InputDecoration(labelText: StringsFr.objectivesLabel),
                          validator: EventFormValidator.validateObjectives,
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _pickDate(isStart: true),
                              icon: const Icon(Icons.calendar_today_outlined),
                              label: Text(
                                '${StringsFr.startsAtLabel}: ${AppFormatters.formatDateTime(_startsAt)}',
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _pickDate(isStart: false),
                              icon: const Icon(Icons.event_outlined),
                              label: Text(
                                '${StringsFr.endsAtLabel}: ${AppFormatters.formatDateTime(_endsAt)}',
                              ),
                            ),
                          ],
                        ),
                        if (_dateError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _dateError!,
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ],
                        Builder(
                          builder: (context) {
                            final type = types
                                .where((t) => t.id == _selectedTypeId)
                                .firstOrNull;
                            final delay = type?.minDelayDays;
                            if (delay == null) return const SizedBox.shrink();
                            final remaining =
                                _startsAt.difference(DateTime.now()).inDays;
                            final meetsDelay = remaining >= delay;
                            return Padding(
                              padding: const EdgeInsetsDirectional.only(top: 8),
                              child: Text(
                                meetsDelay
                                    ? 'Délai réglementaire respecté ($delay jours).'
                                    : 'Délai minimum non respecté : $delay jours requis.',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: meetsDelay
                                          ? Theme.of(context).colorScheme.primary
                                          : Theme.of(context).colorScheme.error,
                                    ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _budgetCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: StringsFr.plannedBudgetLabel),
                          validator: EventFormValidator.validateBudget,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _themesCtrl,
                          decoration: const InputDecoration(labelText: StringsFr.themesLabel),
                        ),
                        if (_submitError != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _submitError!,
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            OutlinedButton(
                              onPressed: _saving ? null : () => _save(submit: false),
                              child: const Text(StringsFr.saveDraft),
                            ),
                            FilledButton(
                              onPressed: _saving ? null : () => _save(submit: true),
                              child: const Text(StringsFr.submit),
                            ),
                          ],
                        ),
                      ],
                    ),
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
