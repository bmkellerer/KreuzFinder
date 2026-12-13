import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/cross_record.dart';
import '../../core/widgets/stored_photo.dart';
import '../../domain/entities/cross_type.dart';
import '../../core/services/cross_export_service.dart';
import '../../core/services/osm_export_service.dart';
import '../../state/app_controller.dart';
import '../../state/providers.dart';

class CrossListScreen extends ConsumerStatefulWidget {
  const CrossListScreen({super.key});

  @override
  ConsumerState<CrossListScreen> createState() => _CrossListScreenState();
}

class _CrossListScreenState extends ConsumerState<CrossListScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      await ref.read(appControllerProvider).load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', '')),
          ),
        );
      }
    }
  }

  Future<void> _exportOsm(List<CrossRecord> crosses) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('OSM-XML vorbereiten?'),
        content: const Text(
          'Es wird eine Datei für die Prüfung in JOSM erstellt, aber nichts '
          'zu OpenStreetMap hochgeladen. Prüfe Standort, Duplikate und '
          'Nutzungsrechte vor einer Veröffentlichung. Als entfernt markierte '
          'Kreuze und Eigentümer- oder Pflegepersonenangaben werden nicht exportiert.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Datei erstellen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final xml = const OsmExportService().createXml(crosses);
      await ref
          .read(appControllerProvider)
          .documentStorage
          .exportFile(
            fileName:
                'kreuzfinder-osm-${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.osm',
            mimeType: 'application/xml',
            bytes: Uint8List.fromList(utf8.encode(xml)),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OSM-Datei für manuelle Prüfung erstellt.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', '')),
          ),
        );
      }
    }
  }

  Future<void> _exportData(
    List<CrossRecord> crosses,
    CrossExportFormat format,
  ) async {
    try {
      final export = const CrossExportService().createExport(crosses, format);
      await ref
          .read(appControllerProvider)
          .documentStorage
          .exportFile(
            fileName:
                'kreuzfinder-${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.${export.extension}',
            mimeType: export.mimeType,
            bytes: export.bytes,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${export.extension.toUpperCase()}-Export erstellt.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', '')),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final crosses = controller.filteredCrosses;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'KreuzFinder',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Gefilterte Kreuze exportieren',
                    enabled: crosses.isNotEmpty,
                    onSelected: (format) {
                      switch (format) {
                        case 'osm':
                          _exportOsm(crosses);
                        case 'csv':
                          _exportData(crosses, CrossExportFormat.csv);
                        case 'json':
                          _exportData(crosses, CrossExportFormat.json);
                        case 'gpx':
                          _exportData(crosses, CrossExportFormat.gpx);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'csv', child: Text('CSV')),
                      PopupMenuItem(value: 'json', child: Text('JSON')),
                      PopupMenuItem(value: 'gpx', child: Text('GPX')),
                      PopupMenuDivider(),
                      PopupMenuItem(value: 'osm', child: Text('OSM-XML')),
                    ],
                    child: const Icon(Icons.file_download_outlined),
                  ),
                  IconButton(
                    tooltip: 'Aktualisieren',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              Text(
                '${controller.crosses.length} dokumentierte ${controller.crosses.length == 1 ? 'Stätte' : 'Stätten'}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _searchController,
                onChanged: controller.setSearch,
                decoration: InputDecoration(
                  hintText: 'Titel, Gemeinde, Typ, Zustand, Benutzer',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            controller.setSearch('');
                          },
                          icon: const Icon(Icons.clear),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              _FilterBar(controller: controller),
            ],
          ),
        ),
        Expanded(
          child: controller.isLoading && crosses.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : crosses.isEmpty
              ? _EmptyState(hasFilters: controller.crosses.isNotEmpty)
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: crosses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _CrossCard(
                      cross: crosses[index],
                      onTap: () =>
                          context.push<void>('/cross/${crosses[index].id}'),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final municipalities = controller.municipalities;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterDropdown(
            label: 'Gemeinde',
            value: controller.municipalityFilter,
            values: municipalities,
            onChanged: (value) =>
                controller.setFilters(municipality: value ?? ''),
          ),
          const SizedBox(width: 8),
          _FilterDropdown(
            label: 'Zustand',
            value: controller.conditionFilter,
            values: controller.conditions
                .map((condition) => condition.name)
                .toList(),
            onChanged: (value) => controller.setFilters(condition: value ?? ''),
          ),
          const SizedBox(width: 8),
          _FilterDropdown(
            label: 'Typ',
            value: controller.typeFilter,
            values: crossTypes,
            onChanged: (value) => controller.setFilters(type: value ?? ''),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<CrossSort>(
            tooltip: 'Sortierung',
            initialValue: controller.sort,
            onSelected: (value) => controller.setFilters(sort: value),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: CrossSort.newest,
                child: Text('Neueste zuerst'),
              ),
              PopupMenuItem(
                value: CrossSort.oldest,
                child: Text('Älteste zuerst'),
              ),
              PopupMenuItem(
                value: CrossSort.alphabetical,
                child: Text('Alphabetisch'),
              ),
            ],
            child: const Chip(
              avatar: Icon(Icons.sort, size: 18),
              label: Text('Sortieren'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> values;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: '', child: Text('Alle $label')),
      ...values.map(
        (entry) => DropdownMenuItem(value: entry, child: Text(entry)),
      ),
    ];
    final selected = items.any((item) => item.value == value) ? value : '';
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: selected,
        borderRadius: BorderRadius.circular(14),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasFilters});

  final bool hasFilters;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasFilters ? Icons.search_off : Icons.add_location_alt_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              hasFilters
                  ? 'Keine passenden Einträge'
                  : 'Noch keine Kreuze erfasst',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              hasFilters ? 'Passe die Suche oder Filter an.' : 'Erfasse das erste Feld- oder Wegekreuz mit Foto und GPS-Position.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _CrossCard extends StatelessWidget {
  const _CrossCard({required this.cross, required this.onTap});

  final CrossRecord cross;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(
      int.parse(cross.condition.color.substring(1), radix: 16) + 0xFF000000,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            SizedBox(
              width: 112,
              height: 132,
              child: cross.mainPhoto == null
                  ? const ColoredBox(
                      color: Color(0xFFE7ECE7),
                      child: Icon(Icons.add_a_photo_outlined, size: 34),
                    )
                  : StoredPhoto(
                      path: cross.mainPhoto!.photoPath,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: Color(0xFFE7ECE7),
                        child: Icon(Icons.broken_image_outlined, size: 34),
                      ),
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cross.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${cross.type} · ${cross.municipality}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            cross.condition.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(
                          Icons.photo_library_outlined,
                          size: 15,
                          color: Theme.of(context).colorScheme.secondary,
                        ),
                        const SizedBox(width: 4),
                        Text('${cross.photoCount}'),
                        const Spacer(),
                        Text(
                          DateFormat('dd.MM.yyyy').format(cross.createdAt),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
