import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/location_service.dart';
import '../../core/widgets/stored_photo.dart';
import '../../domain/entities/cross_record.dart';
import '../../state/providers.dart';

class CrossMapScreen extends ConsumerStatefulWidget {
  const CrossMapScreen({super.key, this.focus});

  final CrossRecord? focus;

  @override
  ConsumerState<CrossMapScreen> createState() => _CrossMapScreenState();
}

class _CrossMapScreenState extends ConsumerState<CrossMapScreen> {
  final _mapController = MapController();
  LatLng? _currentPosition;
  bool _isLocating = false;
  double _zoom = 6.5;

  Future<void> _locateMe() async {
    setState(() => _isLocating = true);
    try {
      final position = await LocationService().getCurrentPosition();
      if (!mounted) return;
      final point = LatLng(position.latitude, position.longitude);
      setState(() => _currentPosition = point);
      _mapController.move(point, 14);
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final crosses = controller.crosses;
    final focus = widget.focus;
    final center = focus != null
        ? LatLng(focus.latitude, focus.longitude)
        : crosses.isNotEmpty
        ? LatLng(crosses.first.latitude, crosses.first.longitude)
        : const LatLng(48.5, 11.5);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Karte',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text('${crosses.length} markierte Stätten'),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Aktuellen Standort anzeigen',
                onPressed: _isLocating ? null : _locateMe,
                icon: _isLocating
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location),
              ),
            ],
          ),
        ),
        Expanded(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: center,
              initialZoom: focus == null ? _zoom : 15,
              maxZoom: 19,
              onPositionChanged: (position, _) {
                if (position.zoom != _zoom && mounted) {
                  setState(() => _zoom = position.zoom);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'de.kreuzfinder.kreuz_finder',
              ),
              MarkerLayer(
                markers: [
                  ..._crossMarkers(crosses),
                  if (_currentPosition != null)
                    Marker(
                      point: _currentPosition!,
                      width: 26,
                      height: 26,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.blue,
                          shape: BoxShape.circle,
                          border: Border.fromBorderSide(
                            BorderSide(color: Colors.white, width: 3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SimpleAttributionLayer.singleLink(
                text: '© OpenStreetMap-Mitwirkende',
                onTap: () => launchUrl(
                  Uri.parse('https://www.openstreetmap.org/copyright'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Marker> _crossMarkers(List<CrossRecord> crosses) {
    final worldSize = 256 * math.pow(2, _zoom);
    final groups = <(int, int), List<CrossRecord>>{};
    for (final cross in crosses) {
      final x = (cross.longitude + 180) / 360 * worldSize;
      final latitude = cross.latitude.clamp(-85.05112878, 85.05112878);
      final sine = math.sin(latitude * math.pi / 180);
      final y =
          (0.5 - math.log((1 + sine) / (1 - sine)) / (4 * math.pi)) * worldSize;
      final key = ((x / 56).floor(), (y / 56).floor());
      groups.putIfAbsent(key, () => []).add(cross);
    }

    return [
      for (final group in groups.values)
        if (group.length == 1)
          _singleCrossMarker(group.single)
        else
          _clusterMarker(group),
    ];
  }

  Marker _singleCrossMarker(CrossRecord cross) => Marker(
    point: LatLng(cross.latitude, cross.longitude),
    width: 52,
    height: 58,
    child: GestureDetector(
      onTap: () => _showCrossPopup(cross),
      child: Icon(
        Icons.add_location,
        size: 48,
        color: _colorFromHex(cross.condition.color),
        shadows: const [Shadow(color: Colors.black38, blurRadius: 4)],
      ),
    ),
  );

  Marker _clusterMarker(List<CrossRecord> group) {
    final latitude =
        group.fold<double>(0, (sum, cross) => sum + cross.latitude) /
        group.length;
    final longitude =
        group.fold<double>(0, (sum, cross) => sum + cross.longitude) /
        group.length;
    final point = LatLng(latitude, longitude);
    return Marker(
      point: point,
      width: 48,
      height: 48,
      child: GestureDetector(
        onTap: () => _mapController.move(point, math.min(_zoom + 2, 19)),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
          ),
          child: Center(
            child: Text(
              '${group.length}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showCrossPopup(CrossRecord cross) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        contentPadding: const EdgeInsets.all(12),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: cross.mainPhoto == null
                      ? const ColoredBox(
                          color: Color(0xFFE7ECE7),
                          child: Icon(Icons.add_a_photo_outlined, size: 42),
                        )
                      : StoredPhoto(
                          path: cross.mainPhoto!.photoPath,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: Color(0xFFE7ECE7),
                            child: Icon(Icons.broken_image_outlined, size: 42),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Text(cross.title, style: Theme.of(context).textTheme.titleLarge),
              Text('${cross.type} · ${cross.municipality}'),
              Text(
                '${cross.condition.name} · ${cross.photoCount} Fotos · ${cross.creatorName}',
              ),
              if (cross.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  cross.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Erfasst am ${MaterialLocalizations.of(context).formatShortDate(cross.createdAt)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Schließen'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              context.push<void>('/cross/${cross.id}');
            },
            child: const Text('Details'),
          ),
        ],
      ),
    );
  }

  Color _colorFromHex(String value) =>
      Color(int.parse(value.substring(1), radix: 16) + 0xFF000000);
}

String _cleanError(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
