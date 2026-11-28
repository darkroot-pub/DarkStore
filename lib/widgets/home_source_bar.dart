import 'package:flutter/material.dart';

import '../core/state/source_settings.dart';
import '../theme/palette.dart';
import 'source_logo.dart';

/// Brand styling for each source section. Kept here (not in core state) so the
/// state layer stays free of Flutter widget dependencies.
extension HomeSourceStyle on HomeSource {
  IconData get icon => switch (this) {
        HomeSource.darkstore => Icons.local_mall_rounded,
        HomeSource.orion => Icons.public_rounded,
        HomeSource.fdroid => Icons.android_rounded,
      };

  Color get color => switch (this) {
        HomeSource.darkstore => const Color(0xFF4F7CE0),
        HomeSource.orion => const Color(0xFF7C4DFF),
        HomeSource.fdroid => const Color(0xFF2E9E5B),
      };

  String get assetName => switch (this) {
        HomeSource.darkstore => 'darkstore',
        HomeSource.orion => 'orion',
        HomeSource.fdroid => 'fdroid',
      };

  String get blurb => switch (this) {
        HomeSource.darkstore => 'Featured apps from the DarkStore community',
        HomeSource.orion => 'Open-source apps from the Orion catalogue',
        HomeSource.fdroid => 'Free & open-source apps from F-Droid and IzzyOnDroid',
      };
}

String _compactCount(int? n) {
  if (n == null || n <= 0) return '—';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}

/// A single, compact segmented "browse by source" control for the top of Home: one 44 dp row, DarkStore's own
/// accent on the selected segment, a small app count next to each label.
class HomeSourceBar extends StatelessWidget {
  final HomeSource selected;
  final Map<HomeSource, int> counts;
  final Map<HomeSource, bool> enabled;
  final ValueChanged<HomeSource> onChanged;

  /// Which tabs to show (Home passes DarkStore plus only the sources that are switched on).
  final List<HomeSource> sources;

  const HomeSourceBar({
    super.key,
    required this.selected,
    this.counts = const {},
    this.enabled = const {},
    this.sources = HomeSource.values,
    required this.onChanged,
  });

  static const double _segmentHeight = 38;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.lg, 0),
      child: Semantics(
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Pal.surface,
            borderRadius: BorderRadius.circular(Rd.pill),
            border: Border.all(color: Pal.line),
            boxShadow: El.card,
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              children: [
                for (final source in sources) Expanded(child: _segment(source)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _segment(HomeSource source) {
    final active = source == selected;
    final on = enabled[source] ?? true;
    final count = counts[source];
    final hasCount = count != null && count > 0;
    final fg = active ? Colors.white : Pal.sub;
    final countFg = active ? Colors.white.withOpacity(.85) : Pal.mute;
    return Semantics(
      button: true,
      selected: active,
      label: hasCount ? '${source.label}, ${_compactCount(count)}' : source.label,
      excludeSemantics: true,
      onTap: () => onChanged(source),
      child: AnimatedContainer(
        duration: Mo.base,
        curve: Mo.out,
        height: _segmentHeight,
        decoration: BoxDecoration(
          color: active ? Pal.accentFill : Colors.transparent,
          borderRadius: BorderRadius.circular(Rd.pill),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(Rd.pill),
            onTap: () => onChanged(source),
            child: Opacity(
              opacity: on ? 1 : .5,
              child: LayoutBuilder(
                builder: (context, box) {
                  final showIcon = box.maxWidth >= 104; // narrow phones: text only
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (showIcon) ...[
                          Icon(source.icon, size: 15, color: fg),
                          const SizedBox(width: 5),
                        ],
                        Flexible(
                          child: Text(
                            source.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ),
                        if (hasCount) ...[
                          const SizedBox(width: 4),
                          Text(
                            _compactCount(count),
                            maxLines: 1,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: countFg),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Professional section header that marks where one source's content starts.
class SourceSectionHeader extends StatelessWidget {
  final HomeSource source;
  final String? title;
  final String? subtitle;
  final int? count;

  const SourceSectionHeader({
    super.key,
    required this.source,
    this.title,
    this.subtitle,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final color = source.color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 11),
          SourceLogo(
            assetName: source.assetName,
            icon: source.icon,
            color: color,
            size: 34,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title ?? source.label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Pal.ink,
                    letterSpacing: -.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle ?? source.blurb,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: Pal.sub),
                ),
              ],
            ),
          ),
          if (count != null && count! > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: color.withOpacity(.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _compactCount(count),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Friendly empty state shown when the person opens a source that is switched off.
class SourceDisabledCard extends StatelessWidget {
  final HomeSource source;
  final VoidCallback onEnable;

  const SourceDisabledCard({
    super.key,
    required this.source,
    required this.onEnable,
  });

  @override
  Widget build(BuildContext context) {
    final color = source.color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Pal.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SourceLogo(
              assetName: source.assetName,
              icon: source.icon,
              color: color,
              size: 46,
            ),
            const SizedBox(height: 14),
            Text(
              '${source.label} is off',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Pal.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Nothing from ${source.label} is downloaded or loaded while it is '
              'off, which keeps the store fast. Turn it on to browse its apps '
              'here.',
              style: TextStyle(fontSize: 13, height: 1.45, color: Pal.sub),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 42,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: onEnable,
                icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                label: Text('Turn on ${source.label}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
