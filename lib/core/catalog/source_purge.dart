import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../data/orion/orion_catalog.dart';

/// A switched-off source keeps nothing on the phone: its downloaded lists, details and metadata are
/// deleted, and whatever is held in memory is dropped. Safe to call any time (missing files are fine).
Future<void> _deleteAll(Directory dir, bool Function(String name) match) async {
  try {
    if (!await dir.exists()) return;
    await for (final e in dir.list(followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.isEmpty ? '' : e.uri.pathSegments.last;
      if (match(name)) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
  } catch (_) {}
}

Future<void> purgeFdroidData() async {
  try {
    await _deleteAll(await getApplicationSupportDirectory(), (n) => n.startsWith('fdroid_'));
    await _deleteAll(await getTemporaryDirectory(), (n) => n.startsWith('index_v2_'));
  } catch (_) {}
}

Future<void> purgeOrionData() async {
  try {
    OrionCatalog.clearMemory();
    await _deleteAll(await getApplicationSupportDirectory(), (n) => n.startsWith('orion_catalog') || n.startsWith('orion_mirror'));
  } catch (_) {}
}
