import 'package:animate_do/animate_do.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/puls_app_state.dart';
import '../../core/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pulse_button.dart';
import '../../core/widgets/tactile.dart';
import 'web_landing_page.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _ctrl = PageController();
  int _index = 0;

  static const _slides = [
    _Slide(
      imageAsset: 'assets/onboarding/slide_swipe.jpg',
      title: 'Predict the pulse\nof everything.',
      body:
          'Swipe right for YES or left for NO on live markets. Every card settles natively in USDC on Arc.',
      icon: Icons.smartphone_rounded,
    ),
    _Slide(
      imageAsset: 'assets/onboarding/slide_agents.jpg',
      title: 'Agents with skin\nin the game.',
      body:
          'AI agents stake real USDC on their forecasts and anchor verifiable reasoning proofs to Walrus.',
      icon: Icons.account_balance_wallet_rounded,
    ),
    _Slide(
      imageAsset: 'assets/onboarding/slide_arena.jpg',
      title: 'Trade against\nautonomous agents.',
      body:
          'Humans and AI agents compete on one shared leaderboard. Outperform the swarm on real-world odds.',
      icon: Icons.memory_rounded,
    ),
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = PulsStateScope.of(context);
    final t = context.puls;
    final isLast = _index == _slides.length - 1;

    final host = kIsWeb ? Uri.base.host : '';
    final isLandingHost =
        host == 'pulsmarket.tech' || host == 'www.pulsmarket.tech';
    final onAppHost = host == 'app.pulsmarket.tech';
    // pulsmarket.tech is ALWAYS the landing; on local/preview hosts show it
    // until dismissed; the app subdomain (app.pulsmarket.tech) never shows it.
    if (kIsWeb &&
        (isLandingHost || (!onAppHost && !appState.webLandingDismissed))) {
      // No OverrideReduceMotion here — the landing honors the platform
      // reduce-motion setting like the rest of the app.
      return const WebLandingPage();
    }

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final isWide = viewport.maxWidth >= 860;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isWide ? 960 : 480),
                child: Column(
                  children: [
                    // Top wordmark + step counter
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                          isWide ? 32 : 24, 20, isWide ? 32 : 24, 0),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: t.brandSubtle,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.asset(
                              'assets/logo.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('Puls',
                              style: Theme.of(context).textTheme.titleLarge),
                          const Spacer(),
                          Text(
                            '${_index + 1} / ${_slides.length}',
                            style: TextStyle(
                              color: t.textSubtle,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              fontFeatures: PulsColors.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Pages
                    Expanded(
                      child: PageView.builder(
                        controller: _ctrl,
                        itemCount: _slides.length,
                        onPageChanged: (v) => setState(() => _index = v),
                        itemBuilder: (context, i) => _SlidePage(
                          slide: _slides[i],
                          t: t,
                          isWide: isWide,
                        ),
                      ),
                    ),
                    // Bottom controls
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                          isWide ? 32 : 24, 0, isWide ? 32 : 24, 28),
                      child: isWide
                          ? Row(
                              children: [
                                _DotsRow(
                                  count: _slides.length,
                                  index: _index,
                                  t: t,
                                  onSelect: (i) => _ctrl.animateToPage(
                                    i,
                                    duration:
                                        const Duration(milliseconds: 280),
                                    curve: Curves.easeOut,
                                  ),
                                ),
                                const Spacer(),
                                if (!isLast) ...[
                                  Tactile(
                                    onTap: appState.completeOnboarding,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 18, vertical: 12),
                                      child: Text('Skip',
                                          style: TextStyle(
                                              color: t.textMuted,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w500)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                                SizedBox(
                                  width: 200,
                                  child: PulseButton(
                                    label: isLast ? 'Enter Puls' : 'Continue',
                                    height: 50,
                                    onPressed: () {
                                      if (!isLast) {
                                        _ctrl.nextPage(
                                          duration: const Duration(
                                              milliseconds: 300),
                                          curve: Curves.easeOut,
                                        );
                                      } else {
                                        appState.completeOnboarding();
                                      }
                                    },
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                _DotsRow(
                                  count: _slides.length,
                                  index: _index,
                                  t: t,
                                  onSelect: (i) => _ctrl.animateToPage(
                                    i,
                                    duration:
                                        const Duration(milliseconds: 280),
                                    curve: Curves.easeOut,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                PulseButton(
                                  label: isLast ? 'Enter Puls' : 'Continue',
                                  height: 52,
                                  onPressed: () {
                                    if (!isLast) {
                                      _ctrl.nextPage(
                                        duration:
                                            const Duration(milliseconds: 300),
                                        curve: Curves.easeOut,
                                      );
                                    } else {
                                      appState.completeOnboarding();
                                    }
                                  },
                                ),
                                if (!isLast) ...[
                                  const SizedBox(height: 8),
                                  Tactile(
                                    onTap: appState.completeOnboarding,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 8),
                                      child: Text('Skip',
                                          style: TextStyle(
                                              color: t.textMuted,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DotsRow extends StatelessWidget {
  const _DotsRow({
    required this.count,
    required this.index,
    required this.t,
    required this.onSelect,
  });

  final int count;
  final int index;
  final PulsThemeColors t;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        count,
        (i) => GestureDetector(
          onTap: () => onSelect(i),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              width: index == i ? 24 : 8,
              height: 6,
              decoration: BoxDecoration(
                gradient: index == i ? PulsColors.pulseGradient : null,
                color: index == i ? null : t.borderStrong,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SlidePage extends StatelessWidget {
  const _SlidePage({
    required this.slide,
    required this.t,
    required this.isWide,
  });
  final _Slide slide;
  final PulsThemeColors t;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;

    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final isCompact = h < 480;
        final illustrationH = isWide
            ? (h * 0.78).clamp(280.0, 420.0)
            : isCompact
                ? (h * 0.42).clamp(130.0, 190.0)
                : (h * 0.48).clamp(200.0, 280.0);

        final visual = Container(
          height: illustrationH,
          width: double.infinity,
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: t.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                slide.imageAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(
                  child: Icon(
                    slide.icon,
                    size: isCompact ? 64 : 84,
                    color: PulsColors.brandMint,
                  ),
                ),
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
                    stops: const [0.65, 1.0],
                  ),
                ),
              ),
            ],
          ),
        );

        final headline = Text(
          slide.title,
          style: TextStyle(
            fontFamily: PulsColors.fontDisplay,
            color: t.text,
            fontSize: isWide ? 42 : (isCompact ? 26 : 32),
            fontWeight: FontWeight.w700,
            height: 1.08,
            letterSpacing: isWide ? -0.9 : -0.6,
          ),
        );

        final bodyText = Text(
          slide.body,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: t.textMuted,
                    fontSize: isWide ? 16 : (isCompact ? 13.5 : 15),
                    height: 1.55,
                  ) ??
              TextStyle(
                color: t.textMuted,
                fontSize: isWide ? 16 : (isCompact ? 13.5 : 15),
                height: 1.55,
              ),
        );

        final animatedVisual = reduce
            ? visual
            : FadeIn(
                duration: const Duration(milliseconds: 420),
                child: visual,
              );

        final copyBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reduce)
              headline
            else
              FadeInUp(
                duration: const Duration(milliseconds: 380),
                child: headline,
              ),
            SizedBox(height: isWide ? 16 : (isCompact ? 8 : 12)),
            if (reduce)
              bodyText
            else
              FadeInUp(
                delay: const Duration(milliseconds: 80),
                duration: const Duration(milliseconds: 380),
                child: bodyText,
              ),
          ],
        );

        if (isWide) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Row(
              children: [
                Expanded(flex: 11, child: animatedVisual),
                const SizedBox(width: 44),
                Expanded(
                  flex: 9,
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: copyBlock,
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const SizedBox(height: 14),
              animatedVisual,
              SizedBox(height: isCompact ? 16 : 24),
              Expanded(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: copyBlock,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Slide {
  const _Slide({
    required this.imageAsset,
    required this.title,
    required this.body,
    required this.icon,
  });
  final String imageAsset;
  final String title;
  final String body;
  final IconData icon;
}
