import 'package:flutter/material.dart';

/// Drop-in replacement for a bare `GestureDetector(onTap: …)` on custom-drawn tiles,
/// pills and cards. It adds what the detector lacks:
///  * a ripple, painted *over* [child] so coloured decorations do not hide it,
///  * screen-reader semantics (button, selected, optional [label]),
///  * an optional [minSize] so small targets reach 48dp without changing the look.
class Tappable extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius radius;
  final String? label;
  final bool? selected;

  /// Minimum tap area (dp). 0 keeps the child's own size.
  final double minSize;

  const Tappable({
    super.key,
    required this.child,
    required this.onTap,
    this.radius = BorderRadius.zero,
    this.label,
    this.selected,
    this.minSize = 0,
  });

  @override
  Widget build(BuildContext context) {
    Widget body = Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ],
    );
    if (minSize > 0) {
      body = ConstrainedBox(
        constraints: BoxConstraints(minWidth: minSize, minHeight: minSize),
        child: Center(widthFactor: 1, heightFactor: 1, child: body),
      );
    }
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      onTap: onTap,
      child: body,
    );
  }
}
