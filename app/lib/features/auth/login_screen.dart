import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_provider.dart';
import '../../core/env.dart';
import '../../core/strings_fr.dart';
import '../../core/brand_logo.dart';
import '../../core/theme_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn({String? email, String? password}) async {
    final targetEmail = email ?? _emailController.text.trim();
    final targetPassword = password ?? _passwordController.text;

    if (email == null && !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .signInWithPassword(email: targetEmail, password: targetPassword);
      ref.invalidate(myRolesProvider);
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = StringsFr.loginFailed;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Changer le thème',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(
                  Theme.of(context).brightness,
                ),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 820;
            final form = _buildLoginCard(context);
            final demo = Env.isDemo ? _buildDemoCard(context) : null;
            return SingleChildScrollView(
              padding: const EdgeInsetsDirectional.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: wide && demo != null
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: form),
                            const SizedBox(width: 24),
                            Expanded(child: demo),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            form,
                            if (demo != null) ...[
                              const SizedBox(height: 16),
                              demo,
                            ],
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

  Widget _buildLoginCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const BrandLogo(height: 44),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                StringsFr.loginTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                StringsFr.loginSubtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: StringsFr.emailLabel,
                  hintText: StringsFr.emailHint,
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (val) {
                  final value = val?.trim() ?? '';
                  if (value.isEmpty) return StringsFr.emailRequired;
                  if (!value.contains('@')) return StringsFr.emailInvalid;
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _signIn(),
                decoration: InputDecoration(
                  labelText: StringsFr.passwordLabel,
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Afficher le mot de passe'
                        : 'Masquer le mot de passe',
                    onPressed: () => setState(
                      () => _obscurePassword = !_obscurePassword,
                    ),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (val) =>
                    (val ?? '').isEmpty ? StringsFr.passwordRequired : null,
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submitting ? null : () => _signIn(),
                child: _submitting
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onPrimary,
                        ),
                      )
                    : const Text(StringsFr.signInButton),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () async {
                    final email = _emailController.text.trim();
                    if (email.isEmpty || !email.contains('@')) {
                      setState(() => _errorMessage = StringsFr.emailInvalid);
                      return;
                    }
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await ref
                          .read(authRepositoryProvider)
                          .resetPasswordForEmail(email);
                      if (mounted) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Si le compte existe, un e-mail de réinitialisation a été envoyé.',
                            ),
                          ),
                        );
                      }
                    } catch (_) {
                      if (mounted) {
                        setState(
                          () => _errorMessage =
                              'Réinitialisation momentanément indisponible.',
                        );
                      }
                    }
                  },
                  child: const Text('Mot de passe oublié'),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => context.go('/public'),
                icon: const Icon(Icons.public),
                label: const Text(StringsFr.viewPublicPortal),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDemoCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              StringsFr.demoPickerTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              StringsFr.demoPickerSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            FutureBuilder(
              future: ref.read(supabaseClientProvider).rpc('rpc_demo_accounts'),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsetsDirectional.all(12),
                    child: LinearProgressIndicator(),
                  );
                }
                if (snapshot.hasError) {
                  return const Text(
                    'Comptes de démonstration indisponibles : SQL 0016 en attente.',
                  );
                }
                final rows = snapshot.data as List<dynamic>? ?? const <dynamic>[];
                if (rows.isEmpty) {
                  return const Text('Aucun compte de démonstration disponible.');
                }
                return Column(
                  children: rows.map<Widget>((row) {
                    final account = Map<String, dynamic>.from(row as Map);
                    final label = account['label'] as String? ?? 'Compte démo';
                    final roleSummary =
                        account['role_summary'] as String? ?? 'Rôle non renseigné';
                    final email = account['email'] as String? ?? '';
                    final initial = label.trim().isEmpty
                        ? '?'
                        : label.trimLeft()[0].toUpperCase();
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsetsDirectional.all(10),
                        decoration: BoxDecoration(
                          border: Border.all(color: theme.colorScheme.outline),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor:
                                  theme.colorScheme.primaryContainer,
                              foregroundColor:
                                  theme.colorScheme.onPrimaryContainer,
                              child: Text(initial),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$label ($roleSummary)',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    email,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: _submitting
                                  ? null
                                  : () {
                                      _emailController.text = email;
                                      _passwordController.text =
                                          kDemoSharedPassword;
                                      _signIn(
                                        email: email,
                                        password: kDemoSharedPassword,
                                      );
                                    },
                              child: const Text(StringsFr.demoUseAccount),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(growable: false),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
