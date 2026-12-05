import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/auth_provider.dart';
import '../../core/strings_fr.dart';
import '../../data/models/event_models.dart';
import '../../data/models/role_assignment.dart';
import '../../data/repositories/submissions_repository.dart';
import '../../shared/app_scaffold.dart';
import '../../shared/empty_view.dart';
import '../../shared/error_view.dart';
import '../../shared/loading_view.dart';
import '../events/events_providers.dart';
import 'pdf_picker_stub.dart' if (dart.library.js_interop) 'pdf_picker_web.dart';
import 'submissions_providers.dart';

class _AuthorDraft {
  _AuthorDraft({
    required this.fullName,
    required this.email,
    this.institutionId,
    required this.affiliationText,
    this.isCorresponding = false,
  });

  String fullName;
  String email;
  String? institutionId;
  String affiliationText;
  bool isCorresponding;
}

class SubmitPaperScreen extends ConsumerStatefulWidget {
  const SubmitPaperScreen({super.key});

  @override
  ConsumerState<SubmitPaperScreen> createState() => _SubmitPaperScreenState();
}

class _SubmitPaperScreenState extends ConsumerState<SubmitPaperScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _abstractCtrl = TextEditingController();
  final _keywordsCtrl = TextEditingController();
  final _authorNameCtrl = TextEditingController();
  final _authorEmailCtrl = TextEditingController();
  final _authorAffilCtrl = TextEditingController();

  String? _selectedEventId;
  String? _selectedThemeId;
  String? _authorInstitutionId;
  final List<_AuthorDraft> _authors = [];
  String? _originalPath;
  String? _anonymizedPath;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _abstractCtrl.dispose();
    _keywordsCtrl.dispose();
    _authorNameCtrl.dispose();
    _authorEmailCtrl.dispose();
    _authorAffilCtrl.dispose();
    super.dispose();
  }

  String _randomUuidHex() {
    final r = Random.secure();
    final bytes = List<int>.generate(16, (_) => r.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<Uint8List> _buildPdfBytes({required bool anonymized}) async {
    final doc = pw.Document();
    final title = _titleCtrl.text.trim().isEmpty ? 'Article U.events' : _titleCtrl.text.trim();
    final abs = _abstractCtrl.text.trim().isEmpty ? 'Résumé scientifique' : _abstractCtrl.text.trim();
    doc.addPage(
      pw.Page(
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            if (!anonymized) ...[
              pw.Text(
                'Auteurs : ${_authors.map((a) => '${a.fullName} (${a.affiliationText})').join(', ')}',
              ),
              pw.SizedBox(height: 8),
            ] else ...[
              pw.Text('Copie anonymisée pour évaluation en double aveugle'),
              pw.SizedBox(height: 8),
            ],
            pw.Text(abs),
          ],
        ),
      ),
    );
    return doc.save();
  }

  Future<void> _uploadPdf({required bool anonymized, bool pickRealFile = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Uint8List bytes;
      if (pickRealFile) {
        final picked = await pickPdfFile();
        if (picked == null) {
          if (mounted) setState(() => _busy = false);
          return;
        }
        bytes = picked.bytes;
      } else {
        bytes = await _buildPdfBytes(anonymized: anonymized);
      }
      final path = await ref.read(submissionsRepositoryProvider).uploadSubmissionPdf(
            randomUuidName: _randomUuidHex(),
            bytes: bytes,
          );
      setState(() {
        if (anonymized) {
          _anonymizedPath = path;
        } else {
          _originalPath = path;
        }
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _addAuthor() {
    if (_authorNameCtrl.text.trim().isEmpty || !_authorEmailCtrl.text.contains('@')) {
      setState(() => _error = 'Nom et e-mail valides requis pour l\'auteur.');
      return;
    }
    setState(() {
      _authors.add(
        _AuthorDraft(
          fullName: _authorNameCtrl.text.trim(),
          email: _authorEmailCtrl.text.trim(),
          institutionId: _authorInstitutionId,
          affiliationText: _authorAffilCtrl.text.trim(),
          isCorresponding: _authors.isEmpty,
        ),
      );
      _authorNameCtrl.clear();
      _authorEmailCtrl.clear();
      _authorAffilCtrl.clear();
      _authorInstitutionId = null;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedEventId == null) return;
    if (_authors.isEmpty) {
      setState(() => _error = 'Ajoutez au moins un auteur.');
      return;
    }
    if (_originalPath == null) {
      setState(() => _error = 'Téléversez le PDF original avant de soumettre.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final keywords = _keywordsCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);

      final number = await ref.read(submissionsRepositoryProvider).submitPaper(
            eventId: _selectedEventId!,
            themeId: _selectedThemeId,
            title: _titleCtrl.text.trim(),
            abstractText: _abstractCtrl.text.trim(),
            keywords: keywords,
            authors: _authors
                .map(
                  (a) => {
                    'full_name': a.fullName,
                    'email': a.email,
                    'institution_id': a.institutionId,
                    'affiliation_text': a.affiliationText,
                    'is_corresponding': a.isCorresponding,
                  },
                )
                .toList(growable: false),
            originalObjectPath: _originalPath!,
            anonymizedObjectPath: _anonymizedPath,
          );

      ref.invalidate(mySubmissionsProvider);
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Soumission enregistrée'),
            content: Text('Numéro de soumission : $number'),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text(StringsFr.close),
              ),
            ],
          ),
        );
        if (mounted) context.go('/submissions');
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
    final callsAsync = ref.watch(openCallsProvider);
    final insts = ref.watch(institutionsProvider).valueOrNull ?? const <InstitutionItem>[];

    if (_authors.isEmpty && roles.isNotEmpty) {
      _authors.add(
        _AuthorDraft(
          fullName: roles.first.fullName,
          email: roles.first.email,
          institutionId: roles.first.personInstitutionId,
          affiliationText: roles.first.institutionName ?? '',
          isCorresponding: true,
        ),
      );
    }

    return AppScaffold(
      title: StringsFr.submitPaperAction,
      currentRoute: '/submissions',
      navItems: navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : null,
      onNavigate: (r) => context.go(r),
      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
      body: callsAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorView(
          message: err.toString(),
          onRetry: () => ref.invalidate(openCallsProvider),
        ),
        data: (calls) {
          if (calls.isEmpty) {
            return const EmptyView(message: 'Aucun appel à communications ouvert actuellement.');
          }
          _selectedEventId ??= calls.first.id;
          final currentCall = calls.firstWhere(
            (c) => c.id == _selectedEventId,
            orElse: () => calls.first,
          );
          if (_selectedThemeId == null && currentCall.themes.isNotEmpty) {
            _selectedThemeId = currentCall.themes.first.id;
          }

          return SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsetsDirectional.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _selectedEventId,
                        decoration: const InputDecoration(labelText: 'Manifestation'),
                        items: calls
                            .map((c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text(c.titleFr, overflow: TextOverflow.ellipsis),
                                ))
                            .toList(growable: false),
                        onChanged: (v) => setState(() {
                          _selectedEventId = v;
                          _selectedThemeId = null;
                        }),
                      ),
                      const SizedBox(height: 12),
                      if (currentCall.themes.isNotEmpty)
                        DropdownButtonFormField<String?>(
                          isExpanded: true,
                          initialValue: _selectedThemeId,
                          decoration: const InputDecoration(labelText: StringsFr.paperThemeLabel),
                          items: currentCall.themes
                              .map((t) => DropdownMenuItem<String?>(
                                    value: t.id,
                                    child: Text(t.title, overflow: TextOverflow.ellipsis),
                                  ))
                              .toList(growable: false),
                          onChanged: (v) => setState(() => _selectedThemeId = v),
                        ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _titleCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.paperTitleLabel),
                        validator: (v) =>
                            (v == null || v.trim().length < 5) ? StringsFr.validationTitleMin : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _abstractCtrl,
                        maxLines: 4,
                        decoration: const InputDecoration(labelText: StringsFr.paperAbstractLabel),
                        validator: (v) =>
                            (v == null || v.trim().length < 20) ? '20 caractères minimum.' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _keywordsCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.paperKeywordsLabel),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        StringsFr.authorsSectionTitle,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      ..._authors.asMap().entries.map(
                            (entry) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${entry.value.fullName} (${entry.value.email})'),
                              subtitle: Text(entry.value.affiliationText),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => setState(() => _authors.removeAt(entry.key)),
                              ),
                            ),
                          ),
                      TextField(
                        controller: _authorNameCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.fullNameLabel),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _authorEmailCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.emailLabel),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: _authorInstitutionId,
                        decoration: const InputDecoration(labelText: StringsFr.institutionLabel),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('Autre / Inconnue')),
                          ...insts.map((i) => DropdownMenuItem<String?>(
                                value: i.id,
                                child: Text(i.name, overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (v) => setState(() {
                          _authorInstitutionId = v;
                          final match = insts.where((i) => i.id == v).firstOrNull;
                          if (match != null && _authorAffilCtrl.text.isEmpty) {
                            _authorAffilCtrl.text = match.name;
                          }
                        }),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _authorAffilCtrl,
                        decoration: const InputDecoration(labelText: StringsFr.affiliationLabel),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          onPressed: _addAuthor,
                          icon: const Icon(Icons.person_add),
                          label: const Text(StringsFr.addAuthorAction),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _uploadPdf(anonymized: false, pickRealFile: true),
                            icon: const Icon(Icons.upload_file),
                            label: Text(_originalPath == null
                                ? 'Choisir PDF original (.pdf)'
                                : 'Original : $_originalPath'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _uploadPdf(anonymized: false),
                            icon: const Icon(Icons.picture_as_pdf),
                            label: const Text('Générer PDF original démo'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _uploadPdf(anonymized: true, pickRealFile: true),
                            icon: const Icon(Icons.upload_file),
                            label: Text(_anonymizedPath == null
                                ? 'Choisir PDF anonymisé (.pdf)'
                                : 'Anonymisé : $_anonymizedPath'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _uploadPdf(anonymized: true),
                            icon: const Icon(Icons.visibility_off),
                            label: const Text('Générer PDF anonymisé démo'),
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: const Text(StringsFr.submit),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
