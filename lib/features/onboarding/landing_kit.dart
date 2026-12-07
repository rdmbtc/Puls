import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/pulse_dot.dart';

export '../../core/widgets/gradient_text.dart' show AnimatedGradientText;

/// Shared building blocks for the marketing landing sections: a quiet
/// section label and a solid two-tone serif headline.
///
/// The brand gradient is reserved for the logo and one hero word, so nothing
/// here uses it.

// -- Section label -----------------------------------------------------------
class LandingEyebrow extends StatelessWidget {
  const LandingEyebrow({
    super.key,
    required this.label,
    this.icon = Icons.auto_awesome_rounded,
    this.live = false,
  });

  final String label;

  /// Kept so existing call sites compile. No longer rendered.
  final IconData icon;

  /// When true, shows a pulsing "live" dot before the label.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (live) ...[
          const PulseDot(
              size: 6,
              color: Color(0xFF22C55E),
              period: Duration(milliseconds: 1400)),
          const SizedBox(width: 8),
        ],
        Text(
          label,
          style: TextStyle(
            color: t.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}

// -- Serif headline ----------------------------------------------------------
class LandingHeadline extends StatelessWidget {
  const LandingHeadline({
    super.key,
    required this.lead,
    required this.accent,
    required this.isMobile,
    this.animateAccent = true,
  });

  final String lead;
  final String accent;
  final bool isMobile;

  /// Kept so existing call sites compile. The accent line is static now.
  final bool animateAccent;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final size = isMobile ? 28.0 : 44.0;
    final style = TextStyle(
      fontFamily: PulsColors.fontDisplay,
      color: t.text,
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.1,
      letterSpacing: -1.3,
    );
    return Column(
      children: [
        Text(lead, textAlign: TextAlign.center, style: style),
        Text(
          accent,
          textAlign: TextAlign.center,
          style: style.copyWith(color: t.textMuted),
        ),
      ],
    );
  }
}
