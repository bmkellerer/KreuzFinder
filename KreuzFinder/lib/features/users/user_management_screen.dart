import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/app_user.dart';
import '../../state/providers.dart';
import 'condition_management_screen.dart';
import 'municipality_management_screen.dart';

class UserManagementScreen extends ConsumerWidget {
  const UserManagementScreen({super.key});

  Future<void> _editUser(
    BuildContext context,
    WidgetRef ref, [
    AppUser? user,
  ]) async {
    final username = TextEditingController(text: user?.username ?? '');
    final fullName = TextEditingController(text: user?.fullName ?? '');
    final password = TextEditingController();
    final passwordConfirmation = TextEditingController();
    var role = user?.role ?? 'user';
    var obscurePassword = true;
    var obscureConfirmation = true;
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            user == null ? 'Benutzer hinzufügen' : 'Benutzer bearbeiten',
          ),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                TextFormField(
                  controller: username,
                  decoration: const InputDecoration(labelText: 'Benutzername'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Benutzername erforderlich'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: fullName,
                  decoration: const InputDecoration(
                    labelText: 'Vollständiger Name',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Name erforderlich'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Rolle'),
                  items: const [
                    DropdownMenuItem(value: 'user', child: Text('Benutzer')),
                    DropdownMenuItem(
                      value: 'admin',
                      child: Text('Administrator'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => role = value);
                  },
                ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: password,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: user == null
                            ? 'Passwort *'
                            : 'Neues Passwort (optional)',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: obscurePassword
                              ? 'Passwort anzeigen'
                              : 'Passwort verbergen',
                          onPressed: () => setDialogState(
                            () => obscurePassword = !obscurePassword,
                          ),
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (user != null &&
                            (value == null || value.isEmpty)) {
                          return null;
                        }
                        if (value == null || value.length < 8) {
                          return 'Mindestens 8 Zeichen';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: passwordConfirmation,
                      obscureText: obscureConfirmation,
                      decoration: InputDecoration(
                        labelText: 'Passwort bestätigen',
                        prefixIcon: const Icon(Icons.lock_reset_outlined),
                        suffixIcon: IconButton(
                          tooltip: obscureConfirmation
                              ? 'Passwort anzeigen'
                              : 'Passwort verbergen',
                          onPressed: () => setDialogState(
                            () => obscureConfirmation =
                                !obscureConfirmation,
                          ),
                          icon: Icon(
                            obscureConfirmation
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (user != null &&
                            password.text.isEmpty &&
                            passwordConfirmation.text.isEmpty) {
                          return null;
                        }
                        if (value != password.text) {
                          return 'Die Passwörter stimmen nicht überein';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Speichern'),
            ),
          ],
        ),
      ),
    );
    if (result != true || !context.mounted) {
      username.dispose();
      fullName.dispose();
      password.dispose();
      passwordConfirmation.dispose();
      return;
    }
    try {
      await ref
          .read(appControllerProvider)
          .saveUser(
            id: user?.id,
            username: username.text,
            fullName: fullName.text,
            role: role,
            password: password.text.isEmpty ? null : password.text,
          );
    } catch (error) {
      if (context.mounted) _showError(context, error);
    } finally {
      username.dispose();
      fullName.dispose();
      password.dispose();
      passwordConfirmation.dispose();
    }
  }

  Future<void> _deleteUser(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Benutzer löschen?'),
        content: Text('„${user.fullName}“ wird dauerhaft entfernt.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(appControllerProvider).deleteUser(user);
    } catch (error) {
      if (context.mounted) _showError(context, error);
    }
  }

  void _showError(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Benutzer',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Gemeinden verwalten',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MunicipalityManagementScreen(),
                ),
              ),
              icon: const Icon(Icons.location_city_outlined),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Zustände verwalten',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ConditionManagementScreen(),
                ),
              ),
              icon: const Icon(Icons.health_and_safety_outlined),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Benutzer hinzufügen',
              onPressed: () => _editUser(context, ref),
              icon: const Icon(Icons.person_add_alt),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text('${controller.users.length} lokale Konten'),
        const SizedBox(height: 16),
        const Card(
          child: ListTile(
            leading: Icon(Icons.shield_outlined),
            title: Text('Lokale Benutzerkonten'),
            subtitle: Text(
              'Konten werden lokal mit Benutzername und Passwort verwaltet. '
              'Passwörter werden nicht als Klartext gespeichert.',
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final user in controller.users)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                child: Text(user.fullName.characters.first.toUpperCase()),
              ),
              title: Text(user.fullName),
              subtitle: Text(
                '@${user.username} · ${user.isAdmin ? 'Administrator' : 'Benutzer'}',
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') _editUser(context, ref, user);
                  if (value == 'delete') _deleteUser(context, ref, user);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Bearbeiten')),
                  PopupMenuItem(value: 'delete', child: Text('Löschen')),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
