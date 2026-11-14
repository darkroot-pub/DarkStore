import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/state/announce_provider.dart';
import '../core/state/premium_providers.dart';
import '../core/utils/providers.dart';

/// The admin's announcement at the top of Home. Hidden when there is none, when it is
/// outside its schedule, or for people it is not meant for; a dismissed one stays
/// hidden until the admin changes it.
class AnnounceStrip extends ConsumerStatefulWidget {
  const AnnounceStrip({super.key});

  @override
  ConsumerState<AnnounceStrip> createState() => _AnnounceStripState();
}

class _AnnounceStripState extends ConsumerState<AnnounceStrip> {
  static const _key = 'announce_dismissed';
  String _dismissed = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(_key) ?? '';
      if (mounted && v != _dismissed) setState(() => _dismissed = v);
    } catch (_) {}
  }

  Future<void> _dismiss(String id) async {
    setState(() => _dismissed = id);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, id);
    } catch (_) {}
  }

  Future<void> _open(String link) async {
    try {
      if (link.startsWith('/')) {
        context.push(link);
      } else {
        final u = Uri.tryParse(link);
        if (u != null && (u.scheme == 'https' || u.scheme == 'http')) {
          await launchUrl(u, mode: LaunchMode.externalApplication);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(announceProvider).valueOrNull;
    if (cfg == null || !cfg.activeNow) return const SizedBox.shrink();
    final user = ref.watch(currentUserProvider);
    final signedIn = user != null && !user.isAnonymous;
    final premium = ref.watch(isPremiumProvider);
    if (!cfg.showsTo(signedIn: signedIn, premium: premium)) return const SizedBox.shrink();
    if (cfg.dismissible && _dismissed == cfg.id) return const SizedBox.shrink();
    final (bg, fg) = cfg.colors();
    final hasLink = cfg.link.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: hasLink ? () => _open(cfg.link) : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              child: Row(
                children: [
                  if (cfg.emoji.isNotEmpty) ...[
                    Text(cfg.emoji, style: const TextStyle(fontSize: 20)),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: cfg.text),
                        if (hasLink && cfg.linkLabel.isNotEmpty)
                          TextSpan(
                            text: '  ${cfg.linkLabel}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, decoration: TextDecoration.underline),
                          ),
                      ]),
                      style: TextStyle(color: fg, fontSize: 13.5, height: 1.3, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (cfg.dismissible)
                    IconButton(
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, size: 18, color: fg),
                      onPressed: () => _dismiss(cfg.id),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
