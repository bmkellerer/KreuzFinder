import 'package:flutter/widgets.dart';

import 'stored_photo_stub.dart'
    if (dart.library.io) 'stored_photo_io.dart'
    if (dart.library.js_interop) 'stored_photo_web.dart'
    as implementation;

class StoredPhoto extends StatelessWidget {
  const StoredPhoto({
    super.key,
    required this.path,
    this.fit,
    this.errorBuilder,
  });

  final String path;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => implementation.buildStoredPhoto(
    context,
    path,
    fit: fit,
    errorBuilder: errorBuilder,
  );
}
