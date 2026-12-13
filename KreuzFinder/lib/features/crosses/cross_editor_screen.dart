import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/services/location_service.dart';
import '../../core/services/document_storage_service.dart';
import '../../core/widgets/stored_photo.dart';
import '../../domain/entities/cross_document.dart';
import '../../domain/entities/cross_photo.dart';
import '../../domain/entities/cross_record.dart';
import '../../domain/entities/cross_type.dart';
import '../../state/providers.dart';

class CrossEditorScreen extends ConsumerStatefulWidget {
  const CrossEditorScreen({super.key, this.cross});

  final CrossRecord? cross;

  @override
  ConsumerState<CrossEditorScreen> createState() => _CrossEditorScreenState();
}

class _CrossEditorScreenState extends ConsumerState<CrossEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _municipalityController;
  late final TextEditingController _latitudeController;
  late final TextEditingController _longitudeController;
  late final TextEditingController _altitudeController;
  late final TextEditingController _gpsAccuracyController;
  late final TextEditingController _constructionYearController;
  late final TextEditingController _inscriptionController;
  late final TextEditingController _caretakerController;
  late final TextEditingController _notesController;
  late List<CrossPhoto> _photos;
  late List<CrossDocument> _documents;
  final List<PickedDocumentFile> _newDocuments = [];
  final Set<String> _newPhotoPaths = {};

  String? _type;
  String? _material;
  int? _conditionId;
  DateTime? _lastRenovatedAt;
  bool _isLocating = false;
  bool _isAnalyzingPhotos = false;
  bool _isSaving = false;
  bool _allowPop = false;

  bool get _isEditing => widget.cross != null;

  @override
  void initState() {
    super.initState();
    final cross = widget.cross;
    _titleController = TextEditingController(text: cross?.title ?? '');
    _descriptionController = TextEditingController(
      text: cross?.description ?? '',
    );
    _municipalityController = TextEditingController(
      text: cross?.municipality ?? '',
    );
    _latitudeController = TextEditingController(
      text: cross?.latitude.toStringAsFixed(6) ?? '',
    );
    _longitudeController = TextEditingController(
      text: cross?.longitude.toStringAsFixed(6) ?? '',
    );
    _altitudeController = TextEditingController(
      text: cross?.altitude?.toStringAsFixed(1) ?? '',
    );
    _gpsAccuracyController = TextEditingController(
      text: cross?.gpsAccuracy?.toStringAsFixed(1) ?? '',
    );
    _constructionYearController = TextEditingController(
      text: cross?.constructionYear?.toString() ?? '',
    );
    _inscriptionController = TextEditingController(
      text: cross?.inscription ?? '',
    );
    _caretakerController = TextEditingController(text: cross?.caretaker ?? '');
    _notesController = TextEditingController(text: cross?.notes ?? '');
    _type = cross?.type;
    _material = cross?.material;
    _conditionId = cross?.condition.id;
    _lastRenovatedAt = cross?.lastRenovatedAt;
    _photos =
        cross?.photos
            .map(
              (photo) => CrossPhoto(
                id: photo.id,
                photoPath: photo.photoPath,
                caption: photo.caption,
                isPrimary: photo.isPrimary,
              ),
            )
            .toList() ??
        [];
    _documents = [...?cross?.documents];
    if (cross == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadGps());
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _municipalityController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _altitudeController.dispose();
    _gpsAccuracyController.dispose();
    _constructionYearController.dispose();
    _inscriptionController.dispose();
    _caretakerController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadGps() async {
    setState(() => _isLocating = true);
    try {
      final position = await LocationService().getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _latitudeController.text = position.latitude.toStringAsFixed(6);
        _longitudeController.text = position.longitude.toStringAsFixed(6);
        _altitudeController.text = position.altitude.toStringAsFixed(1);
        _gpsAccuracyController.text = position.accuracy.toStringAsFixed(1);
      });
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _addFromGallery() async {
    final storage = ref.read(appControllerProvider).photoStorage;
    try {
      final images = await storage.pickFromGallery();
      await _addPickedImages(images);
    } catch (error) {
      if (mounted) {
        setState(() {});
        _showMessage(_cleanError(error));
      }
    }
  }

  Future<void> _addPickedImages(List<XFile> images) async {
    if (images.isEmpty) return;
    final storage = ref.read(appControllerProvider).photoStorage;
    try {
      for (final image in images) {
        final path = await storage.saveImage(image);
        _newPhotoPaths.add(path);
        _photos.add(CrossPhoto(photoPath: path, isPrimary: _photos.isEmpty));
      }
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) {
        setState(() {});
        _showMessage(_cleanError(error));
      }
      return;
    }
    if (mounted) await _analyzePhotos(images);
  }

  Future<void> _takePhoto() async {
    final storage = ref.read(appControllerProvider).photoStorage;
    try {
      final image = await storage.takePhoto();
      if (image == null) return;
      await _addPickedImages([image]);
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    }
  }

  Future<void> _analyzePhotos(List<XFile> images) async {
    if (images.isEmpty ||
        _isAnalyzingPhotos ||
        (_type?.trim().isNotEmpty == true &&
            _municipalityController.text.trim().isNotEmpty &&
            _material != null)) {
      return;
    }
    setState(() => _isAnalyzingPhotos = true);
    try {
      final shouldAnalyze = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Fotos mit KI analysieren?'),
          content: const Text(
            'Die ausgewählten Fotos werden an Google Gemini gesendet. '
            'Enthaltene GPS-Koordinaten werden an OpenStreetMap Nominatim '
            'übermittelt, um die Gemeinde zu ermitteln. Die KI-Vorschläge '
            'werden nur in leere Felder eingetragen und können danach geprüft '
            'und geändert werden.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Nicht analysieren'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Analysieren'),
            ),
          ],
        ),
      );
      if (shouldAnalyze != true || !mounted) return;

      final suggestion = await ref
          .read(appControllerProvider)
          .analyzeCrossPhotos(images);
      if (!mounted) return;
      final updatedFields = <String>[];
      setState(() {
        if (_type?.trim().isNotEmpty != true &&
            suggestion.crossType != null &&
            suggestion.crossTypeConfidence >= 0.7) {
          _type = suggestion.crossType;
          updatedFields.add('Kreuztyp');
        }
        if (_municipalityController.text.trim().isEmpty &&
            suggestion.municipality != null) {
          _municipalityController.text = suggestion.municipality!;
          updatedFields.add('Gemeinde');
        }
        if (_material == null &&
            suggestion.material != null &&
            suggestion.materialConfidence >= 0.7) {
          _material = suggestion.material;
          updatedFields.add('Material');
        }
      });
      final messages = <String>[];
      if (updatedFields.isNotEmpty) {
        messages.add(
          'Vorschläge für ${updatedFields.join(', ')} eingetragen. '
          'Bitte prüfe sie vor dem Speichern.',
        );
        if (updatedFields.contains('Gemeinde')) {
          messages.add('Quelle: © OpenStreetMap-Mitwirkende.');
        }
      } else if (suggestion.warnings.isEmpty) {
        messages.add(
          'Keine neuen sicheren Vorschläge; vorhandene Angaben wurden beibehalten.',
        );
      }
      messages.addAll(suggestion.warnings);
      if (messages.isNotEmpty) _showMessage(messages.join(' '));
    } catch (error) {
      if (mounted) {
        _showMessage('KI-Auswertung fehlgeschlagen: ${_cleanError(error)}');
      }
    } finally {
      if (mounted) setState(() => _isAnalyzingPhotos = false);
    }
  }

  Future<void> _replacePhoto(int index) async {
    final storage = ref.read(appControllerProvider).photoStorage;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Foto aufnehmen'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Aus Galerie wählen'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      XFile? image;
      if (source == ImageSource.camera) {
        image = await storage.takePhoto();
      } else {
        final images = await storage.pickFromGallery();
        if (images.isNotEmpty) image = images.first;
      }
      if (image == null) return;
      final path = await storage.saveImage(image);
      _newPhotoPaths.add(path);
      if (mounted) {
        setState(() {
          _photos[index] = CrossPhoto(
            photoPath: path,
            caption: _photos[index].caption,
            isPrimary: _photos[index].isPrimary,
          );
        });
        await _analyzePhotos([image]);
      }
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    }
  }

  Future<void> _removePhoto(int index) async {
    final photo = _photos.removeAt(index);
    if (photo.isPrimary && _photos.isNotEmpty) {
      final nextMain = _photos.first;
      _photos[0] = CrossPhoto(
        id: nextMain.id,
        photoPath: nextMain.photoPath,
        caption: nextMain.caption,
        isPrimary: true,
      );
    }
    if (mounted) setState(() {});
    if (_newPhotoPaths.contains(photo.photoPath)) {
      try {
        await ref
            .read(appControllerProvider)
            .photoStorage
            .deleteManagedPhoto(photo.photoPath);
        _newPhotoPaths.remove(photo.photoPath);
      } catch (error) {
        if (mounted) _showMessage(_cleanError(error));
      }
    }
  }

  void _setPrimaryPhoto(int index) {
    setState(() {
      _photos = [
        for (var photoIndex = 0; photoIndex < _photos.length; photoIndex++)
          CrossPhoto(
            id: _photos[photoIndex].id,
            photoPath: _photos[photoIndex].photoPath,
            caption: _photos[photoIndex].caption,
            isPrimary: photoIndex == index,
          ),
      ];
    });
  }

  Future<void> _addDocuments() async {
    try {
      final documents = await ref
          .read(appControllerProvider)
          .documentStorage
          .pickDocuments();
      if (mounted) setState(() => _newDocuments.addAll(documents));
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    }
  }

  Future<void> _chooseRenovationDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _lastRenovatedAt ?? now,
      firstDate: DateTime(1),
      lastDate: now,
      helpText: 'Letzte Renovierung',
    );
    if (selected != null) {
      setState(() => _lastRenovatedAt = selected);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final canSaveWithoutPhotos =
        widget.cross?.cloudId != null && widget.cross!.photos.isEmpty;
    if (_photos.isEmpty && !canSaveWithoutPhotos) {
      _showMessage('Füge mindestens ein Foto hinzu.');
      return;
    }
    final latitude = double.tryParse(_latitudeController.text.trim());
    final longitude = double.tryParse(_longitudeController.text.trim());
    final constructionYear = int.tryParse(
      _constructionYearController.text.trim(),
    );
    final altitude = double.tryParse(_altitudeController.text.trim());
    final gpsAccuracy = double.tryParse(_gpsAccuracyController.text.trim());
    if (latitude == null || longitude == null) {
      _showMessage(
        'Ermittle die GPS-Position oder gib gültige Koordinaten ein.',
      );
      return;
    }
    final controller = ref.read(appControllerProvider);
    setState(() => _isSaving = true);
    try {
      await controller.saveCross(
        id: widget.cross?.id,
        title: _titleController.text,
        description: _descriptionController.text,
        type: _type ?? '',
        municipality: _municipalityController.text,
        conditionId: _conditionId!,
        latitude: latitude,
        longitude: longitude,
        photos: _photos,
        constructionYear: constructionYear,
        material: _material,
        inscription: _inscriptionController.text,
        caretaker: _caretakerController.text,
        notes: _notesController.text,
        lastRenovatedAt: _lastRenovatedAt,
        altitude: altitude,
        gpsAccuracy: gpsAccuracy,
        documents: _documents,
        newDocuments: _newDocuments,
      );
      final retainedPaths = _photos.map((photo) => photo.photoPath).toSet();
      for (final newPath in _newPhotoPaths) {
        if (!retainedPaths.contains(newPath)) {
          await controller.photoStorage.deleteManagedPhoto(newPath);
        }
      }
      if (widget.cross != null) {
        for (final oldPhoto in widget.cross!.photos) {
          if (!retainedPaths.contains(oldPhoto.photoPath)) {
            await controller.photoStorage.deleteManagedPhoto(
              oldPhoto.photoPath,
            );
          }
        }
      }
      _newPhotoPaths.clear();
      _newDocuments.clear();
      if (mounted) {
        setState(() => _allowPop = true);
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _discard() async {
    final storage = ref.read(appControllerProvider).photoStorage;
    try {
      for (final path in _newPhotoPaths) {
        await storage.deleteManagedPhoto(path);
      }
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error));
      return;
    }
    _newPhotoPaths.clear();
    if (!mounted) return;
    setState(() => _allowPop = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    Navigator.pop(context);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final conditions = controller.conditions;
    _conditionId ??= conditions.isEmpty ? null : conditions.first.id;
    return PopScope<void>(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _discard();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Schließen',
            onPressed: _discard,
            icon: const Icon(Icons.close),
          ),
          title: Text(_isEditing ? 'Kreuz bearbeiten' : 'Kreuz erfassen'),
          actions: [
            TextButton(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Speichern'),
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Fotos hinzufügen *',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Foto aufnehmen',
                    onPressed: _isAnalyzingPhotos ? null : _takePhoto,
                    icon: const Icon(Icons.camera_alt_outlined),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Aus Galerie wählen',
                    onPressed: _isAnalyzingPhotos ? null : _addFromGallery,
                    icon: const Icon(Icons.photo_library_outlined),
                  ),
                ],
              ),
              Text(
                'Mindestens ein Foto. Über den Griff kannst du die Reihenfolge ändern.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (_isAnalyzingPhotos) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                const Text('Fotos werden mit KI ausgewertet ...'),
              ],
              const SizedBox(height: 10),
              if (_photos.isEmpty)
                Container(
                  height: 110,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text('Noch keine Fotos hinzugefügt'),
                )
              else
                SizedBox(
                  height: (_photos.length * 106).clamp(106, 424).toDouble(),
                  child: ReorderableListView.builder(
                    itemCount: _photos.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setState(() {
                        final item = _photos.removeAt(oldIndex);
                        _photos.insert(newIndex, item);
                      });
                    },
                    itemBuilder: (context, index) => _PhotoDraftTile(
                      key: ValueKey(_photos[index].photoPath),
                      index: index,
                      photo: _photos[index],
                      onCaptionChanged: (caption) {
                        _photos[index] = CrossPhoto(
                          id: _photos[index].id,
                          photoPath: _photos[index].photoPath,
                          caption: caption,
                          isPrimary: _photos[index].isPrimary,
                        );
                      },
                      onReplace: () => _replacePhoto(index),
                      onRemove: () => _removePhoto(index),
                      onSetPrimary: () => _setPrimaryPhoto(index),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Text(
                'Angaben zum Denkmal',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Titel',
                  hintText: 'z. B. Feldkreuz Dorfstraße',
                  prefixIcon: Icon(Icons.title),
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(
                  labelText: 'Kreuztyp',
                  prefixIcon: Icon(Icons.account_balance_outlined),
                ),
                items: crossTypes
                    .map(
                      (type) =>
                          DropdownMenuItem(value: type, child: Text(type)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _type = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _municipalityController,
                decoration: const InputDecoration(
                  labelText: 'Gemeinde',
                  prefixIcon: Icon(Icons.location_city_outlined),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _conditionId,
                decoration: const InputDecoration(
                  labelText: 'Zustand',
                  prefixIcon: Icon(Icons.health_and_safety_outlined),
                ),
                items: conditions
                    .map(
                      (condition) => DropdownMenuItem(
                        value: condition.id,
                        child: Text(condition.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _conditionId = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Beschreibung',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _constructionYearController,
                decoration: const InputDecoration(
                  labelText: 'Baujahr (falls bekannt)',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                ),
                keyboardType: TextInputType.number,
                validator: _validateConstructionYear,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _material,
                decoration: const InputDecoration(
                  labelText: 'Material',
                  prefixIcon: Icon(Icons.handyman_outlined),
                ),
                items: const [
                  DropdownMenuItem(value: 'Holz', child: Text('Holz')),
                  DropdownMenuItem(value: 'Stein', child: Text('Stein')),
                  DropdownMenuItem(value: 'Metall', child: Text('Metall')),
                ],
                onChanged: (value) => setState(() => _material = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _inscriptionController,
                decoration: const InputDecoration(
                  labelText: 'Inschrift',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.format_quote_outlined),
                ),
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _caretakerController,
                decoration: const InputDecoration(
                  labelText: 'Eigentümer / Pflegeperson',
                  prefixIcon: Icon(Icons.person_pin_outlined),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Bemerkungen',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.sticky_note_2_outlined),
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _chooseRenovationDate,
                icon: const Icon(Icons.home_repair_service_outlined),
                label: Text(
                  _lastRenovatedAt == null
                      ? 'Letzte Renovierung hinzufügen'
                      : 'Renoviert am ${DateFormat('dd.MM.yyyy').format(_lastRenovatedAt!)}',
                ),
              ),
              if (_lastRenovatedAt != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(() => _lastRenovatedAt = null),
                    child: const Text('Datum entfernen'),
                  ),
                ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Standort',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _isLocating ? null : _loadGps,
                    icon: _isLocating
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                    label: const Text('GPS übernehmen'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _altitudeController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Höhe über NN (m)',
                      ),
                      validator: _validateOptionalNumber,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _gpsAccuracyController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'GPS-Genauigkeit (m)',
                      ),
                      validator: _validateOptionalNumber,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _latitudeController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Breitengrad',
                      ),
                      validator: (value) => double.tryParse(value ?? '') == null
                          ? 'Ungültig'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _longitudeController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Längengrad',
                      ),
                      validator: (value) => double.tryParse(value ?? '') == null
                          ? 'Ungültig'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Historische Dokumente',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Dokumente hinzufügen',
                    onPressed: _addDocuments,
                    icon: const Icon(Icons.attach_file),
                  ),
                ],
              ),
              Text(
                'PDF, Word, Text und Bilddateien können als lokale Anhänge gespeichert werden.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (_documents.isEmpty && _newDocuments.isEmpty)
                const ListTile(
                  leading: Icon(Icons.description_outlined),
                  title: Text('Noch keine Dokumente angehängt'),
                ),
              for (final document in _documents)
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(document.fileName),
                  subtitle: Text(
                    'Hinzugefügt am ${DateFormat('dd.MM.yyyy').format(document.createdAt)}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Anhang entfernen',
                    onPressed: () =>
                        setState(() => _documents.remove(document)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              for (var index = 0; index < _newDocuments.length; index++)
                ListTile(
                  key: ValueKey('${_newDocuments[index].fileName}-$index'),
                  leading: const Icon(Icons.attach_file),
                  title: Text(_newDocuments[index].fileName),
                  subtitle: const Text('Wird beim Speichern angehängt'),
                  trailing: IconButton(
                    tooltip: 'Anhang entfernen',
                    onPressed: () =>
                        setState(() => _newDocuments.removeAt(index)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              const SizedBox(height: 18),
              Text(
                'Erfasst von ${controller.currentUser?.fullName ?? ''}. '
                'Datum und Uhrzeit werden automatisch gespeichert.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  _isEditing ? 'Änderungen speichern' : 'Kreuz speichern',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _validateConstructionYear(String? value) {
    final yearText = value?.trim() ?? '';
    if (yearText.isEmpty) return null;
    final year = int.tryParse(yearText);
    if (year == null || year < 1 || year > DateTime.now().year) {
      return 'Gib ein gültiges Baujahr ein.';
    }
    return null;
  }

  String? _validateOptionalNumber(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty || double.tryParse(text) != null) return null;
    return 'Gib eine gültige Zahl ein.';
  }
}

class _PhotoDraftTile extends StatelessWidget {
  const _PhotoDraftTile({
    super.key,
    required this.index,
    required this.photo,
    required this.onCaptionChanged,
    required this.onReplace,
    required this.onRemove,
    required this.onSetPrimary,
  });

  final int index;
  final CrossPhoto photo;
  final ValueChanged<String> onCaptionChanged;
  final VoidCallback onReplace;
  final VoidCallback onRemove;
  final VoidCallback onSetPrimary;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 76,
              height: 84,
              child: StoredPhoto(
                path: photo.photoPath,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextFormField(
              initialValue: photo.caption,
              onChanged: onCaptionChanged,
              decoration: const InputDecoration(
                hintText: 'Bildkommentar',
                border: InputBorder.none,
              ),
              maxLines: 2,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Foto bearbeiten',
            onSelected: (value) {
              if (value == 'replace') onReplace();
              if (value == 'remove') onRemove();
              if (value == 'primary') onSetPrimary();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'primary',
                child: Text(
                  photo.isPrimary ? 'Hauptbild' : 'Als Hauptbild festlegen',
                ),
              ),
              const PopupMenuItem(
                value: 'replace',
                child: Text('Foto ersetzen'),
              ),
              const PopupMenuItem(value: 'remove', child: Text('Foto löschen')),
            ],
          ),
          ReorderableDragStartListener(
            index: index,
            child: const Icon(Icons.drag_handle),
          ),
        ],
      ),
    );
  }
}

String _cleanError(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
