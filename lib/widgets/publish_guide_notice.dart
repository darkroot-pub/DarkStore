import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/state/announce_provider.dart';
import '../core/l10n/l10n.dart';
import '../theme/palette.dart';
import 'tappable.dart';

/// Small card on Home: "Made an app? Publish it on DarkStore. [How to publish]  x".
/// The button opens the guide page (`/publish-guide`); the x hides the card for good on this
/// phone, until the admin changes the notice (see [PublishGuideConfig.dismissKey]).
/// The admin can switch it off or reword it in the admin panel -> Publish guide.
class PublishGuideNotice extends ConsumerStatefulWidget {
  const PublishGuideNotice({super.key});

  @override
  ConsumerState<PublishGuideNotice> createState() => _PublishGuideNoticeState();
}

class _PublishGuideNoticeState extends ConsumerState<PublishGuideNotice> {
  static const _key = 'publish_guide_dismissed';
  String? _dismissed; // null = not read yet (the card stays hidden, so it never flashes)

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var v = '';
    try {
      v = (await SharedPreferences.getInstance()).getString(_key) ?? '';
    } catch (_) {}
    if (mounted) setState(() => _dismissed = v);
  }

  Future<void> _dismiss(String id) async {
    setState(() => _dismissed = id);
    try {
      await (await SharedPreferences.getInstance()).setString(_key, id);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(publishGuideProvider).valueOrNull;
    if (cfg == null || !cfg.noticeOn || _dismissed == null || _dismissed == cfg.dismissKey) {
      return const SizedBox.shrink();
    }
    final accent = Pal.accent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Semantics(
        container: true,
        label: cfg.noticeText,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: Rd.card,
            color: accent.withOpacity(Pal.dark ? .16 : .10),
            border: Border.all(color: accent.withOpacity(.35), width: .9),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.xs, 0, Sp.xs),
            child: Row(
              children: [
                if (cfg.noticeEmoji.isNotEmpty) ...[
                  ExcludeSemantics(
                    child: Text(cfg.noticeEmoji, style: const TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    cfg.noticeText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Pal.ink,
                      fontSize: 13.5,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (cfg.noticeButton.isNotEmpty)
                  // 32dp pill inside a 48dp touch target
                  Tappable(
                    radius: BorderRadius.circular(Rd.pill),
                    label: cfg.noticeButton,
                    minSize: Hit.min,
                    onTap: () => context.push('/publish-guide'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2, vertical: Sp.sm),
                      decoration: BoxDecoration(
                        color: Pal.accentFill, // white text: 4.5:1 or better
                        borderRadius: BorderRadius.circular(Rd.pill),
                      ),
                      child: Text(
                        cfg.noticeButton,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: tr('ui_dismiss'),
                  icon: Icon(Icons.close_rounded, size: 20, color: Pal.sub),
                  onPressed: () => _dismiss(cfg.dismissKey),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
