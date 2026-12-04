import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/catalog/catalog_providers.dart';
import '../core/state/perf_settings.dart';
import '../core/state/source_settings.dart';
import '../theme/palette.dart';
import 'home_source_bar.dart';
import 'source_logo.dart';

/// "Choose your data sources": DarkStore (always on), Orion and F-Droid (switches), with an honest
/// warning that the big catalogues can cause lag or crashes on phones with little memory.
/// Used on the first-run guide and in the Profile tab; both show the same live state.
class DataSourcesPicker extends ConsumerWidget {
  const DataSourcesPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orionOn = ref.watch(orionEnabledProvider);
    final fdOn = ref.watch(fdroidEnabledProvider);

    void flip(HomeSource s, bool v) {
      PerfSettings.tick();
      setSourceEnabled(
        ref,
        orion: s == HomeSource.orion ? v : null,
        fdroid: s == HomeSource.fdroid ? v : null,
      ).catchError((Object e) => debugPrint('source switch failed: $e'));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SourceTile(
          source: HomeSource.darkstore,
          title: 'DarkStore',
          desc: 'Apps published by the DarkStore community. Always on.',
          value: true,
          locked: true,
        ),
        const SizedBox(height: 10),
        _SourceTile(
          source: HomeSource.orion,
          title: 'Orion (open source)',
          desc: 'Open-source apps from the Orion catalogue, about 1,400 apps.',
          value: orionOn,
          onChanged: (v) => flip(HomeSource.orion, v),
        ),
        const SizedBox(height: 10),
        _SourceTile(
          source: HomeSource.fdroid,
          title: 'F-Droid & IzzyOnDroid',
          desc: 'Thousands of free open-source apps. The biggest list.',
          value: fdOn,
          onChanged: (v) => flip(HomeSource.fdroid, v),
        ),
        const SizedBox(height: 12),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _Note(orionOn: orionOn, fdOn: fdOn),
        ),
      ],
    );
  }
}

class _SourceTile extends StatelessWidget {
  final HomeSource source;
  final String title;
  final String desc;
  final bool value;
  final bool locked;
  final ValueChanged<bool>? onChanged;

  const _SourceTile({
    required this.source,
    required this.title,
    required this.desc,
    required this.value,
    this.locked = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: locked ? null : () => onChanged?.call(!value),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: value ? source.color.withOpacity(.55) : Pal.line,
              width: value ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              SourceLogo(
                assetName: source.assetName,
                icon: source.icon,
                color: source.color,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Pal.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      desc,
                      style: TextStyle(fontSize: 12, height: 1.3, color: Pal.sub),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (locked)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(Icons.lock_rounded, size: 20, color: Pal.mute),
                )
              else
                Switch(
                  value: value,
                  onChanged: onChanged,
                  activeTrackColor: source.color, // the thumb stays the theme's white
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The honest note under the switches: green when only DarkStore is on, amber otherwise.
class _Note extends StatelessWidget {
  final bool orionOn;
  final bool fdOn;
  const _Note({required this.orionOn, required this.fdOn});

  @override
  Widget build(BuildContext context) {
    final heavy = orionOn || fdOn;
    final color = heavy ? const Color(0xFFE08A00) : const Color(0xFF1FA971);
    final text = !heavy
        ? 'Only DarkStore is on: the fastest and lightest way to use the store. You can add Orion or F-Droid any time in Profile.'
        : fdOn
            ? 'Heads up: F-Droid and Orion load thousands of apps in the background. On phones with little memory this can cause lag or even crashes. F-Droid is the heaviest. If the app feels slow, turn them off.'
            : 'Heads up: Orion loads a large list in the background. On phones with little memory this can cause lag or even crashes. If the app feels slow, turn it off.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            heavy ? Icons.warning_amber_rounded : Icons.bolt_rounded,
            size: 20,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, height: 1.4, color: Pal.ink),
            ),
          ),
        ],
      ),
    );
  }
}
