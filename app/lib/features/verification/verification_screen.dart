import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/brand_logo.dart';
import '../../core/env.dart';

class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() =>
      _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen> {
  final _codeController = TextEditingController();
  bool _opening = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;
    setState(() => _opening = true);
    final uri = Uri.parse(
      '${Env.effectivePublicBaseUrl}/web-public/verify.html'
      '?code=${Uri.encodeComponent(code)}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const BrandLogo(height: 32),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            margin: const EdgeInsetsDirectional.all(16),
            child: Padding(
              padding: const EdgeInsetsDirectional.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Vérifier une attestation',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Saisissez le code de vérification imprimé sur le document.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _codeController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _verify(),
                    decoration: const InputDecoration(
                      labelText: 'Code de vérification',
                      prefixIcon: Icon(Icons.qr_code),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _opening ? null : _verify,
                    icon: const Icon(Icons.verified_user_outlined),
                    label: Text(
                      _opening ? 'Vérification…' : 'Vérifier',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
