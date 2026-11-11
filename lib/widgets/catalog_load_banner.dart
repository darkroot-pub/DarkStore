import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/catalog/catalog_providers.dart';
import '../core/state/perf_settings.dart';
import '../core/utils/providers.dart';
import '../data/datasources/fdroid_datasource.dart';
import '../theme/palette.dart';

String _n(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');

enum _St { waiting, loading, ready, error }

/// A calm "loading the catalogues" card for the first start (nothing cached yet):
/// one chip per source — Orion and F-Droid — each showing queued / downloading /
/// building / done, with a slim progress bar. It folds away a moment after
/// everything is in. Silent background refreshes (old copy already on screen)
/// never show it.
class CatalogLoadBanner extends ConsumerStatefulWidget {
  const CatalogLoadBanner({super.key});

  @override
  ConsumerState<CatalogLoadBanner> createState() => _CatalogLoadBannerState();
}

class _CatalogLoadBannerState extends ConsumerState<CatalogLoadBanner> {
  bool _wasBusy = false;
  bool _hidden = false;
  bool _late = false; // loading has lasted long enough to be worth showing
  Timer? _t;
  Timer? _lateT;

  @override
  void dispose() {
    _lateT?.cancel();
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(catalogStatusProvider);
    final prog = ref.watch(fdroidProgressProvider);

    final orionBusy = st.orionBusy;
    final fdBusy = st.fdBusy;
    final busy = st.busy;
    final failed = (st.orionError || st.fdError) && !busy;

    if (busy) {
      // cached starts finish in a moment: show the card only if it takes longer
      _lateT ??= Timer(const Duration(milliseconds: 1100), () {
        if (mounted) setState(() => _late = true);
      });
      if (_late) {
        _wasBusy = true;
        _hidden = false;
        _t?.cancel();
        _t = null;
      }
    } else {
      _lateT?.cancel();
      _lateT = null;
      if (_wasBusy && !_hidden && _t == null) {
        // everything arrived: leave the "done" state visible for a moment, then fold away
        _t = Timer(const Duration(milliseconds: 1600), () {
          _t = null;
          if (mounted) {
            setState(() {
              _hidden = true;
              _wasBusy = false;
              _late = false;
            });
          }
        });
      } else if (!_wasBusy) {
        _late = false;
      }
    }
    final show = ((busy && _late) || failed || (_wasBusy && !_hidden));

    _St orionSt = orionBusy ? _St.loading : (st.orionError ? _St.error : _St.ready);
    _St fdSt;
    String fdText;
    if (fdBusy) {
      switch (prog.phase) {
        case FdroidPhase.downloading:
          fdSt = _St.loading;
          fdText = prog.megabytes > 0
              ? 'downloading ${prog.megabytes.toStringAsFixed(1)} MB'
              : 'downloading';
        case FdroidPhase.processing:
          fdSt = _St.loading;
          fdText = 'building the list';
        default:
          // gated: waits for Orion on the very first run
          fdSt = orionBusy ? _St.waiting : _St.loading;
          fdText = orionBusy ? 'queued' : 'starting';
      }
    } else if (st.fdError) {
      fdSt = _St.error;
      fdText = 'could not load';
    } else {
      fdSt = _St.ready;
      fdText = '${_n(st.fdCount)} apps';
    }
    final orionText = orionBusy
        ? 'loading'
        : (orionSt == _St.error
            ? 'could not load'
            : '${_n(st.orionCount)} apps');

    return AnimatedSize(
      duration: PerfSettings.noAnim.value ? Duration.zero : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !show
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  color: Pal.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Pal.line),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: busy
                          ? SizedBox(
                              key: const ValueKey('spin'),
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2.4, color: Pal.accent))
                          : Icon(failed ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                              key: ValueKey(failed),
                              size: 20,
                              color: failed ? const Color(0xFFEF4444) : const Color(0xFF22C55E)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Text(
                          busy
                              ? 'Loading catalogues…'
                              : (failed ? 'Some catalogues did not load' : 'Catalogues ready'),
                          key: ValueKey('$busy$failed'),
                          style: TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    if (failed && !busy)
                      TextButton(
                        onPressed: () => retryCatalog(ref),
                        child: const Text('Retry'),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _chip('DarkStore', 'ready', _St.ready),
                    _chip('Orion', orionText, orionSt),
                    _chip('F-Droid', fdText, fdSt),
                  ]),
                  if (busy) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        minHeight: 4,
                        color: Pal.accent,
                        backgroundColor: Pal.line.withOpacity(.5),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
    );
  }

  Widget _chip(String name, String text, _St st) {
    Color c;
    Widget icon;
    switch (st) {
      case _St.ready:
        c = const Color(0xFF22C55E);
        icon = Icon(Icons.check_rounded, size: 14, color: c);
      case _St.error:
        c = const Color(0xFFEF4444);
        icon = Icon(Icons.close_rounded, size: 14, color: c);
      case _St.loading:
        c = Pal.accent;
        icon = SizedBox(
            width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: c));
      case _St.waiting:
        c = Pal.mute;
        icon = Icon(Icons.schedule_rounded, size: 14, color: c);
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        icon,
        const SizedBox(width: 6),
        Text(name, style: TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w800)),
        const SizedBox(width: 5),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(text,
              key: ValueKey(text),
              style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}
