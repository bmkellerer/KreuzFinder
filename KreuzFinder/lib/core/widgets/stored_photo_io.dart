import 'dart:io';

import 'package:flutter/widgets.dart';

Widget buildStoredPhoto(
  BuildContext context,
  String path, {
  BoxFit? fit,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  return Image.file(File(path), fit: fit, errorBuilder: errorBuilder);
}
