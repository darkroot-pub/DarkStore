import 'package:flutter/foundation.dart';

@immutable
class GuideStep {
  final String title;
  final String body;
  const GuideStep(this.title, this.body);
}

/// "How to publish your own app": the small notice on Home and the guide page behind it.
/// Written in the admin panel (`app_config` row `publishGuideConfig`, admin panel -> Publish guide).
/// Every field has a working default, so the guide still appears if the row is missing.
///
///  * [enabled]       master switch: off hides the notice AND the page.
///  * [showNotice]    only the Home notice (the page stays reachable from Settings / links).
///  * [noticeId]      people who closed the notice do not see it again until this changes
///                    (empty: derived from the notice text, so editing the text re-shows it).
///  * [videoUrl]      a YouTube link or a direct .mp4 / .webm link; [showVideo] hides it without
///                    deleting the link.
///  * [steps]         the numbered steps; empty keeps the built-in five.
@immutable
class PublishGuideConfig {
  final bool enabled;
  final bool showNotice;
  final String noticeEmoji;
  final String noticeText;
  final String noticeButton;
  final String noticeId;
  final String title;
  final String intro;
  final bool showVideo;
  final String videoUrl;
  final String videoTitle;
  final List<GuideStep> steps;
  final String ctaLabel;
  final String footerNote;

  const PublishGuideConfig({
    this.enabled = true,
    this.showNotice = true,
    this.noticeEmoji = '🚀',
    this.noticeText = 'Made an app? Publish it on DarkStore.',
    this.noticeButton = 'How to publish',
    this.noticeId = '',
    this.title = 'Publish your own app',
    this.intro =
        'Share your Android app with everyone on DarkStore. It takes a few minutes, it is free, and every app is scanned for safety first.',
    this.showVideo = true,
    this.videoUrl = '',
    this.videoTitle = 'Watch: how to submit your app',
    this.steps = defaultSteps,
    this.ctaLabel = 'Submit my app',
    this.footerNote = '',
  });

  static const defaultSteps = <GuideStep>[
    GuideStep('Sign in', 'Create an account or sign in, so the app is linked to you and you can update it later.'),
    GuideStep('Get your app ready',
        'You need the APK as a direct download link, an app icon, a few screenshots and a short description.'),
    GuideStep('Tap "Submit my app"', 'Fill in the name, category and description, then paste your APK link and send it.'),
    GuideStep('Safety scan and review', 'We scan the APK for problems, then a person checks the listing. You get a notice with the result.'),
    GuideStep('You are live', 'Approved apps appear in the store. You can edit the listing or send a new version any time.'),
  ];

  /// Stable across app runs (String.hashCode is not), so a dismissed notice stays dismissed.
  static String _fnv(String s) {
    var h = 0x811c9dc5;
    for (final u in s.codeUnits) {
      h ^= u;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16);
  }

  /// What the "dismissed" memory compares against.
  String get dismissKey => noticeId.isNotEmpty ? noticeId : _fnv('$noticeEmoji|$noticeText|$noticeButton');

  bool get hasVideo => showVideo && videoUrl.isNotEmpty;

  /// The notice shows only when the whole guide is on and the notice has something to say.
  bool get noticeOn => enabled && showNotice && noticeText.isNotEmpty;

  static String _s(dynamic v) => '${v ?? ''}'.trim();

  static bool _b(dynamic v, bool d) {
    if (v is bool) return v;
    final t = _s(v).toLowerCase();
    if (t == 'true') return true;
    if (t == 'false') return false;
    return d;
  }

  /// Only http(s) links are kept: this value ends up in a player and a browser.
  static String _url(dynamic v) {
    final t = _s(v);
    if (t.isEmpty) return '';
    final l = t.toLowerCase();
    if (l.startsWith('https://') || l.startsWith('http://')) return t;
    if (l.contains(' ') || !l.contains('.')) return '';
    return 'https://$t';
  }

  factory PublishGuideConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const PublishGuideConfig();
    const d = PublishGuideConfig();
    String pick(String k, String fallback) {
      final t = _s(m[k]);
      return t.isEmpty ? fallback : t;
    }

    final rawSteps = m['steps'];
    final steps = <GuideStep>[];
    if (rawSteps is List) {
      for (final x in rawSteps) {
        if (x is! Map) continue;
        final t = _s(x['title']);
        final b = _s(x['body']);
        if (t.isEmpty && b.isEmpty) continue;
        if (_b(x['visible'], true) == false) continue;
        steps.add(GuideStep(t, b));
        if (steps.length >= 12) break;
      }
    }
    return PublishGuideConfig(
      enabled: _b(m['enabled'], true),
      showNotice: _b(m['showNotice'], true),
      noticeEmoji: m.containsKey('noticeEmoji') ? _s(m['noticeEmoji']) : d.noticeEmoji,
      noticeText: pick('noticeText', d.noticeText),
      noticeButton: pick('noticeButton', d.noticeButton),
      noticeId: _s(m['noticeId']),
      title: pick('title', d.title),
      intro: pick('intro', d.intro),
      showVideo: _b(m['showVideo'], true),
      videoUrl: _url(m['videoUrl']),
      videoTitle: pick('videoTitle', d.videoTitle),
      steps: steps.isEmpty ? defaultSteps : steps,
      ctaLabel: pick('ctaLabel', d.ctaLabel),
      footerNote: _s(m['footerNote']),
    );
  }
}
