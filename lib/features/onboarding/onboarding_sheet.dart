import 'package:flutter/material.dart';
import 'package:picons/picons.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/pulse_button.dart';
import '../../core/widgets/puls_sheet.dart';
import '../../core/widgets/tactile.dart';
import '../shell/shell_nav.dart';
import '../portfolio/funds_sheet.dart';
import 'onboarding_content.dart';
import 'onboarding_flags.dart';

/// Shows the one-time welcome sheet after the first frame, if this device has
/// never seen it. Safe to call from any shell's `initState`.
void maybeShowWelcome(State state) {
  if (OnboardingFlags.welcomeSeen) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted) return;
    OnboardingSheet.show(state.context, PulsTab.feed, isWelcome: true);
  });
}

/// A light, non-blocking onboarding bottom sheet. Shows a few scannable tip
/// cards for one tab. Opened from the "?" help button, or auto-shown once on a
/// device's very first launch (welcome).
class OnboardingSheet extends StatelessWidget {
  const OnboardingSheet({
    required this.tab,
    this.isWelcome = false,
    super.key,
  });

  final PulsTab tab;
  final bool isWelcome;

  /// Opens the sheet for [tab] and records that the tab's tips were seen
  /// (clears the "new" pulse dot on the help button).
  static Future<void> show(
    BuildContext context,
    PulsTab tab, {
    bool isWelcome = false,
  }) {
    if (isWelcome) {
      OnboardingFlags.markWelcomeSeen();
    }
    OnboardingFlags.markTabSeen(tab);
    return PulsSheet.show<void>(
      context,
      builder: (_) => OnboardingSheet(tab: tab, isWelcome: isWelcome),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final content = OnboardingContent.forTab(tab);
    final maxH = MediaQuery.sizeOf(context).height * 0.82;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxH, maxWidth: 560),
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: t.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Header(t: t, content: content),
            if (isWelcome)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Container(
                  height: 112,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: t.surfaceRaised,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: t.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/onboarding/slide_swipe.jpg',
                        fit: BoxFit.cover,
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              t.bg.withValues(alpha: 0.45),
                            ],
                            stops: const [0.5, 1.0],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                itemCount: content.tips.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: t.border,
                ),
                itemBuilder: (_, i) => _TipRow(t: t, tip: content.tips[i]),
              ),
            ),
            Divider(height: 1, color: t.border),
            _Footer(t: t, isWelcome: isWelcome),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.t, required this.content});

  final PulsThemeColors t;
  final OnboardingContent content;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 16),
      decoration: BoxDecoration(
        color: t.surfaceRaised.withValues(alpha: 0.55),
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PulsDragHandle(),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: t.surfaceRaised,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.borderStrong),
                ),
                child: Center(
                  child: Picon(content.icon, size: 20, color: t.brand),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      content.title,
                      style: TextStyle(
                        fontFamily: PulsColors.fontDisplay,
                        color: t.text,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      content.subtitle,
                      style: TextStyle(
                        color: t.textMuted,
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              _CloseBtn(t: t),
            ],
          ),
        ],
      ),
    );
  }
}

class _CloseBtn extends StatelessWidget {
  const _CloseBtn({required this.t});
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: t.surface.withValues(alpha: 0.7),
          shape: BoxShape.circle,
          border: Border.all(color: t.border),
        ),
        child: Icon(Icons.close_rounded, size: 16, color: t.textMuted),
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  const _TipRow({required this.t, required this.tip});

  final PulsThemeColors t;
  final OnboardingTip tip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: t.surfaceRaised,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: t.border),
            ),
            child: Center(
              child: Picon(tip.icon, size: 17, color: PulsColors.brandMint),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tip.title,
                  style: TextStyle(
                    color: t.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  tip.body,
                  style: TextStyle(
                    color: t.textMuted,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.t, required this.isWelcome});

  final PulsThemeColors t;
  final bool isWelcome;

  @override
  Widget build(BuildContext context) {
    if (isWelcome) {
      // New-user activation: lead straight to funding so an empty wallet isn't a dead end.
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Row(
          children: [
            Tactile(
              onTap: () => Navigator.of(context).maybePop(),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Text('Explore first',
                    style: TextStyle(
                        color: t.textMuted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600)),
              ),
            ),
            const Spacer(),
            PulseButton(
              label: 'Fund wallet',
              icon: Icons.south_west_rounded,
              expand: false,
              height: 44,
              onPressed: () {
                Navigator.of(context).maybePop();
                FundsSheet.show(context);
              },
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Tap ? on any tab to see tips again.',
              style: TextStyle(
                color: t.textSubtle,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          PulseButton(
            label: 'Got it',
            expand: false,
            height: 42,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}
