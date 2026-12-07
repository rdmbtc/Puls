import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A flat card surface: solid fill + one hairline border.
///
/// This used to be a glassmorphic plate (backdrop blur, translucent mint
/// fill, catch-light and an outer "double-bezel" tray). Stacked on every
/// screen it read as decoration, so the card is now a plain surface.
///
/// [blur], [elevation], [borderAlpha], [fillAlpha] and [bezelled] are kept so
/// existing call sites compile, but they no longer change the rendering.
class GlassCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final t = context.puls;

    final body = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: t.border, width: 1),
        ),
        child:
            padding != null ? Padding(padding: padding!, child: child) : child,
      ),
    );

    if (onTap != null) {
      return GestureDetector(
          onTap: onTap, child: Container(margin: margin, child: body));
    }
    return Container(margin: margin, child: body);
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: accent),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              fontFamily: PulsColors.fontSans,
            ),
          ),
        ],
      ),
    );
  }
}
