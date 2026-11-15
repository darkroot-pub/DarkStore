import 'package:flutter/foundation.dart';
import '../../core/utils/share_links.dart';

/// The text people send when they share an app or their invite code (`app_config` row
/// `shareConfig`, admin panel -> Share text). Placeholders: {app} {link} {developer} {category}
/// for apps, {code} {link} for invites. The link is always included, even when the admin forgets
/// to write {link}.
@immutable
class ShareConfig {
  static const defaultApp = 'Check out {app} on DarkRoot Store:\n{link}';
  static const defaultInvite = 'Join DarkRoot Store with my code {code}\n{link}';

  final String appTemplate;
  final String inviteTemplate;

  const ShareConfig({this.appTemplate = '', this.inviteTemplate = ''});

  factory ShareConfig.fromMap(Map<dynamic, dynamic> m) => ShareConfig(
        appTemplate: '${m['appTemplate'] ?? ''}'.trim(),
        inviteTemplate: '${m['inviteTemplate'] ?? ''}'.trim(),
      );

  static String _fill(String tpl, Map<String, String> v, String link) {
    var out = tpl;
    v.forEach((k, x) => out = out.replaceAll('{$k}', x));
    if (!tpl.contains('{link}')) out = '$out\n$link';
    return out.replaceAll('{link}', link);
  }

  String appText(String name, String id, {String developer = '', String category = ''}) {
    final link = ShareLinks.webLink(id);
    final tpl = appTemplate.isEmpty ? defaultApp : appTemplate;
    return _fill(tpl, {'app': name, 'developer': developer, 'category': category}, link);
  }

  String inviteText(String code) {
    final link = ShareLinks.inviteLink(code);
    final tpl = inviteTemplate.isEmpty ? defaultInvite : inviteTemplate;
    return _fill(tpl, {'code': code}, link);
  }
}
