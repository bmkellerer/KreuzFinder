import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/condition.dart';
import '../../state/providers.dart';

class ConditionManagementScreen extends ConsumerWidget {
  const ConditionManagementScreen({super.key});

  Future<void> _editCondition(
    BuildContext context,
    WidgetRef ref, [
    Condition? condition,
  ]) async {
    final name = TextEditingController(text: condition?.name ?? '');
    final color = TextEditingController(text: condition?.color ?? '#2E7D32');
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          condition == null ? 'Zustand hinzufügen' : 'Zustand bearbeiten',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: color,
              decoration: const InputDecoration(
                labelText: 'Farbe als Hexwert',
                hintText: '#2E7D32',
              ),
              onChanged: (_) {},
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isNotEmpty) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (result != true || !context.mounted) {
      name.dispose();
      color.dispose();
      return;
    }
    try {
      await ref
          .read(appControllerProvider)
          .saveCondition(id: condition?.id, name: name.text, color: color.text);
    } catch (error) {
      if (context.mounted) _showError(context, error);
    } finally {
      name.dispose();
      color.dispose();
    }
  }

  Future<void> _deleteCondition(
    BuildContext context,
    WidgetRef ref,
    Condition condition,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Zustand löschen?'),
        content: Text('„${condition.name}“ dauerhaft entfernen?'),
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
      await ref.read(appControllerProvider).deleteCondition(condition);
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
    final conditions = ref.watch(appControllerProvider).conditions;
    return Scaffold(
      appBar: AppBar(title: const Text('Zustände')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editCondition(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Zustand hinzufügen'),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: conditions.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final condition = conditions[index];
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: _colorFromHex(condition.color),
              ),
              title: Text(condition.name),
              subtitle: Text(condition.color),
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') _editCondition(context, ref, condition);
                  if (value == 'delete') {
                    _deleteCondition(context, ref, condition);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Bearbeiten')),
                  PopupMenuItem(value: 'delete', child: Text('Löschen')),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Color _colorFromHex(String value) {
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return Colors.grey;
    }
    return Color(int.parse(value.substring(1), radix: 16) + 0xFF000000);
  }
}
