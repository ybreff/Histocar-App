import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/auth_entities.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/ui/theme.dart';
import '../../domain/entities/auth_state.dart';
import '../../domain/repositories/saved_login_store.dart';
import '../providers/biometric_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  bool _obscure = true;
  bool _autoTried = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Si hay acceso con huella activado (p. ej. la sesión venció), se pide apenas se sabe.
    ref.listenManual(biometricProvider, (_, bio) {
      if (bio.loaded && bio.enabled && !_autoTried && mounted) {
        _autoTried = true;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _signInWithBiometrics(),
        );
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(sessionManagerProvider)
          .login(_email.text, _password.text);
      if (result is LoginMfaRequired && mounted) {
        setState(() => _error = mfaUnsupportedMessage);
      } else {
        // Acaba de ingresar su clave: no hace falta pedirle la huella. Y se le ofrece activarla.
        final bio = ref.read(biometricProvider.notifier)..markUnlocked();
        bio.offerEnrollment(
          SavedLogin(identifier: _email.text.trim(), password: _password.text),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _signInWithBiometrics() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final outcome = await ref.read(biometricProvider.notifier).signIn();
      if (!mounted) return;
      setState(() {
        _error = switch (outcome) {
          BiometricSignIn.invalidated => 'Tu contraseña cambió. Ingresá con tu contraseña para volver a activar la huella.',
          BiometricSignIn.mfaRequired => mfaUnsupportedMessage,
          _ => null,
        };
      });
    } catch (e) {
      if (mounted) setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authStateProvider);
    final bio = ref.watch(biometricProvider);
    final notice = state is AuthUnauthenticated
        ? switch (state.reason) {
            SignOutReason.expired => sessionExpiredMessage,
            SignOutReason.loggedOut => loggedOutMessage,
            SignOutReason.none => null,
          }
        : null;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Image.asset(
                        'assets/images/logo.png',
                        height: 120,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox(height: 140),
                      ),
                      const SizedBox(height: 8),
                      Text.rich(
                        const TextSpan(
                          children: [
                            TextSpan(
                              text: 'Histo',
                              style: TextStyle(color: AppColors.primary),
                            ),
                            TextSpan(
                              text: 'Car',
                              style: TextStyle(color: AppColors.accent),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Ingresá a tu taller',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Usá tu email y tu contraseña para continuar.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      if (notice != null)
                        _Banner(
                          notice,
                          color: theme.colorScheme.secondaryContainer,
                        ),
                      if (_error != null)
                        _Banner(
                          _error!,
                          color: theme.colorScheme.errorContainer,
                          key: const Key('login-error'),
                        ),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        autofillHints: const [
                          AutofillHints.username,
                          AutofillHints.email,
                        ],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Email o usuario',
                          helperText: 'Tu email, o tu usuario con el código del taller (usuario@taller).',
                        ),
                        // Email (`a@b.uy`) o usuario compuesto (`usuario@taller`): ambos llevan "@".
                        validator: (v) => (v == null || !v.contains('@'))
                            ? 'Ingresá tu email o tu usuario (usuario@taller).'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Contraseña',
                          suffixIcon: IconButton(
                            tooltip: _obscure
                                ? 'Mostrar contraseña'
                                : 'Ocultar contraseña',
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Ingresá tu contraseña.'
                            : null,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Ingresar'),
                      ),
                      if (bio.loaded && bio.enabled) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _submitting ? null : _signInWithBiometrics,
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('Entrar con huella'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {required this.color, super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: Text(text)),
    ),
  );
}
