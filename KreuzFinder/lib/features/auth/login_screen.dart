import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/providers.dart';
import '../privacy/imprint_screen.dart';
import '../privacy/privacy_notice_screen.dart';
import 'registration_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSigningIn = false;
  bool _obscurePassword = true;

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSigningIn = true);
    try {
      await ref
          .read(appControllerProvider)
          .signIn(_usernameController.text, _passwordController.text);
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
    );
  }

  Future<void> _showPasswordRecovery() async {
    final controller = ref.read(appControllerProvider);
    if (controller.isCloudAuthEnabled) {
      final email = _usernameController.text.trim();
      if (email.isEmpty) {
        _showError(StateError('Gib zuerst deine E-Mail-Adresse ein.'));
        return;
      }
      try {
        await controller.sendPasswordReset(email);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Falls das Konto existiert, wurde eine E-Mail gesendet.',
              ),
            ),
          );
        }
      } catch (error) {
        if (mounted) _showError(error);
      }
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.lock_reset_outlined),
        title: const Text('Passwort vergessen?'),
        content: const Text(
          'Dieses Konto wird nur lokal auf diesem Gerät gespeichert. '
          'Es gibt keinen E-Mail- oder Online-Reset. Bitte den Administrator '
          'dieser Installation, in der Benutzerverwaltung ein neues Passwort '
          'zu setzen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Verstanden'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final users = controller.users;
    final isCloudAuthEnabled = controller.isCloudAuthEnabled;
    if (users.isEmpty) {
      return Scaffold(
        body: Center(
          child: FilledButton.icon(
            onPressed: () async {
              try {
                await ref.read(appControllerProvider).load();
              } catch (error) {
                if (context.mounted) _showError(error);
              }
            },
            icon: const Icon(Icons.refresh),
            label: const Text('Benutzer laden'),
          ),
        ),
      );
    }
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(
                    Icons.add_location_alt,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'KreuzFinder',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Feldkreuze und Denkmäler dokumentieren',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 32),
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _usernameController,
                        keyboardType: isCloudAuthEnabled
                            ? TextInputType.emailAddress
                            : TextInputType.text,
                        textInputAction: TextInputAction.next,
                        autofillHints: isCloudAuthEnabled
                            ? const [AutofillHints.email]
                            : const [AutofillHints.username],
                        decoration: InputDecoration(
                          labelText: isCloudAuthEnabled
                              ? 'E-Mail-Adresse'
                              : 'Benutzername',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? isCloudAuthEnabled
                                  ? 'Bitte E-Mail-Adresse eingeben'
                                  : 'Bitte Benutzername eingeben'
                            : isCloudAuthEnabled &&
                                  !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                      .hasMatch(value.trim())
                            ? 'Bitte gültige E-Mail-Adresse eingeben'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _signIn(),
                        decoration: InputDecoration(
                          labelText: 'Passwort',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Passwort anzeigen'
                                : 'Passwort verbergen',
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
                        validator: (value) => value == null || value.isEmpty
                            ? 'Bitte Passwort eingeben'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _isSigningIn ? null : _signIn,
                        icon: _isSigningIn
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.login),
                        label: const Text('Anmelden'),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: _isSigningIn ? null : _showPasswordRecovery,
                        child: const Text('Passwort vergessen?'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _isSigningIn
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const RegistrationScreen(),
                          ),
                        ),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Registrieren'),
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: _isSigningIn
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const PrivacyNoticeScreen(previewOnly: true),
                          ),
                        ),
                  icon: const Icon(Icons.policy_outlined),
                  label: const Text('Datenschutzhinweise lesen'),
                ),
                TextButton.icon(
                  onPressed: _isSigningIn
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ImprintScreen(),
                          ),
                        ),
                  icon: const Icon(Icons.info_outline),
                  label: const Text('Impressum'),
                ),
                const SizedBox(height: 8),
                Text(
                  isCloudAuthEnabled
                      ? 'Die Anmeldung erfolgt über Supabase. Kreuzdaten bleiben bis zur Synchronisierung lokal.'
                      : 'Konten und Daten werden lokal auf diesem Gerät gespeichert.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
