import 'dart:async';

import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../core/services/net_service.dart';

/// Wraps the whole app. While the internet is gone a slim bar sits at the top
/// ("showing saved data"); when it returns the bar turns green for a moment, then
/// slides away. The tree shape never changes, so the app below keeps its state.
class NetShell extends StatefulWidget {
  final Widget child;
  const NetShell({super.key, required this.child});

  @override
  State<NetShell> createState() => _NetShellState();
}

class _NetShellState extends State<NetShell> {
  bool _offline = !Net.isOnline;
  bool _back = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    Net.online.addListener(_changed);
  }

  void _changed() {
    final up = Net.isOnline;
    _hide?.cancel();
    if (!mounted) return;
    if (up && _offline) {
      setState(() {
        _offline = false;
        _back = true;
      });
      _hide = Timer(const Duration(milliseconds: 2200), () {
        if (mounted) setState(() => _back = false);
      });
    } else if (!up) {
      setState(() {
        _offline = true;
        _back = false;
      });
    }
  }

  @override
  void dispose() {
    Net.online.removeListener(_changed);
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final show = _offline || _back;
    final top = MediaQuery.paddingOf(context).top;
    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: show
              ? _Bar(offline: _offline, topInset: top)
              : const SizedBox(width: double.infinity),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: show,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  final bool offline;
  final double topInset;
  const _Bar({required this.offline, required this.topInset});

  @override
  Widget build(BuildContext context) {
    final bg = offline ? const Color(0xFF2D3436) : const Color(0xFF00B894);
    return Semantics(
      liveRegion: true,
      label: tr(offline ? 'net_offline' : 'net_back'),
      child: Material(
        color: bg,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, topInset + 6, 14, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                offline ? Icons.wifi_off_rounded : Icons.wifi_rounded,
                size: 16,
                color: offline ? const Color(0xFFFFC107) : Colors.white,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  tr(offline ? 'net_offline' : 'net_back'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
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
