import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/announce_config.dart';
import '../../data/models/chat_rules.dart';
import '../../data/models/faq_config.dart';
import '../../data/models/feature_flags.dart';
import '../../data/models/home_layout.dart';
import '../../data/models/search_config.dart';
import '../../data/models/review_config.dart';
import '../../data/models/site_config.dart';
import '../../data/models/app_box_config.dart';
import '../../data/models/recommend_config.dart';
import '../../data/models/share_config.dart';
import '../../data/models/support_config.dart';
import '../../data/models/publish_guide_config.dart';
import '../../data/supabase/sb.dart';

Stream<T> _configStream<T>(String key, String cache, T Function(Map<dynamic, dynamic>) make) {
  return Sb.live<T>(
    tables: const ['app_config'],
    cacheKey: cache,
    poll: const Duration(minutes: 3),
    fetch: () async => await Sb.c.from('app_config').select('value').eq('key', key).limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      final v = r.isEmpty ? null : r.first['value'];
      return make(v is Map ? v : const {});
    },
  );
}

/// The Home announcement strip (admin panel -> Announce).
final announceProvider = StreamProvider<AnnounceConfig>(
    (ref) => _configStream<AnnounceConfig>('announceConfig', 'announce', AnnounceConfig.fromMap));

/// Feature switches (admin panel -> Features).
final featureFlagsProvider = StreamProvider<FeatureFlags>(
    (ref) => _configStream<FeatureFlags>('featureFlags', 'feature_flags', FeatureFlags.fromMap));

/// Support contact + links (admin panel -> Support). Defaults keep a working link.
final supportProvider = StreamProvider<SupportConfig>(
    (ref) => _configStream<SupportConfig>('supportConfig', 'support', SupportConfig.fromMap));

/// Help-centre questions (admin panel -> Help / FAQ).
final faqProvider = StreamProvider<FaqConfig>(
    (ref) => _configStream<FaqConfig>('faqConfig', 'faq', FaqConfig.fromMap));

/// Which Home shelves are shown, and their titles (admin panel -> Home layout).
final homeLayoutProvider = StreamProvider<HomeLayout>(
    (ref) => _configStream<HomeLayout>('homeLayout', 'home_layout', HomeLayout.fromMap));

/// The text people send when sharing an app or an invite (admin panel -> Share text).
final shareConfigProvider = StreamProvider<ShareConfig>(
    (ref) => _configStream<ShareConfig>('shareConfig', 'share_config', ShareConfig.fromMap));

/// How suggestions work: weights, switches, pinned and blocked apps (admin panel -> Suggestions).
final recommendConfigProvider = StreamProvider<RecommendConfig>(
    (ref) => _configStream<RecommendConfig>('recommendConfig', 'recommend_config', RecommendConfig.fromMap));

/// Chat limits (admin panel -> Chat rules). The database enforces them; the app just stops typing at the length.
final chatRulesProvider = StreamProvider<ChatRules>(
    (ref) => _configStream<ChatRules>('chatRules', 'chat_rules', ChatRules.fromMap));

/// How search behaves: typo tolerance, synonyms, trending words (admin panel -> Search).
final searchConfigProvider = StreamProvider<SearchConfig>(
    (ref) => _configStream<SearchConfig>('searchConfig', 'search_config', SearchConfig.fromMap));

/// Review rules and switches: voting, replies, reports, length (admin panel -> Reviews).
final reviewConfigProvider = StreamProvider<ReviewConfig>(
    (ref) => _configStream<ReviewConfig>('reviewConfig', 'review_config', ReviewConfig.fromMap));

/// The look of the app cards used all over the store (admin panel -> App box).
final appBoxProvider = StreamProvider<AppBoxConfig>(
    (ref) => _configStream<AppBoxConfig>('appBoxUiConfig', 'app_box_ui', AppBoxConfig.fromMap));

/// "How to publish your own app": the Home notice and the guide page (admin panel -> Publish guide).
final publishGuideProvider = StreamProvider<PublishGuideConfig>((ref) =>
    _configStream<PublishGuideConfig>('publishGuideConfig', 'publish_guide', PublishGuideConfig.fromMap));

/// Website sharing on/off and limits (admin panel -> Websites).
final siteConfigProvider = StreamProvider<SiteConfig>(
    (ref) => _configStream<SiteConfig>('siteConfig', 'site_config', SiteConfig.fromMap));

/// Whether download numbers are shown on app pages (admin panel -> Websites).
final downloadsConfigProvider = StreamProvider<DownloadsConfig>(
    (ref) => _configStream<DownloadsConfig>('downloadsConfig', 'downloads_config', DownloadsConfig.fromMap));
