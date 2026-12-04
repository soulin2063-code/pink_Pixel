import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/strings_fr.dart';
import '../../data/models/event_models.dart';
import '../../data/models/role_assignment.dart';
import '../../data/repositories/events_repository.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../../shared/responsive_table.dart';
import '../../shared/status_chip.dart';
import '../events/events_providers.dart';

class CommitteeScreen extends ConsumerStatefulWidget {
  const CommitteeScreen({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<CommitteeScreen> createState() => _CommitteeScreenState();
}

class _CommitteeScreenState extends ConsumerState<CommitteeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _affilCtrl = TextEditingController();
  String _role = 'reviewer';
  bool _isExternal = false;
  String? _institutionId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _affilCtrl.dispose();
    super.dispose();
  }

  Future<void> _addMember() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(eventsRepositoryProvider).addCommitteeMember(
            eventId: widget.eventId,
            fullName: _nameCtrl.text.trim(),
            email: _emailCtrl.text.trim(),
            role: _role,
            isExternal: _isExternal,
            institutionId: _institutionId,
            affiliationText: _affilCtrl.text.trim(),
          );
      _nameCtrl.clear();
      _emailCtrl.clear();
      _affilCtrl.clear();
      ref.invalidate(committeeMembersProvider(widget.eventId));
      ref.invalidate(demoMailboxProvider);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final membersAsync = ref.watch(committeeMembersProvider(widget.eventId));
    final insts = ref.watch(institutionsProvider).valueOrNull ?? const <InstitutionItem>[];

    return AppScaffold(
      title: StringsFr.navCommittee,
      currentRoute: '/events',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsetsDirectional.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        StringsFr.addCommitteeMember,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.fullNameLabel),
                        validator: (v) =>
                            (v == null || v.trim().length < 2) ? StringsFr.validationTitleMin : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: StringsFr.emailLabel),
                        validator: (v) =>
                            (v == null || !v.contains('@')) ? StringsFr.emailInvalid : null,
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _role,
                        decoration: const InputDecoration(labelText: StringsFr.roleLabel),
                        items: const [
                          DropdownMenuItem(value: 'reviewer', child: Text(StringsFr.roleReviewer)),
                          DropdownMenuItem(value: 'chair', child: Text(StringsFr.roleChair)),
                        ],
                        onChanged: (v) => setState(() => _role = v ?? 'reviewer'),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: _institutionId,
                        decoration: const InputDecoration(labelText: StringsFr.institutionLabel),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('-')),
                          ...insts.map(
                            (i) => DropdownMenuItem<String?>(
                              value: i.id,
                              child: Text(i.name, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ],
                        onChanged: (v) => setState(() => _institutionId = v),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _affilCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.affiliationLabel),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(StringsFr.externalMemberLabel),
                        value: _isExternal,
                        onChanged: (v) => setState(() => _isExternal = v),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ],
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _saving ? null : _addMember,
                        icon: const Icon(Icons.person_add_alt_1),
                        label: const Text(StringsFr.addCommitteeMember),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            membersAsync.when(
              loading: () => const LoadingView(),
              error: (err, _) => ErrorView(
                message: err.toString(),
                onRetry: () => ref.invalidate(committeeMembersProvider(widget.eventId)),
              ),
              data: (members) {
                if (members.isEmpty) {
                  return const EmptyView(message: StringsFr.committeeEmpty);
                }
                return ResponsiveTable<CommitteeMemberItem>(
                  shrinkWrap: true,
                  items: members,
                  columns: [
                    ResponsiveColumn(
                      label: StringsFr.fullNameLabel,
                      cellBuilder: (_, m) => Text('${m.fullName} (${m.email})'),
                    ),
                    ResponsiveColumn(
                      label: StringsFr.roleLabel,
                      cellBuilder: (_, m) => Text(m.role == 'chair' ? StringsFr.roleChair : StringsFr.roleReviewer),
                    ),
                    ResponsiveColumn(
                      label: StringsFr.affiliationLabel,
                      cellBuilder: (_, m) => Text(m.institutionName ?? m.affiliationText),
                    ),
                    ResponsiveColumn(
                      label: 'Invitation',
                      cellBuilder: (_, m) => StatusChip(
                        status: m.acceptedAt != null ? 'approved' : 'submitted',
                        customLabel: m.acceptedAt != null
                            ? StringsFr.inviteAcceptedBadge
                            : StringsFr.inviteSentBadge,
                      ),
                    ),
                  ],
                  cardBuilder: (_, m) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(m.email),
                      const SizedBox(height: 4),
                      Text('${m.role} • ${m.institutionName ?? m.affiliationText}'),
                      const SizedBox(height: 6),
                      StatusChip(
                        status: m.acceptedAt != null ? 'approved' : 'submitted',
                        customLabel: m.acceptedAt != null
                            ? StringsFr.inviteAcceptedBadge
                            : StringsFr.inviteSentBadge,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
