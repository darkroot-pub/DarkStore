import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/state/premium_providers.dart';
import '../../../../theme/palette.dart';

/// Premium: a private note on any app ("works on my Android 12", "wait for v2", the
/// serial number…). Stays on this phone, saved as you type. Free members see a locked
/// teaser that opens the Premium page.
class AppNotesCard extends ConsumerStatefulWidget {
  final String appId;
  const AppNotesCard({super.key, required this.appId});

  @override
  ConsumerState<AppNotesCard> createState() => _AppNotesCardState();
}

class _AppNotesCardState extends ConsumerState<AppNotesCard> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  bool _loaded = false;
  bool _open = false;

  String get _key => 'app_note_v1_${widget.appId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final t = p.getString(_key) ?? '';
      if (!mounted) return;
      setState(() {
        _ctrl.text = t;
        _open = t.isNotEmpty;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () => _save(v));
  }

  Future<void> _save(String v) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (v.trim().isEmpty) {
        await p.remove(_key);
      } else {
        await p.setString(_key, v);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    final pending = _debounce?.isActive ?? false;
    _debounce?.cancel();
    if (pending) _save(_ctrl.text); // leaving quickly must not lose the last words
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(isPremiumProvider);
    final gold = Pal.gold;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Container(
          decoration: BoxDecoration(
            color: gold.withOpacity(Pal.dark ? 0.08 : 0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: gold.withOpacity(0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  if (!premium) {
                    context.push('/referral');
                  } else {
                    setState(() => _open = !_open);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Icon(premium ? Icons.sticky_note_2_rounded : Icons.lock_rounded,
                        color: gold, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        premium ? 'My private note' : 'Private notes · Premium',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14, color: Pal.ink),
                      ),
                    ),
                    if (premium)
                      Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          color: Pal.sub),
                  ]),
                ),
              ),
              if (premium && _open && _loaded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: TextField(
                    controller: _ctrl,
                    onChanged: _changed,
                    minLines: 2,
                    maxLines: 6,
                    maxLength: 500,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: 'Only you can see this. Saved on this phone.',
                      filled: true,
                      fillColor: Pal.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
