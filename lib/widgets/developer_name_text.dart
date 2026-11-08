import 'package:flutter/material.dart';
import '../data/models/app_model.dart';

/// Developer name of [app]. For store apps `app.developer` is already read
/// live from `users.dev_name` by the database view (falls back to the category).
class DeveloperNameText extends StatelessWidget {
  final AppModel app;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  const DeveloperNameText(this.app,
      {super.key, this.style, this.maxLines, this.overflow});

  @override
  Widget build(BuildContext context) {
    return Text(
      app.developer.isNotEmpty ? app.developer : app.category,
      maxLines: maxLines,
      overflow: overflow,
      style: style,
    );
  }
}
