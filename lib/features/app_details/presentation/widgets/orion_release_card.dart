import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/models/app_model.dart';
import '../../../../data/orion/orion_arch.dart';
import '../../../../data/orion/orion_catalog.dart';
import '../../../../data/orion/orion_models.dart';
import '../../../../data/orion/orion_service.dart';
import '../../../../theme/palette.dart';

/// Release block of an Orion app: stream (Stable / Beta / Alpha / Nightly),
/// version, date, the CPU build that will be installed, release notes,
/// patches and links. Everything comes from Orion's release mirror.
class OrionReleaseCard extends StatefulWidget {
  final AppModel app;

  /// Called after the user changes stream or build, so the install button
  /// can re-evaluate "Install / Update".
  final VoidCallback? onChanged;
  const OrionReleaseCard({super.key, required this.app, this.onChanged});

  @override
  State<OrionReleaseCard> createState() => _OrionReleaseCardState();
}

class _OrionReleaseCardState extends State<OrionReleaseCard> {
  String _stream = 'Stable';
  String _preferred = '';
  List<String> _abis = const [OrionArch.arm64, OrionArch.arm32];
  bool _notesOpen = false;
  bool _patchesOpen = false;
  Future<String?>? _notes;
  String _notesTag = '';

  @override
  void initState() {
    super.initState();
    OrionService.streamOf(widget.app.id).then((v) {
      if (mounted) setState(() => _stream = v);
    });
    OrionArch.preferred(widget.app.id).then((v) {
      if (mounted) setState(() => _preferred = v);
    });
    OrionArch.deviceAbis().then((v) {
      if (mounted) setState(() => _abis = v);
    });
  }

  static String _size(int? b) {
    if (b == null || b <= 0) return '';
    final mb = b / (1024 * 1024);
    return mb >= 1 ? '${mb.toStringAsFixed(1)} MB' : '${(b / 1024).round()} KB';
  }

  Future<void> _open(String url) async {
    final u = Uri.tryParse(url);
    if (u == null || !(u.isScheme('http') || u.isScheme('https'))) return;
    await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  String _releasePage(OrionApp o, OrionVersionOption opt) {
    if (opt.tag.isEmpty) return '';
    final t = Uri.encodeComponent(opt.tag);
    return switch (o.forge) {
      OrionForge.github => 'https://github.com/${o.repo}/releases/tag/$t',
      OrionForge.gitlab => 'https://${o.host}/${o.repo}/-/releases/$t',
      OrionForge.codeberg => 'https://${o.host}/${o.repo}/releases/tag/$t',
      OrionForge.none => '',
    };
  }

  Widget _chip(String t, {bool on = false, VoidCallback? onTap, String? sub}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: on ? Pal.tint : Pal.field,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? Pal.ink : Colors.transparent),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t,
              style: TextStyle(
                  color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
          if (sub != null && sub.isNotEmpty)
            Text(sub, style: TextStyle(color: Pal.sub, fontSize: 10.5)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = OrionCatalog.byAppId(widget.app.id);
    if (o == null) return const SizedBox.shrink();
    final opt = o.optionFor(_stream);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Pal.line),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.inventory_2_outlined, size: 18, color: Pal.ink),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Versions & builds',
                    style: TextStyle(
                        color: Pal.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
              ),
              _chip(o.forge.label),
            ]),
            const SizedBox(height: 10),
            if (opt == null) _noRelease(o) else ..._release(o, opt),
            if (o.patches.isNotEmpty) ..._patches(o),
            const SizedBox(height: 6),
            _links(o, opt),
          ],
        ),
      ),
    );
  }

  Widget _noRelease(OrionApp o) => Text(
        o.forge == OrionForge.none
            ? 'Direct download from the open-source catalogue.'
            : 'No release list is cached yet. The latest APK is looked up when you install.',
        style: TextStyle(color: Pal.sub, fontSize: 13),
      );

  List<Widget> _release(OrionApp o, OrionVersionOption opt) {
    final chosen =
        OrionArch.pickVariant(opt.variants, _abis, preferred: _preferred);
    final meta = [
      if (opt.version.isNotEmpty) 'v${opt.version}',
      if (opt.date.isNotEmpty) opt.date,
      if (chosen != null && _size(chosen.size).isNotEmpty) _size(chosen.size),
    ].join(' · ');

    if (_notesTag != opt.tag) {
      _notesTag = opt.tag;
      _notes = OrionService.releaseNotes(o, opt.tag);
    }

    return [
      if (o.availableVersions.length > 1) ...[
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final v in o.availableVersions)
            _chip(v.type, on: v.type == opt.type, onTap: () async {
              await OrionService.setStream(widget.app.id, v.type);
              if (mounted) setState(() => _stream = v.type);
              widget.onChanged?.call();
            }),
        ]),
        const SizedBox(height: 10),
      ],
      Text(meta,
          style: TextStyle(
              color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w700)),
      if (opt.variants.length > 1) ...[
        const SizedBox(height: 10),
        Text('Build for your phone',
            style: TextStyle(color: Pal.sub, fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final v in opt.variants)
            _chip(
              OrionArch.pretty(v.arch).split(' ').first,
              sub: _size(v.size),
              on: chosen?.url == v.url,
              onTap: () async {
                final a = OrionArch.fromLabel(v.arch);
                final next = a == _preferred ? '' : a;
                await OrionArch.setPreferred(widget.app.id, next);
                if (mounted) setState(() => _preferred = next);
                widget.onChanged?.call();
              },
            ),
        ]),
      ],
      const SizedBox(height: 12),
      FutureBuilder<String?>(
        future: _notes,
        builder: (context, snap) {
          final t = snap.data ?? '';
          if (snap.connectionState != ConnectionState.done) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: LinearProgressIndicator(
                  minHeight: 2.5, borderRadius: BorderRadius.circular(3)),
            );
          }
          if (t.isEmpty) return const SizedBox.shrink();
          final long = t.length > 260 || '\n'.allMatches(t).length > 6;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text("What's new",
                style: TextStyle(
                    color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(t,
                maxLines: _notesOpen ? null : 6,
                overflow: _notesOpen ? null : TextOverflow.ellipsis,
                style: TextStyle(color: Pal.sub, fontSize: 13, height: 1.4)),
            if (long)
              GestureDetector(
                onTap: () => setState(() => _notesOpen = !_notesOpen),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(_notesOpen ? 'Show less' : 'Show more',
                      style: TextStyle(
                          color: Pal.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w800)),
                ),
              ),
          ]);
        },
      ),
    ];
  }

  List<Widget> _patches(OrionApp o) {
    final shown = _patchesOpen ? o.patches : o.patches.take(6).toList();
    return [
      const SizedBox(height: 12),
      Text('Patches applied',
          style: TextStyle(
              color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final p in shown) _chip(p),
        if (o.patches.length > 6)
          _chip(_patchesOpen ? 'Less' : '+${o.patches.length - 6}',
              onTap: () => setState(() => _patchesOpen = !_patchesOpen)),
      ]),
    ];
  }

  Widget _links(OrionApp o, OrionVersionOption? opt) {
    final page = opt == null ? '' : _releasePage(o, opt);
    return Wrap(spacing: 4, children: [
      if (page.isNotEmpty)
        TextButton.icon(
          onPressed: () => _open(page),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('Release page'),
        ),
      if (o.repoUrl.isNotEmpty)
        TextButton.icon(
          onPressed: () => _open(o.repoUrl),
          icon: const Icon(Icons.code, size: 16),
          label: const Text('Source'),
        ),
      if (o.officialSite.isNotEmpty)
        TextButton.icon(
          onPressed: () => _open(o.officialSite),
          icon: const Icon(Icons.language, size: 16),
          label: const Text('Website'),
        ),
    ]);
  }
}
