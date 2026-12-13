import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/public_cross_link.dart';
import '../../core/services/location_service.dart';
import '../../core/widgets/stored_photo.dart';
import '../../domain/entities/history_entry.dart';
import '../../domain/entities/cross_photo.dart';
import '../../domain/entities/cross_record.dart';
import '../../state/providers.dart';
import '../map/cross_map_screen.dart';
import 'cross_editor_screen.dart';

class CrossDetailScreen extends ConsumerStatefulWidget {
  const CrossDetailScreen({super.key, required this.crossId});

  final int crossId;

  @override
  ConsumerState<CrossDetailScreen> createState() => _CrossDetailScreenState();
}

class _CrossDetailScreenState extends ConsumerState<CrossDetailScreen> {
  double? _distanceMeters;
  bool _isMeasuring = false;

  Future<void> _measureDistance(CrossRecord cross) async {
    setState(() => _isMeasuring = true);
    try {
      final position = await LocationService().getCurrentPosition();
      if (!mounted) return;
      setState(
        () => _distanceMeters = ref
            .read(appControllerProvider)
            .distanceTo(cross, position.latitude, position.longitude),
      );
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    } finally {
      if (mounted) setState(() => _isMeasuring = false);
    }
  }

  Future<void> _exportQrImage(String link, int crossId) async {
    try {
      final storage = ref.read(appControllerProvider).documentStorage;
      final imageData = await QrPainter(
        data: link,
        version: QrVersions.auto,
      ).toImageData(1024, format: ui.ImageByteFormat.png);
      if (imageData == null) {
        throw StateError('Der QR-Code konnte nicht erstellt werden.');
      }
      await storage.exportFile(
        fileName: 'kreuzfinder-qr-$crossId.png',
        mimeType: 'image/png',
        bytes: imageData.buffer.asUint8List(
          imageData.offsetInBytes,
          imageData.lengthInBytes,
        ),
      );
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    }
  }

  Future<void> _navigateTo(CrossRecord cross) async {
    try {
      final position = await LocationService().getCurrentPosition();
      final uri = Uri.https('www.openstreetmap.org', '/directions', {
        'engine': 'fossgis_osrm_car',
        'route':
            '${position.latitude},${position.longitude};'
            '${cross.latitude},${cross.longitude}',
      });
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        _showMessage('Die Navigation konnte nicht geöffnet werden.');
      }
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    }
  }

  Future<void> _delete(CrossRecord cross) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eintrag löschen?'),
        content: Text(
          '„${cross.title}“ und alle zugehörigen Fotos und Dokumente entfernen?',
        ),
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
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(appControllerProvider).deleteCross(cross);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    }
  }

  Future<void> _showQrCode(CrossRecord cross) async {
    final link = PublicCrossLink.forCross(cross.id).toString();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('QR-Code am Kreuz'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(data: link, size: 240, backgroundColor: Colors.white),
            const SizedBox(height: 12),
            const Text(
              'Der Code verweist auf den KreuzFinder-Datensatz. '
              'Die öffentliche Detailseite wird mit dem Webportal bereitgestellt.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (context.mounted) Navigator.pop(context);
              if (mounted) _showMessage('KreuzFinder-Link kopiert.');
            },
            icon: const Icon(Icons.copy),
            label: const Text('Link kopieren'),
          ),
          TextButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              await _exportQrImage(link, cross.id);
            },
            icon: const Icon(Icons.download_outlined),
            label: const Text('QR speichern'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportDocument(
    String path,
    String name,
    String mimeType,
  ) async {
    try {
      final storage = ref.read(appControllerProvider).documentStorage;
      final bytes = await storage.loadDocument(path);
      if (bytes == null) {
        throw StateError(
          'Die gespeicherte Dokumentdatei wurde nicht gefunden.',
        );
      }
      await storage.exportFile(
        fileName: name,
        mimeType: mimeType,
        bytes: bytes,
      );
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final crosses = ref.watch(appControllerProvider).crosses;
    CrossRecord? cross;
    for (final entry in crosses) {
      if (entry.id == widget.crossId) {
        cross = entry;
        break;
      }
    }
    if (cross == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Der Eintrag wurde nicht gefunden.')),
      );
    }
    final record = cross;
    final controller = ref.read(appControllerProvider);
    final canEdit = controller.canEdit(record);
    final mainPhoto = record.mainPhoto;
    final galleryPhotos = mainPhoto == null
        ? record.photos
        : [
            mainPhoto,
            ...record.photos.where(
              (photo) => photo.photoPath != mainPhoto.photoPath,
            ),
          ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Details'),
        actions: [
          IconButton(
            tooltip: 'QR-Code für den KreuzFinder-Datensatz anzeigen',
            onPressed: () => _showQrCode(record),
            icon: const Icon(Icons.qr_code_2),
          ),
          if (canEdit)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CrossEditorScreen(cross: record),
                    ),
                  );
                } else if (value == 'delete') {
                  _delete(record);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Bearbeiten'),
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Löschen'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _PhotoGallery(photos: galleryPhotos),
          const SizedBox(height: 20),
          Text(
            record.title,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            '${record.type} · ${record.municipality}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (record.description.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(record.description),
          ],
          if (record.notes?.isNotEmpty == true) ...[
            const SizedBox(height: 10),
            Text(
              'Bemerkungen: ${record.notes}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.circle,
                    color: _colorFromHex(record.condition.color),
                  ),
                  title: const Text('Zustand'),
                  subtitle: Text(record.condition.name),
                ),
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('GPS-Koordinaten'),
                  subtitle: Text(
                    '${record.latitude.toStringAsFixed(6)}, ${record.longitude.toStringAsFixed(6)}',
                  ),
                  trailing: _isMeasuring
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : IconButton(
                          tooltip: 'Entfernung zum eigenen Standort',
                          onPressed: () => _measureDistance(record),
                          icon: const Icon(Icons.my_location),
                        ),
                ),
                if (record.altitude != null)
                  ListTile(
                    leading: const Icon(Icons.height),
                    title: const Text('Höhe über NN'),
                    subtitle: Text('${record.altitude!.toStringAsFixed(1)} m'),
                  ),
                if (record.gpsAccuracy != null)
                  ListTile(
                    leading: const Icon(Icons.gps_fixed),
                    title: const Text('GPS-Genauigkeit'),
                    subtitle: Text(
                      '± ${record.gpsAccuracy!.toStringAsFixed(1)} m',
                    ),
                  ),
                if (record.gpsAccuracy != null)
                  ListTile(
                    leading: const Icon(Icons.gps_fixed),
                    title: const Text('GPS-Genauigkeit'),
                    subtitle: Text(
                      '± ${record.gpsAccuracy!.toStringAsFixed(1)} m',
                    ),
                  ),
                if (_distanceMeters != null)
                  ListTile(
                    leading: const Icon(Icons.straighten),
                    title: const Text('Entfernung'),
                    subtitle: Text(_formatDistance(_distanceMeters!)),
                  ),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Ersteller'),
                  subtitle: Text(record.creatorName),
                ),
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: const Text('Erfasst am'),
                  subtitle: Text(
                    DateFormat('dd.MM.yyyy · HH:mm').format(record.createdAt),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_calendar_outlined),
                  title: const Text('Letzte Änderung'),
                  subtitle: Text(
                    DateFormat('dd.MM.yyyy · HH:mm').format(record.updatedAt),
                  ),
                ),
              ],
            ),
          ),
          if (record.constructionYear != null ||
              record.material != null ||
              record.inscription?.isNotEmpty == true ||
              record.caretaker?.isNotEmpty == true ||
              record.lastRenovatedAt != null)
            Card(
              child: Column(
                children: [
                  if (record.constructionYear != null)
                    ListTile(
                      leading: const Icon(Icons.calendar_today_outlined),
                      title: const Text('Baujahr'),
                      subtitle: Text('${record.constructionYear}'),
                    ),
                  if (record.material != null)
                    ListTile(
                      leading: const Icon(Icons.handyman_outlined),
                      title: const Text('Material'),
                      subtitle: Text(record.material!),
                    ),
                  if (record.inscription?.isNotEmpty == true)
                    ListTile(
                      leading: const Icon(Icons.format_quote_outlined),
                      title: const Text('Inschrift'),
                      subtitle: Text(record.inscription!),
                    ),
                  if (record.caretaker?.isNotEmpty == true)
                    ListTile(
                      leading: const Icon(Icons.person_pin_outlined),
                      title: const Text('Eigentümer / Pflegeperson'),
                      subtitle: Text(record.caretaker!),
                    ),
                  if (record.lastRenovatedAt != null)
                    ListTile(
                      leading: const Icon(Icons.home_repair_service_outlined),
                      title: const Text('Letzte Renovierung'),
                      subtitle: Text(
                        DateFormat('dd.MM.yyyy')
                            .format(record.lastRenovatedAt!),
                      ),
                    ),
                ],
              ),
            ),
          if (record.documents.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  const ListTile(
                    leading: Icon(Icons.folder_open_outlined),
                    title: Text('Historische Dokumente'),
                  ),
                  for (final document in record.documents)
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(document.fileName),
                      subtitle: Text(
                        DateFormat('dd.MM.yyyy').format(document.createdAt),
                      ),
                      trailing: const Icon(Icons.download_outlined),
                      onTap: () => _exportDocument(
                        document.documentPath,
                        document.fileName,
                        document.mimeType,
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _HistoryCard(crossId: record.id),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Karte')),
                        body: CrossMapScreen(focus: record),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Karte'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _navigateTo(record),
                  icon: const Icon(Icons.navigation_outlined),
                  label: const Text('Navigation'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _colorFromHex(String value) =>
      Color(int.parse(value.substring(1), radix: 16) + 0xFF000000);

  String _formatDistance(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(1)} km Luftlinie'
      : '${meters.round()} m Luftlinie';
}

class _HistoryCard extends ConsumerStatefulWidget {
  const _HistoryCard({required this.crossId});

  final int crossId;

  @override
  ConsumerState<_HistoryCard> createState() => _HistoryCardState();
}

class _HistoryCardState extends ConsumerState<_HistoryCard> {
  late Future<List<HistoryEntry>> _history;

  @override
  void initState() {
    super.initState();
    _history = ref
        .read(appControllerProvider)
        .getHistoryEntries(widget.crossId);
  }

  @override
  void didUpdateWidget(covariant _HistoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.crossId != widget.crossId) {
      _history = ref
          .read(appControllerProvider)
          .getHistoryEntries(widget.crossId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: FutureBuilder<List<HistoryEntry>>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Änderungshistorie'),
              subtitle: Text(_cleanError(snapshot.error!)),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const ListTile(
              leading: Icon(Icons.history),
              title: Text('Änderungshistorie'),
              trailing: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          final entries = snapshot.data ?? const <HistoryEntry>[];
          return Column(
            children: [
              const ListTile(
                leading: Icon(Icons.history),
                title: Text('Änderungshistorie'),
              ),
              if (entries.isEmpty)
                const ListTile(title: Text('Noch keine Änderungen erfasst.')),
              for (final entry in entries)
                ListTile(
                  dense: true,
                  title: Text(entry.action),
                  subtitle: Text(
                    [
                      if (entry.oldValue != null) 'Alt: ${entry.oldValue}',
                      if (entry.newValue != null) 'Neu: ${entry.newValue}',
                      '${entry.userName} · ${DateFormat('dd.MM.yyyy HH:mm').format(entry.createdAt)}',
                    ].join('\n'),
                  ),
                  isThreeLine: entry.oldValue != null && entry.newValue != null,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PhotoGallery extends StatelessWidget {
  const _PhotoGallery({required this.photos});

  final List<CrossPhoto> photos;

  @override
  Widget build(BuildContext context) {
    if (photos.isEmpty) {
      return const SizedBox(
        height: 240,
        child: Card(
          child: Center(child: Icon(Icons.broken_image_outlined, size: 48)),
        ),
      );
    }
    return SizedBox(
      height: 280,
      child: PageView.builder(
        itemCount: photos.length,
        itemBuilder: (context, index) {
          final photo = photos[index];
          return GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    _FullScreenGallery(photos: photos, initialIndex: index),
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: StoredPhoto(
                    path: photo.photoPath,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(
                      color: Color(0xFFE7ECE7),
                      child: Icon(Icons.broken_image_outlined, size: 48),
                    ),
                  ),
                ),
                if (photo.caption.isNotEmpty)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        photo.caption,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Text(
                        '${index + 1} / ${photos.length}',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FullScreenGallery extends StatefulWidget {
  const _FullScreenGallery({required this.photos, required this.initialIndex});

  final List<CrossPhoto> photos;
  final int initialIndex;

  @override
  State<_FullScreenGallery> createState() => _FullScreenGalleryState();
}

class _FullScreenGalleryState extends State<_FullScreenGallery> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1} / ${widget.photos.length}'),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.photos.length,
        onPageChanged: (value) => setState(() => _index = value),
        itemBuilder: (context, index) {
          final photo = widget.photos[index];
          return InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: StoredPhoto(
                path: photo.photoPath,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.broken_image_outlined,
                  size: 56,
                  color: Colors.white,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

String _cleanError(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
