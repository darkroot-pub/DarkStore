import 'package:flutter/material.dart';

import '../core/state/source_settings.dart';
import '../theme/palette.dart';
import 'source_logo.dart';

/// Brand styling for each source section. Kept here (not in core state) so the
/// state layer stays free of Flutter widget dependencies.
extension HomeSourceStyle on HomeSource {
  IconData get icon => switch (this) {
        HomeSource.all => Icons.apps_rounded,
        HomeSource.darkstore => Icons.local_mall_rounded,
        HomeSource.orion => Icons.public_rounded,
        HomeSource.fdroid => Icons.android_rounded,
      };

  Color get color => switch (this) {
        HomeSource.all => const Color(0xFF00A8C5),
        HomeSource.darkstore => const Color(0xFF4F7CE0),
        HomeSource.orion => const Color(0xFF7C4DFF),
        HomeSource.fdroid => const Color(0xFF2E9E5B),
      };

  String get assetName => switch (this) {
        HomeSource.all => 'all',
        HomeSource.darkstore => 'darkstore',
        HomeSource.orion => 'orion',
        HomeSource.fdroid => 'fdroid',
      };

  String get blurb => switch (this) {
        HomeSource.all => 'Everything from every catalogue',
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

/// A single, segmented "browse by source" control for the top of Home.
/// Four fixed options, each with its own brand colour, icon and app count.
class HomeSourceBar extends StatelessWidget {
  final HomeSource selected;
  final Map<HomeSource, int> counts;
  final Map<HomeSource, bool> enabled;
  final ValueChanged<HomeSource> onChanged;

  const HomeSourceBar({
    super.key,
    required this.selected,
    this.counts = const {},
    this.enabled = const {},
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Pal.soft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Pal.line),
        ),
        child: Row(
          children: [
            for (final source in HomeSource.values)
              Expanded(child: _tab(source)),
          ],
        ),
      ),
    );
  }

  Widget _tab(HomeSource source) {
    final active = source == selected;
    final on = enabled[source] ?? true;
    final color = source.color;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: active ? Pal.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: active ? Border.all(color: color.withOpacity(.45)) : null,
        boxShadow: active
            ? [
                BoxShadow(
                  color: Colors.black.withOpacity(.09),
                  blurRadius: 9,
                  offset: const Offset(0, 2),
                )
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => onChanged(source),
          child: Opacity(
            opacity: on ? 1 : .5,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(source.icon, size: 17, color: active ? color : Pal.mute),
                  const SizedBox(height: 4),
                  Text(
                    source.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? Pal.ink : Pal.sub,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _compactCount(counts[source]),
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: active ? color : Pal.mute,
                    ),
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
