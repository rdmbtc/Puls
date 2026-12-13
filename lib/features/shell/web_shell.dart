import 'package:flutter/material.dart';
import 'package:picons/picons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/puls_app_state.dart';
import '../../app/puls_app.dart';
import '../../core/config.dart';
import '../../core/tour_keys.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/lazy_indexed_stack.dart';
import '../../core/widgets/dot_grid_painter.dart';
import '../../core/widgets/puls_backdrop.dart';
import '../../core/widgets/puls_footer.dart';
import '../../core/widgets/deferred_tab_builder.dart';
import '../../core/widgets/puls_page_route.dart';
import '../../core/widgets/arc_network_selector.dart';
import '../../core/network/arc_network.dart';
import '../feed/feed_screen.dart' deferred as feed;
import '../discover/discover_screen.dart' deferred as discover;
import '../home/home_screen.dart' deferred as home;
import '../signals/signals_screen.dart' deferred as signals;
import '../portfolio/portfolio_screen.dart' deferred as portfolio;
import '../profile/profile_screen.dart' deferred as profile;
import '../profile/leaderboard_screen.dart' deferred as leaderboard;
import '../agent/agent_screen.dart' deferred as agent;
import '../agent/agent_inbox_widget.dart';
import '../onboarding/onboarding_sheet.dart';
import 'shell_nav.dart';

class WebShell extends StatefulWidget {
  const WebShell({super.key});

  @override
  State<WebShell> createState() => _WebShellState();
}

class _WebShellState extends State<WebShell>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  late final AnimationController _transCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  final _pages = [
    DeferredTabBuilder(
      loadLibrary: feed.loadLibrary,
      builder: (context) => feed.FeedScreen(),
    ),
    DeferredTabBuilder(
      loadLibrary: portfolio.loadLibrary,
      builder: (context) => portfolio.PortfolioScreen(),
    ),
    DeferredTabBuilder(
      loadLibrary: leaderboard.loadLibrary,
      builder: (context) => leaderboard.LeaderboardScreen(),
    ),
    DeferredTabBuilder(
      loadLibrary: agent.loadLibrary,
      builder: (context) => agent.AgentScreen(),
    ),
    DeferredTabBuilder(
      loadLibrary: signals.loadLibrary,
      builder: (context) => signals.SignalsScreen(),
    ),
  ];

  static final _items = [
    _NavItem(Picons.compass, 'Markets', tourFeedKey),
    _NavItem(Picons.chartBar, 'Portfolio', tourPortfolioKey),
    _NavItem(Picons.star, 'Creators', tourCreatorsKey),
    _NavItem(Picons.robot, 'Agent', tourAgentKey),
    _NavItem(Picons.lightning, 'Signals', GlobalKey(debugLabel: 'signalsNav')),
  ];

  @override
  void initState() {
    super.initState();
    _transCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1.0,
    );
    _fadeAnim = CurvedAnimation(parent: _transCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0.02, 0),
      end: Offset.zero,
    ).animate(_fadeAnim);
    maybeShowWelcome(this);
  }

  @override
  void dispose() {
    _transCtrl.dispose();
    super.dispose();
  }

  static const _tabIndex = {
    PulsTab.feed: 0,
    PulsTab.discover: 0,
    PulsTab.home: 0,
    PulsTab.portfolio: 1,
    PulsTab.leaderboard: 2,
    PulsTab.agent: 3,
    PulsTab.signals: 4,
  };

  Future<void> _goToTab(PulsTab tab) async {
    if (tab == PulsTab.profile) {
      await profile.loadLibrary();
      if (!mounted) return;
      Navigator.of(context)
          .push(pulsRoute(context, builder: (_) => profile.ProfileScreen()));
    } else if (tab == PulsTab.discover) {
      await discover.loadLibrary();
      if (!mounted) return;
      Navigator.of(context).push(
          pulsRoute(context, builder: (_) => discover.LegacyDiscoverScreen()));
    } else if (tab == PulsTab.home) {
      await home.loadLibrary();
      if (!mounted) return;
      Navigator.of(context)
          .push(pulsRoute(context, builder: (_) => home.LegacyHomeScreen()));
    } else {
      _navigate(_tabIndex[tab] ?? 0);
    }
  }

  void _navigate(int i) {
    if (i == _index) {
      if (i == 0) PulsStateScope.of(context).refresh();
      return;
    }
    _transCtrl.reverse().then((_) {
      setState(() => _index = i);
      _transCtrl.forward();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final isDark = context.isDark;
    final appState = PulsStateScope.of(context);

    // Theme-aware shell background — twin brand glows (mint ◤ + pink ◥) over a
    // calm canvas, echoing the signature pulse gradient. Subtle, premium, not washy.
    final canvas = t.bg;
    final mintGlow = isDark
        ? PulsColors.brandMint.withValues(alpha: 0.06)
        : PulsColors.brandMint.withValues(alpha: 0.06);
    final pinkGlow = isDark
        ? PulsColors.brandPinkDark.withValues(alpha: 0.06)
        : PulsColors.brandPink.withValues(alpha: 0.05);
    final dotColor = isDark
        ? Colors.white.withValues(alpha: 0.025)
        : PulsColors.brandPink.withValues(alpha: 0.025);

    return ShellNavScope(
      goToTab: _goToTab,
      child: Scaffold(
        backgroundColor: canvas,
        body: Stack(
          children: [
            // ── Single layered background (pages above are transparent, so this
            //    is the ONLY background — no double-bg behind the island nav). ──
            // Wrapped in a single RepaintBoundary so the gradients, DotGridPainter
            // (~2k circles) and FilmGrain rasterize into one cached GPU texture.
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Base canvas.
                      ColoredBox(color: canvas),
                      // Mint glow, upper-left.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(-0.85, -0.95),
                            radius: 1.1,
                            colors: [mintGlow, canvas.withValues(alpha: 0.0)],
                            stops: const [0.0, 0.55],
                          ),
                        ),
                      ),
                      // Pink glow, upper-right.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0.9, -0.85),
                            radius: 1.2,
                            colors: [pinkGlow, canvas.withValues(alpha: 0.0)],
                            stops: const [0.0, 0.6],
                          ),
                        ),
                      ),
                      // Soft vertical settle so content lower down sits on calm canvas.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [canvas.withValues(alpha: 0.0), canvas],
                            stops: const [0.45, 1.0],
                          ),
                        ),
                      ),
                      // Soft indigo depth orb, center-bottom — breaks the flat canvas.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0.1, 0.95),
                            radius: 1.3,
                            colors: [
                              isDark
                                  ? const Color(0xFF6366F1)
                                      .withValues(alpha: 0.07)
                                  : const Color(0xFF6366F1)
                                      .withValues(alpha: 0.05),
                              canvas.withValues(alpha: 0.0),
                            ],
                            stops: const [0.0, 0.6],
                          ),
                        ),
                      ),
                      CustomPaint(
                          painter:
                              DotGridPainter(color: dotColor, radius: 1.0)),
                      // Fixed film grain — physical paper feel, never repaints.
                      const FilmGrain(),
                    ],
                  ),
                ),
              ),
            ),
            // ── Shell: top island nav · content · footer ───────────────────
            Column(
              children: [
                _TopNav(
                  index: _index,
                  items: _items,
                  t: t,
                  isDark: isDark,
                  onTap: _navigate,
                  onToggleTheme: appState.toggleThemeMode,
                ),
                Expanded(
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      // Embedded pages set backgroundColor: Colors.transparent
                      // so the shell gradient above is the single background
                      // (fixes the double-background behind the island nav).
                      child: LazyIndexedStack(index: _index, children: _pages),
                    ),
                  ),
                ),
                const PulsFooter(),
              ],
            ),
            const AgentInboxWidget(),
          ],
        ),
      ),
    );
  }
}

// ── Top island nav ─────────────────────────────────────────────────────────────
class _TopNav extends StatelessWidget {
  const _TopNav({
    required this.index,
    required this.items,
    required this.t,
    required this.isDark,
    required this.onTap,
    required this.onToggleTheme,
  });

  final int index;
  final List<_NavItem> items;
  final PulsThemeColors t;
  final bool isDark;
  final ValueChanged<int> onTap;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Five distinct destinations leave enough room to keep labels visible
        // on standard laptop widths, where the old seven-item bar hid them.
        final showLabels = c.maxWidth >= 1280;
        // Compact: collapse brand text + wallet detail on small laptops.
        final compact = c.maxWidth < 1280;

        if (c.maxWidth < 900) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                _Brand(t: t, compact: true),
                const Spacer(),
                const ArcNetworkSelector(),
                const SizedBox(width: 8),
                _RightControls(
                    t: t,
                    isDark: isDark,
                    compact: true,
                    onToggleTheme: onToggleTheme),
              ]),
              const SizedBox(height: 8),
              _Island(
                  index: index,
                  items: items,
                  t: t,
                  isDark: isDark,
                  showLabels: c.maxWidth >= 780,
                  onTap: onTap),
            ]),
          );
        }

        // Row layout (brand · island · controls) constrained to maxWidth 1280
        // so navigation aligns with centered content on wide displays.
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      _Brand(t: t, compact: compact),
                      const Spacer(),
                      _Island(
                        index: index,
                        items: items,
                        t: t,
                        isDark: isDark,
                        showLabels: showLabels,
                        onTap: onTap,
                      ),
                      const Spacer(),
                      _RightControls(
                        t: t,
                        isDark: isDark,
                        compact: compact,
                        onToggleTheme: onToggleTheme,
                      ),
                    ],
                  ),
                ),
                const Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: ArcNetworkSelector())),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.t, this.compact = false});
  final PulsThemeColors t;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: t.brandSubtle,
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset('assets/logo.png', fit: BoxFit.cover),
        ),
        if (!compact) ...[
          const SizedBox(width: 10),
          Text(
            'Puls',
            style: TextStyle(
              fontFamily: PulsColors.fontDisplay,
              color: t.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ],
    );
    // The brand links back to the marketing landing (pulsmarket.tech).
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            launchUrl(Uri.parse(appBaseUrl), webOnlyWindowName: '_self'),
        child: Tooltip(message: 'pulsmarket.tech', child: row),
      ),
    );
  }
}

// ── The top nav bar holding the nav pills ───────────────────────────────────
class _Island extends StatelessWidget {
  const _Island({
    required this.index,
    required this.items,
    required this.t,
    required this.isDark,
    required this.showLabels,
    required this.onTap,
  });

  final int index;
  final List<_NavItem> items;
  final PulsThemeColors t;
  final bool isDark;
  final bool showLabels;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(items.length, (i) {
          final pill = _NavPill(
            key: items[i].key,
            item: items[i],
            selected: i == index,
            showLabel: showLabels,
            t: t,
            isDark: isDark,
            onTap: () => onTap(i),
          );
          if (items[i].label == 'Agent') {
            return KeyedSubtree(key: tourSwarmKey, child: pill);
          }
          return pill;
        }),
      ),
    );
  }
}

class _NavPill extends StatefulWidget {
  const _NavPill({
    super.key,
    required this.item,
    required this.selected,
    required this.showLabel,
    required this.t,
    required this.isDark,
    required this.onTap,
  });
  final _NavItem item;
  final bool selected;
  final bool showLabel;
  final PulsThemeColors t;
  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_NavPill> createState() => _NavPillState();
}

class _NavPillState extends State<_NavPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final selected = widget.selected;
    final idleIcon = t.textMuted;

    final pill = Container(
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: widget.showLabel ? 14 : 11,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: selected
              ? t.surfaceRaised
              : _hovered
                  ? t.surfaceRaised.withValues(alpha: 0.6)
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? t.borderStrong : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Picon(
              widget.item.icon,
              size: 17,
              color: selected ? t.brand : idleIcon,
            ),
            if (widget.showLabel) ...[
              const SizedBox(width: 8),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? t.text : t.textMuted,
                ),
                child: Text(widget.item.label),
              ),
            ],
          ],
        ),
      ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        // The pill is icon-only on narrow screens (Tooltip shows the label on
        // hover, but Tooltip isn't announced by screen readers). Announce it
        // as a button with the nav label + selected state so keyboard / AT
        // users can navigate the top nav.
        button: true,
        selected: widget.selected,
        label: widget.item.label,
        hint: widget.selected
            ? 'Currently on ${widget.item.label} tab'
            : 'Switch to ${widget.item.label} tab',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: widget.onTap,
          child: widget.showLabel
              ? pill
              : Tooltip(message: widget.item.label, child: pill),
        ),
      ),
    );
  }
}

// ── Right-side controls: wallet · theme · network ───────────────────────────────
class _RightControls extends StatelessWidget {
  const _RightControls({
    required this.t,
    required this.isDark,
    required this.compact,
    required this.onToggleTheme,
  });
  final PulsThemeColors t;
  final bool isDark;
  final bool compact;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WalletChip(t: t, compact: compact),
        const SizedBox(width: 4),
        _IconBtn(
          icon: Icons.account_circle_outlined,
          color: t.textMuted,
          semanticLabel: 'Account & wallet',
          onTap: () => ShellNavScope.of(context).goToTab(PulsTab.profile),
        ),
        const SizedBox(width: 8),
        _TerminalToggle(t: t, isDark: isDark),
        const SizedBox(width: 8),
        _ThemeToggle(t: t, isDark: isDark, onToggle: onToggleTheme),
      ],
    );
  }
}

class _WalletChip extends StatelessWidget {
  const _WalletChip({required this.t, this.compact = false});
  final PulsThemeColors t;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ArcNetworkController.instance,
      builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final wallet = WalletServiceScope.of(context);
    final ws = wallet.state;
    if (ws.walletAddress == null || ws.walletAddress!.isEmpty) {
      // Not connected в†’ show a quiet network badge instead.
      return _NetworkBadge(t: t);
    }

    final network = ArcNetworkController.instance;
    final showBalance = ws.canDisplayBalanceOn(network.chainId);
    final label = ws.isExternalWallet
        ? (network.isTestnet ? 'Testnet' : 'Mainnet')
        : (compact ? 'Testnet' : 'Google В· Testnet');
    final usdc =
        double.tryParse(ws.usdcBalance)?.toStringAsFixed(2) ?? ws.usdcBalance;

    return Container(
      key: tourUsdcKey,
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
                color: showBalance ? t.yes : t.textSubtle,
                shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          if (!compact || ws.isExternalWallet || !showBalance) ...[
            Text(
              label,
              style: TextStyle(
                color: t.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            Container(width: 1, height: 14, color: t.border),
            const SizedBox(width: 8),
          ],
          Tooltip(
              message: ws.isExternalWallet
                  ? (showBalance
                      ? '${network.networkLabel} В· ${ws.walletAddress}'
                      : ws.error ??
                          'Connect your wallet to ${network.networkLabel} to verify its balance.')
                  : 'Google wallet В· Arc Testnet. Select Testnet to view test USDC.',
              child: Text(
                showBalance
                    ? '\$$usdc'
                    : ws.isExternalWallet
                        ? (ws.isLoading ? 'ConnectingвЂ¦' : 'Reconnect')
                        : 'wallet',
                style: TextStyle(
                  color: showBalance ? t.yes : t.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              )),
          const SizedBox(width: 6),
          _IconBtn(
            icon: Icons.logout_rounded,
            color: t.textSubtle,
            onTap: wallet.signOut,
            semanticLabel: 'Sign out',
          ),
        ],
      ),
    );
  }
}

class _NetworkBadge extends StatelessWidget {
  const _NetworkBadge({required this.t});
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ArcNetworkController.instance,
      builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: t.yes, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            ArcNetworkController.instance.networkLabel,
            style: TextStyle(
              color: t.textMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeToggle extends StatefulWidget {
  const _ThemeToggle({
    required this.t,
    required this.isDark,
    required this.onToggle,
  });
  final PulsThemeColors t;
  final bool isDark;
  final VoidCallback onToggle;

  @override
  State<_ThemeToggle> createState() => _ThemeToggleState();
}

class _ThemeToggleState extends State<_ThemeToggle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        button: true,
        label: widget.isDark ? 'Switch to light theme' : 'Switch to dark theme',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: widget.onToggle,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _hovered ? t.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border:
                  Border.all(color: _hovered ? t.border : Colors.transparent),
            ),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Picon(
                  key: ValueKey(widget.isDark),
                  widget.isDark ? Picons.sun : Picons.moon,
                  size: 18,
                  color: t.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconBtn extends StatefulWidget {
  const _IconBtn({
    required this.icon,
    required this.color,
    required this.onTap,
    this.semanticLabel,
  });
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  State<_IconBtn> createState() => _IconBtnState();
}

class _IconBtnState extends State<_IconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.semanticLabel;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        // An icon-only button without a label is announced by screen readers
        // as a bare "button" with no context. The sign-out button (logout
        // icon) is the critical one — without this label, an AT user can't
        // tell what it does.
        button: true,
        label: label,
        excludeSemantics: label == null,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: _hovered ? context.puls.surfaceRaised : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(widget.icon, size: 14, color: widget.color),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  _NavItem(this.icon, this.label, this.key);
  final PiconData icon;
  final String label;
  final GlobalKey key;
}

class _TerminalToggle extends StatefulWidget {
  const _TerminalToggle({
    required this.t,
    required this.isDark,
  });
  final PulsThemeColors t;
  final bool isDark;

  @override
  State<_TerminalToggle> createState() => _TerminalToggleState();
}

class _TerminalToggleState extends State<_TerminalToggle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return Tooltip(
      message: 'AI Bloomberg Terminal',
      child: Semantics(
        button: true,
        label: 'Open AI Bloomberg Terminal',
        hint: 'Real-time agent trading terminal with live market events.',
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            // The AI Bloomberg Terminal now lives at terminal.pulsmarket.tech
            // (a standalone host) instead of an in-app route — open it there.
            onTap: () => launchUrl(
              Uri.parse('https://terminal.pulsmarket.tech'),
              mode: LaunchMode.externalApplication,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _hovered
                    ? t.brand.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _hovered
                      ? t.brand.withValues(alpha: 0.4)
                      : Colors.transparent,
                ),
              ),
              child: Center(
                child: Icon(
                  Icons.terminal_rounded,
                  size: 18,
                  color: _hovered ? t.brand : t.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
