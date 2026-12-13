import 'package:flutter/material.dart';

import '../motion.dart';
import '../theme/app_theme.dart';

/// A matte panel with a quiet border. Actionable panels add pointer, keyboard
/// and press feedback; static panels keep their resting appearance.
///
/// [blur], [elevation], [borderAlpha], [fillAlpha] and [bezelled] are kept so
/// existing call sites compile, but they no longer change the rendering.
class GlassCard extends StatefulWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.blur = 10,
    this.radius = 16,
    this.elevation = 0,
    this.borderAlpha = 0.12,
    this.fillAlpha = 0.05,
    this.padding,
    this.margin,
    this.onTap,
    this.bezelled = true,
  });

  final Widget child;
  final double blur;
  final double radius;
  final double elevation;
  final double borderAlpha;
  final double fillAlpha;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final bool bezelled;

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final interactive = widget.onTap != null;
    final highlighted = interactive && (_hovered || _focused);
    final reduce = context.reduceMotion;
    final radius = BorderRadius.circular(widget.radius);
    final content = widget.padding == null
        ? widget.child
        : Padding(padding: widget.padding!, child: widget.child);

    if (!interactive) {
      return Container(
        margin: widget.margin,
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: radius,
          border: Border.all(color: t.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    }

    return Padding(
      padding: widget.margin ?? EdgeInsets.zero,
      child: AnimatedContainer(
        duration: context.motionDuration(PulsDurations.hover),
        curve: PulsCurves.easeOutMagical,
        transform: Matrix4.translationValues(
          0,
          highlighted && !_pressed && !reduce ? -2 : 0,
          0,
        ),
        decoration: BoxDecoration(
          color: highlighted ? t.surfaceRaised : t.surface,
          borderRadius: radius,
          border: Border.all(
            color: _focused && interactive
                ? t.brand
                : (highlighted ? t.borderStrong : t.border),
            width: 1,
          ),
        ),
        child: AnimatedScale(
          scale: interactive && _pressed && !reduce ? 0.99 : 1,
          duration: context.motionDuration(PulsDurations.press),
          curve: PulsCurves.easeOutMagical,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: interactive
                ? Semantics(
                    button: true,
                    child: InkWell(
                      onTap: widget.onTap,
                      onHover: (value) => setState(() => _hovered = value),
                      onFocusChange: (value) =>
                          setState(() => _focused = value),
                      onHighlightChanged: (value) =>
                          setState(() => _pressed = value),
                      borderRadius: radius,
                      hoverColor: Colors.transparent,
                      focusColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      splashFactory: NoSplash.splashFactory,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        child: content,
                      ),
                    ),
                  )
                : content,
          ),
        ),
      ),
    );
  }
}

/// A chip variant: smaller radius, tighter padding, for tags/badges.
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    this.icon,
    this.color,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? context.puls.brand;
    return GlassCard(
      radius: 10,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFamily: PulsColors.fontSans,
            ),
          ),
        ],
      ),
    );
  }
}
