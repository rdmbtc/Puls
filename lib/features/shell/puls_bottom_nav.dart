import 'package:flutter/material.dart';
import 'package:picons/picons.dart';

import '../../core/motion.dart';
import '../../core/theme/app_theme.dart';

/// A matte floating dock with a single gliding pulse-gradient selection.
/// Supports touch, keyboard focus and reduced motion.
///
/// Pure presentation — the parent owns [index] and reacts to [onTap] (which is
/// also fired when the already-active tab is tapped, so callers can refresh).
class PulsBottomNav extends StatelessWidget {
  const PulsBottomNav({
    required this.index,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final int index;
  final bool isDark;
  final ValueChanged<int> onTap;

  static final _items = <PulsNavItem>[
    PulsNavItem(Picons.compass, 'Markets'),
    PulsNavItem(Picons.chartBar, 'Portfolio'),
    PulsNavItem(Picons.star, 'Creators'),
    PulsNavItem(Picons.robot, 'Agent'),
    PulsNavItem(Picons.lightning, 'Signals'),
  ];

  // Inset of the gliding pill within each tab cell.
  static const double _pillH = 4;
  static const double _pillV = 7;
  static const double _labelSize = 11;

  static bool _labelsFit(BuildContext context, double cellWidth) {
    final availableWidth = cellWidth - _pillH * 2;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      for (final item in _items) {
        painter.text = TextSpan(
          text: item.label,
          style: const TextStyle(
            fontFamily: PulsColors.fontSans,
            fontSize: _labelSize,
            fontWeight: FontWeight.w700,
          ),
        );
        painter.layout();
        if (painter.width > availableWidth) return false;
      }
      return true;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? PulsColors.dark100 : const Color(0xFFFFFFFF);
    final borderColor = isDark ? const Color(0xFF222B40) : PulsColors.gray200;
    final labelHeight = MediaQuery.textScalerOf(context).scale(_labelSize);

    // Honour the OS "reduce motion" setting — glide instantly when requested.
    final reduceMotion = context.reduceMotion;
    final glideDuration =
        reduceMotion ? Duration.zero : PulsDurations.transition;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: borderColor),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: PulsColors.gray900.withValues(alpha: 0.06),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cellWidth = constraints.maxWidth / _items.length;
                  final showLabels = _labelsFit(context, cellWidth);
                  final tabHeight = showLabels ? 56 + labelHeight : 58.0;

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!showLabels)
                        ExcludeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                            child: Text(
                              _items[index].label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: PulsColors.fontSans,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? PulsColors.dark900
                                    : PulsColors.gray900,
                              ),
                            ),
                          ),
                        ),
                      SizedBox(
                        height: tabHeight,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AnimatedPositioned(
                              duration: glideDuration,
                              curve: reduceMotion
                                  ? Curves.linear
                                  : PulsCurves.easeOutMagical,
                              left: index * cellWidth + _pillH,
                              top: _pillV,
                              width: cellWidth - _pillH * 2,
                              height: tabHeight - _pillV * 2,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: PulsColors.pulseGradient,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: List.generate(_items.length, (i) {
                                return Expanded(
                                  child: _NavCell(
                                    item: _items[i],
                                    selected: i == index,
                                    isDark: isDark,
                                    showLabel: showLabels,
                                    onTap: () => onTap(i),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A single tab cell: icon + label with a press-scale, a web hover highlight,
/// and colours that animate as selection moves between tabs.
class _NavCell extends StatefulWidget {
  const _NavCell({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.showLabel,
    required this.onTap,
  });

  final PulsNavItem item;
  final bool selected;
  final bool isDark;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  State<_NavCell> createState() => _NavCellState();
}

class _NavCellState extends State<_NavCell> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final isDark = widget.isDark;
    final reduceMotion = context.reduceMotion;
    final colorDuration = reduceMotion ? Duration.zero : PulsDurations.hover;

    final restIcon = isDark ? PulsColors.dark600 : PulsColors.gray500;
    final restLabel = isDark ? PulsColors.dark600 : PulsColors.gray500;
    final hoverTint = isDark ? PulsColors.brandPinkDark : PulsColors.brandPink;
    const selectedInk = PulsColors.dark50;

    final iconColor =
        selected ? selectedInk : (_hovered ? hoverTint : restIcon);
    final labelColor =
        selected ? selectedInk : (_hovered ? hoverTint : restLabel);

    return Semantics(
      button: true,
      selected: selected,
      label: widget.item.label,
      onTap: widget.onTap,
      hint: selected
          ? 'Currently on ${widget.item.label} tab'
          : 'Switch to ${widget.item.label} tab',
      child: Tooltip(
        message: widget.item.label,
        excludeFromSemantics: true,
        preferBelow: false,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: widget.onTap,
            onHover: (hovered) => setState(() => _hovered = hovered),
            onFocusChange: (focused) => setState(() => _focused = focused),
            onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
            hoverColor: Colors.transparent,
            focusColor: Colors.transparent,
            highlightColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            excludeFromSemantics: true,
            child: AnimatedContainer(
              duration: colorDuration,
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              decoration: BoxDecoration(
                color: _hovered && !selected
                    ? hoverTint.withValues(alpha: 0.07)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _focused
                      ? (selected ? selectedInk : hoverTint)
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: AnimatedScale(
                scale: _pressed && !reduceMotion ? 0.98 : 1.0,
                duration: reduceMotion ? Duration.zero : PulsDurations.press,
                curve: PulsCurves.easeOutMagical,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      scale: selected && !reduceMotion ? 1.04 : 1.0,
                      duration: colorDuration,
                      curve: PulsCurves.easeOutMagical,
                      child: Picon(
                        widget.item.icon,
                        size: widget.showLabel ? 20 : 24,
                        color: iconColor,
                      ),
                    ),
                    if (widget.showLabel) ...[
                      const SizedBox(height: 4),
                      AnimatedDefaultTextStyle(
                        duration: colorDuration,
                        style: TextStyle(
                          fontFamily: PulsColors.fontSans,
                          fontSize: PulsBottomNav._labelSize,
                          height: 1.2,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: labelColor,
                        ),
                        child: ExcludeSemantics(
                          child: Text(widget.item.label, maxLines: 1),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PulsNavItem {
  const PulsNavItem(this.icon, this.label);
  final PiconData icon;
  final String label;
}
