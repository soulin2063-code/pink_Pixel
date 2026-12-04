import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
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
import '../../shared/status_chip.dart';
import 'document_pdf_service.dart';
import 'registration_providers.dart';

class MyRegistrationScreen extends ConsumerStatefulWidget {
  const MyRegistrationScreen({super.key, this.initialToken});

  final String? initialToken;

  @override
  ConsumerState<MyRegistrationScreen> createState() =>
      _MyRegistrationScreenState();
}

class _MyRegistrationScreenState extends ConsumerState<MyRegistrationScreen> {
  final _tokenCtrl = TextEditingController();
  String _activeToken = '';
  bool _busyPdf = false;

  @override
  void initState() {
    super.initState();
    _activeToken = (widget.initialToken ?? '').trim();
    _tokenCtrl.text = _activeToken;
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadReceipt(
    RegistrationDetails details,
    RegistrationDocumentItem doc,
  ) async {
    setState(() => _busyPdf = true);
    try {
      final bytes = await DocumentPdfService.buildReceiptPdf(
        details: details,
        receiptDoc: doc,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'recu-${details.registrationId}.pdf',
      );
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  Future<void> _downloadBadge(
    RegistrationDetails details,
    RegistrationDocumentItem doc,
  ) async {
    setState(() => _busyPdf = true);
    try {
      final bytes = await DocumentPdfService.buildBadgePdf(
        details: details,
        badgeDoc: doc,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'badge-${details.registrationId}.pdf',
      );
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  Future<void> _downloadAttestation(
    RegistrationDetails details,
    RegistrationDocumentItem doc,
  ) async {
    setState(() => _busyPdf = true);
    try {
      final bytes = await DocumentPdfService.buildAttestationPdf(
        details: details,
        attestationDoc: doc,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'attestation-${details.registrationId}.pdf',
      );
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  Future<void> _openPaySimulator() async {
    final attemptId = await ref
        .read(registrationsRepositoryProvider)
        .retryPaymentByToken(_activeToken);
    final base = Env.effectivePublicBaseUrl;
    final url = attemptId != null
        ? '$base/web-public/pay.html?attempt_id=$attemptId&token=${Uri.encodeComponent(_activeToken)}'
        : '$base/web-public/pay.html?token=${Uri.encodeComponent(_activeToken)}';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final roles =
        ref.watch(myRolesProvider).valueOrNull ?? const <RoleAssignment>[];
    final detailsAsync = _activeToken.isEmpty
        ? null
        : ref.watch(registrationByTokenProvider(_activeToken));

    final publicView = _activeToken.isNotEmpty;
    return AppScaffold(
      title: StringsFr.myRegistrationTitle,
      currentRoute: '/registration',
      navItems: publicView ? const <AppNavItem>[] : navItemsForRoles(roles),
      userLabel: roles.isNotEmpty ? roles.first.fullName : 'Participant public',
      onNavigate: (r) => context.go(r),
      body: SingleChildScrollView(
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
                    TextField(
                      controller: _tokenCtrl,
                      decoration: const InputDecoration(
                        labelText: StringsFr.tokenInputLabel,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        setState(() => _activeToken = _tokenCtrl.text.trim());
                      },
                      child: const Text(StringsFr.loadRegistrationAction),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (detailsAsync != null)
              detailsAsync.when(
                loading: () => const LoadingView(),
                error: (err, _) => ErrorView(
                  message: err.toString(),
                  onRetry: () =>
                      ref.invalidate(registrationByTokenProvider(_activeToken)),
                ),
                data: (details) {
                  if (details == null) {
                    return const EmptyView(
                      message:
                          'Aucune inscription active trouvée pour ce jeton.',
                    );
                  }
                  final receipt = details.docOfType('receipt');
                  final badge = details.docOfType('badge');
                  final attestation = details.docOfType('attestation');

                  return Card(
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
                                  details.eventTitle,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              StatusChip(status: details.status),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('Participant : ${details.fullName}'),
                          Text('Catégorie : ${details.categoryName}'),
                          Text(
                            'Montant : ${AppFormatters.formatDzd(details.amountDue)}',
                          ),
                          Text(
                            'Présence (ATS) : ${details.checkedInAt != null ? AppFormatters.formatDateTime(details.checkedInAt!) : "Non pointée"}',
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              if (details.status == 'pending_payment')
                                FilledButton.icon(
                                  onPressed: _openPaySimulator,
                                  icon: const Icon(Icons.payment),
                                  label: const Text(StringsFr.payOnlineAction),
                                ),
                              if (receipt != null)
                                FilledButton.icon(
                                  onPressed: _busyPdf
                                      ? null
                                      : () =>
                                            _downloadReceipt(details, receipt),
                                  icon: const Icon(Icons.receipt_long),
                                  label: const Text(
                                    StringsFr.downloadReceiptPdf,
                                  ),
                                ),
                              if (badge != null)
                                FilledButton.icon(
                                  onPressed: _busyPdf
                                      ? null
                                      : () => _downloadBadge(details, badge),
                                  icon: const Icon(Icons.badge),
                                  label: const Text(StringsFr.downloadBadgePdf),
                                ),
                              if (attestation != null)
                                FilledButton.icon(
                                  onPressed: _busyPdf
                                      ? null
                                      : () => _downloadAttestation(
                                          details,
                                          attestation,
                                        ),
                                  icon: const Icon(Icons.workspace_premium),
                                  label: const Text(
                                    StringsFr.downloadAttestationPdf,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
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
