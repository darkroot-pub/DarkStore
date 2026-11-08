import 'package:flutter/material.dart';

/// Fades and slides its child up the first time it appears. Items that were
/// already shown once (same [itemKey]) appear instantly when scrolled back.
class FadeSlideIn extends StatefulWidget {
  final String itemKey;
  final Duration delay;
  final Widget child;
  const FadeSlideIn({
    super.key,
    required this.itemKey,
    required this.child,
    this.delay = Duration.zero,
  });

  static final Set<String> _seen = <String>{};

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    if (FadeSlideIn._seen.contains(widget.itemKey)) {
      _c.value = 1;
      return;
    }
    FadeSlideIn._seen.add(widget.itemKey);
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (!_disposed && mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
            .animate(_curve),
        child: widget.child,
      ),
    );
  }
}
