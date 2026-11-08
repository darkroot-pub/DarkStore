import '../models/app_model.dart';
import '../../core/utils/image_cache.dart';
import '../orion/orion_catalog.dart';
import '../orion/orion_models.dart';

/// Bridge between the Orion catalogue (see lib/data/orion) and the store's
/// own [AppModel], so Orion apps flow through the same details / download /
/// install screens as every other source.
class OrionDatasource {
  OrionDatasource._();

  static const idPrefix = 'orion_';

  /// Featured picks for Home's compact "Curated Spotlight" row.
  static const spotlightIds = [
    'youtube-revanced',
    'micts',
    'meld',
    'revanced-manager',
    'newpipe',
    'bromite',
  ];

  static Future<List<AppModel>> load({bool force = false}) async {
    final d = await OrionCatalog.load(force: force);
    ImageWarmer.warm(
        [for (final a in d.apps) if (a.icon.isNotEmpty) a.icon],
        max: 80);
    return [for (final a in d.apps) toAppModel(a)];
  }

  static AppModel toAppModel(OrionApp a) {
    // Display link only: the real file is chosen at install time
    // (OrionService.planInstall) from the release mirror, per CPU and stream.
    var apk = a.downloadUrl == '#' ? '' : a.downloadUrl;
    if (apk.isEmpty) {
      switch (a.forge) {
        case OrionForge.github:
          apk = 'https://github.com/${a.repo}/releases/latest';
        case OrionForge.gitlab:
          apk = 'https://${a.host}/${a.repo}/-/releases';
        case OrionForge.codeberg:
          apk = 'https://${a.host}/${a.repo}/releases';
        case OrionForge.none:
          apk = a.repoUrl;
      }
    }
    final featured = spotlightIds.contains(a.id);
    final size = a.size.trim().toLowerCase() == 'varies' ? '' : a.size.trim();
    return AppModel(
      id: '$idPrefix${a.id}',
      name: a.name,
      packageName: a.packageName.isEmpty ? a.id : a.packageName,
      description: a.description,
      developer: (a.author.isEmpty || a.author == 'Unknown') ? 'Open source' : a.author,
      category: a.category.isEmpty ? 'Other' : a.category,
      version: a.version,
      versionCode: 1,
      size: size,
      logo: a.icon,
      screenshots: a.screenshots,
      apkUrl: apk,
      isApproved: true,
      isFeatured: featured,
      isPopular: featured,
      submittedBy: 'orion',
      ownerUid: '',
    );
  }
}
