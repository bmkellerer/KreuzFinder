import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/municipality.dart';
import '../../state/providers.dart';

class MunicipalityManagementScreen extends ConsumerWidget {
  const MunicipalityManagementScreen({super.key});

  Future<void> _editMunicipality(
    BuildContext context, {
    required WidgetRef ref,
    Municipality? municipality,
  }) async {
    final nameController = TextEditingController(
      text: municipality?.name ?? '',
    );
    final districtController = TextEditingController(
      text: municipality?.district ?? '',
    );
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          municipality == null ? 'Gemeinde hinzufügen' : 'Gemeinde ändern',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Gemeindename'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: districtController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Landkreis'),
              onSubmitted: (_) {
                if (nameController.text.trim().isNotEmpty) {
                  Navigator.pop(dialogContext, true);
                }
              },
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
              if (nameController.text.trim().isNotEmpty) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (result != true || !context.mounted) {
      nameController.dispose();
      districtController.dispose();
      return;
    }
    try {
      await ref
          .read(appControllerProvider)
          .saveMunicipality(
            previousName: municipality?.name,
            name: nameController.text,
            district: districtController.text,
          );
    } catch (error) {
      if (context.mounted) _showError(context, error);
    } finally {
      nameController.dispose();
      districtController.dispose();
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gemeinde löschen?'),
        content: Text('„$name“ aus der Gemeindeliste entfernen?'),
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
      await ref.read(appControllerProvider).deleteMunicipality(name);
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
    final municipalities = ref.watch(appControllerProvider).municipalityRecords;
    return Scaffold(
      appBar: AppBar(title: const Text('Gemeinden')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editMunicipality(context, ref: ref),
        icon: const Icon(Icons.add),
        label: const Text('Gemeinde hinzufügen'),
      ),
      body: municipalities.isEmpty
          ? const Center(child: Text('Noch keine Gemeinden eingetragen.'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: municipalities.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final municipality = municipalities[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.location_city_outlined),
                    title: Text(municipality.name),
                    subtitle: municipality.district.isEmpty
                        ? null
                        : Text(municipality.district),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') {
                          _editMunicipality(
                            context,
                            ref: ref,
                            municipality: municipality,
                          );
                        } else {
                          _delete(context, ref, municipality.name);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Umbenennen')),
                        PopupMenuItem(value: 'delete', child: Text('Löschen')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
