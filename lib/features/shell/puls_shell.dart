import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/lazy_indexed_stack.dart';
import '../../core/widgets/arc_network_selector.dart';
import '../feed/feed_screen.dart';
import 'puls_bottom_nav.dart';
import '../portfolio/portfolio_screen.dart';
import '../profile/profile_screen.dart';
import '../signals/signals_screen.dart';
import '../../core/widgets/puls_page_route.dart';
import '../discover/discover_screen.dart';
import '../home/home_screen.dart';
import '../profile/leaderboard_screen.dart';
import '../agent/agent_screen.dart';
import '../onboarding/onboarding_sheet.dart';
import 'shell_nav.dart';
import 'web_shell.dart';

class PulsShell extends StatelessWidget {
  const PulsShell({super.key});

  @override
  Widget build(BuildContext context) {
    // On web: use mobile shell for narrow screens (phones/PWA), desktop shell for wide
    if (kIsWeb) {
      final width = MediaQuery.sizeOf(context).width;
      if (width < 600) return const _MobileShell();
      return const WebShell();
    }
    return const _MobileShell();
  }
}

class _MobileShell extends StatefulWidget {
  const _MobileShell();

  @override
  State<_MobileShell> createState() => _PulsShellState();
}

class _PulsShellState extends State<_MobileShell> {
  // The primary navigation has five distinct destinations.
  int _index = 0;

  @override
  void initState() {
    super.initState();
    maybeShowWelcome(this);
  }

  static const _pages = [
    FeedScreen(),
    PortfolioScreen(),
    LeaderboardScreen(),
    AgentScreen(),
    SignalsScreen(),
  ];

  // Map shell-independent tab ids → (navIndex, browseIndex?).
  void _goToTab(PulsTab tab) {
    switch (tab) {
      case PulsTab.feed:
        setState(() => _index = 0);
        break;
      case PulsTab.discover:
        Navigator.of(context).push(
            pulsRoute(context, builder: (_) => const LegacyDiscoverScreen()));
        break;
      case PulsTab.home:
        Navigator.of(context)
            .push(pulsRoute(context, builder: (_) => const LegacyHomeScreen()));
        break;
      case PulsTab.portfolio:
        setState(() => _index = 1);
        break;
      case PulsTab.leaderboard:
        setState(() => _index = 2);
        break;
      case PulsTab.agent:
        setState(() => _index = 3);
        break;
      case PulsTab.signals:
        setState(() => _index = 4);
        break;
      case PulsTab.profile:
        Navigator.of(context)
            .push(pulsRoute(context, builder: (_) => const ProfileScreen()));
        break;
    }
  }

  void _onNavTap(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final isLight = !context.isDark;

    return ShellNavScope(
      goToTab: _goToTab,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: isLight
            ? SystemUiOverlayStyle.dark
                .copyWith(statusBarColor: Colors.transparent)
            : SystemUiOverlayStyle.light
                .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: t.bg,
          extendBody: true,
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              const Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: ArcNetworkSelector(),
                ),
              ),
              Expanded(
                  child: LazyIndexedStack(index: _index, children: _pages)),
            ]),
          ),
          bottomNavigationBar: PulsBottomNav(
            index: _index,
            isDark: !isLight,
            onTap: _onNavTap,
          ),
        ),
      ),
    );
  }
}
