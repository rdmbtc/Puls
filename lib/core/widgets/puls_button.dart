import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../motion.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';

/// Primary CTA with clear pointer, keyboard and loading states.
/// Text can wrap and the control grows with the user's text size.
class PulsButton extends StatefulWidget {
  const PulsButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon = Icons.arrow_outward_rounded,
    this.trailing = true,
    this.loading = false,
    this.enabled = true,
    this.glow = true,
    this.compact = false,
    this.gradient,
  });

  final String label;
  final VoidCallback? onTap;

  /// Hairline arrow glyph in the nested icon well.
  final IconData icon;
  final bool trailing;
  final bool loading;
  final bool enabled;

  /// Custom fill gradient; defaults to the brand pulse gradient.
  final LinearGradient? gradient;

  /// Neon glow halo on hover (dark theme).
  final bool glow;
  final bool compact;

  @override
  State<PulsButton> createState() => _PulsButtonState();
}

class _PulsButtonState extends State<PulsButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _active => widget.enabled && widget.onTap != null && !widget.loading;

  void _activate() {
    if (!_active) return;
    widget.onTap?.call();
    hapticLight();
  }

  @override
  void didUpdateWidget(covariant PulsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_active) {
      _pressed = false;
      _hovered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    final padding = widget.compact ? 12.0 : 18.0;
    final chipSize = widget.compact ? 26.0 : 30.0;
    final gradient = widget.gradient ?? PulsColors.pulseGradient;
    final midpoint =
        Color.lerp(gradient.colors.first, gradient.colors.last, 0.5)!;
    final luminance = midpoint.computeLuminance();
    final darkContrast =
        (luminance + 0.05) / (PulsColors.dark50.computeLuminance() + 0.05);
    final lightContrast = 1.05 / (luminance + 0.05);
    final ink =
        darkContrast >= lightContrast ? PulsColors.dark50 : Colors.white;

    final chip = Container(
      width: chipSize,
      height: chipSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.08),
        shape: BoxShape.circle,
      ),
      child: widget.loading
          ? SizedBox(
              width: chipSize * 0.5,
              height: chipSize * 0.5,
              child: CircularProgressIndicator(
                value: reduce ? 0.7 : null,
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(ink),
              ),
            )
          : AnimatedScale(
              scale: reduce || !_hovered ? 1.0 : 1.04,
              duration: context.motionDuration(PulsDurations.hover),
              curve: PulsCurves.easeOutMagical,
              child: AnimatedSlide(
                offset: reduce || !_hovered
                    ? Offset.zero
                    : const Offset(0.06, -0.06),
                duration: context.motionDuration(PulsDurations.hover),
                curve: PulsCurves.easeOutMagical,
                child: Icon(widget.icon, size: chipSize * 0.55, color: ink),
              ),
            ),
    );

    final button = AnimatedScale(
      scale: reduce || !_pressed ? 1.0 : 0.98,
      duration: context.motionDuration(PulsDurations.press),
      curve: PulsCurves.easeOutMagical,
      child: AnimatedContainer(
        duration: context.motionDuration(PulsDurations.hover),
        curve: PulsCurves.easeOutMagical,
        constraints: BoxConstraints(minHeight: widget.compact ? 46 : 54),
        alignment: Alignment.center,
        padding: EdgeInsets.fromLTRB(
          padding,
          widget.compact ? 8 : 10,
          widget.trailing || widget.loading ? padding - 4 : padding,
          widget.compact ? 8 : 10,
        ),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: _focused && _active ? ink : Colors.transparent,
            width: 2,
          ),
          boxShadow: widget.glow && _hovered && !reduce && context.isDark
              ? [
                  BoxShadow(
                    color: PulsColors.brandPink.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                widget.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ink,
                  fontSize: widget.compact ? 13 : 14.5,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  letterSpacing: 0.1,
                ),
              ),
            ),
            if (widget.trailing || widget.loading) ...[
              SizedBox(width: padding - 6),
              chip,
            ],
          ],
        ),
      ),
    );

    return MouseRegion(
      cursor: _active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: _active ? (_) => setState(() => _hovered = true) : null,
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Semantics(
        container: true,
        button: true,
        enabled: _active,
        label: widget.label,
        value: widget.loading ? 'Loading' : null,
        liveRegion: widget.loading,
        onTap: _active ? _activate : null,
        excludeSemantics: true,
        child: FocusableActionDetector(
          enabled: _active,
          onShowFocusHighlight: (focused) => setState(() => _focused = focused),
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _activate();
                return null;
              },
            ),
          },
          child: GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            onTapDown: _active ? (_) => setState(() => _pressed = true) : null,
            onTapUp: _active ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: () => setState(() => _pressed = false),
            onTap: _active ? _activate : null,
            child: AnimatedOpacity(
              opacity: _active || widget.loading ? 1.0 : 0.5,
              duration: context.motionDuration(PulsDurations.hover),
              child: button,
            ),
          ),
        ),
      ),
    );
  }
}
