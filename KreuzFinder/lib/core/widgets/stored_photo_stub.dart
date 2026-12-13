import 'package:flutter/widgets.dart';

Widget buildStoredPhoto(
  BuildContext context,
  String path, {
  BoxFit? fit,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  return Image.network(path, fit: fit, errorBuilder: errorBuilder);
}
