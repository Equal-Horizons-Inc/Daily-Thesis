import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PressButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Future<void> Function()? hapticFeedback;

  const PressButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.hapticFeedback = HapticFeedback.lightImpact,
  });

  @override
  State<PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<PressButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 90),
      reverseDuration: const Duration(milliseconds: 140),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTapDown: enabled && !reduceMotion ? (_) => _ctrl.forward() : null,
        onTap: enabled
            ? () {
                _ctrl.reverse();
                final hapticFeedback = widget.hapticFeedback;
                if (hapticFeedback != null) unawaited(hapticFeedback());
                widget.onPressed?.call();
              }
            : null,
        onTapCancel: enabled ? () => _ctrl.reverse() : null,
        child: ScaleTransition(scale: _scale, child: widget.child),
      ),
    );
  }
}
