import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';

import '../../state/providers.dart';

Widget buildStoredPhoto(
  BuildContext context,
  String path, {
  BoxFit? fit,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  return _WebStoredPhoto(path: path, fit: fit, errorBuilder: errorBuilder);
}

class _WebStoredPhoto extends ConsumerStatefulWidget {
  const _WebStoredPhoto({
    required this.path,
    required this.fit,
    required this.errorBuilder,
  });

  final String path;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  ConsumerState<_WebStoredPhoto> createState() => _WebStoredPhotoState();
}

class _WebStoredPhotoState extends ConsumerState<_WebStoredPhoto> {
  late Future<Uint8List?> _image;

  @override
  void initState() {
    super.initState();
    _image = _loadImage();
  }

  @override
  void didUpdateWidget(covariant _WebStoredPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _image = _loadImage();
  }

  Future<Uint8List?> _loadImage() =>
      ref.read(photoStorageProvider).loadImage(widget.path);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _image,
      builder: (context, snapshot) {
        if (snapshot.hasError || snapshot.data == null) {
          final error = snapshot.error ?? StateError('Foto nicht gefunden.');
          return widget.errorBuilder?.call(
                context,
                error,
                snapshot.stackTrace,
              ) ??
              const SizedBox.shrink();
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.expand(
            child: ColoredBox(color: Color(0xFFE7ECE7)),
          );
        }
        return Image.memory(snapshot.data!, fit: widget.fit);
      },
    );
  }
}
