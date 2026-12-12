import 'package:animate_do/animate_do.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/widgets/puls_snack.dart';
import '../../core/widgets/puls_page_route.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/puls_app.dart';
import '../../app/puls_app_state.dart';
import '../../core/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/puls_sheet.dart';
import '../../core/widgets/puls_avatar.dart';
import '../../core/widgets/tactile.dart';
import '../../core/widgets/gradient_text.dart';
import '../wallet/wallet_service.dart';
import '../chat/inbox_screen.dart';
import '../shell/web_layout.dart';
import '../shell/shell_nav.dart';
import '../onboarding/help_button.dart';
import '../support/support_screen.dart';
import 'trade_history_row.dart';
import '../portfolio/bridge_sheet.dart';
import '../portfolio/swap_sheet.dart';
import '../portfolio/funds_sheet.dart';
import 'api_keys_card.dart';
import '../../core/config.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _displayName;
  String? _bio;
  String? _avatarUrl;
  bool _loadingProfile = false;
  List<dynamic> _trades = [];

  /// True once we know the signed-in user has no display name set yet — used to
  /// nudge them to pick a nickname (so they don't show up nameless on the
  /// leaderboard). Hidden while the profile is still loading to avoid flicker.
  bool get _needsNickname =>
      !_loadingProfile &&
      (_displayName == null || _displayName!.trim().isEmpty);

  String? _lastUserId;

  @override
  void initState() {
    super.initState();
    Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      if (mounted) {
        setState(() {});
        _loadProfileData();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final wallet = WalletServiceScope.of(context);
      if (wallet.state.userId != null) {
        wallet.refreshBalance();
        _loadProfileData();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wallet = WalletServiceScope.of(context);
    final userId = wallet.state.userId;
    if (userId != null && userId != _lastUserId) {
      _lastUserId = userId;
      wallet.refreshBalance();
      _loadProfileData();
    }
  }

  Future<void> _loadProfileData() async {
    final wallet = WalletServiceScope.of(context);
    final userId = wallet.state.userId;
    if (userId == null) return;

    if (mounted) setState(() => _loadingProfile = true);
    try {
      final data = await wallet.getUserProfile(userId);
      if (mounted) {
        setState(() {
          _displayName = data['profile']?['display_name'];
          _bio = data['profile']?['bio'];
          _avatarUrl = data['profile']?['avatar_url'];
          _trades = data['trades'] as List<dynamic>? ?? const [];
          _loadingProfile = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingProfile = false);
      }
    }
  }

  /// Bottom-of-profile section listing every trade the signed-in user made
  /// (Bought/Sold/Claimed), newest first — mirror of the public profile's
  /// trade history, but for your own account.
  Widget _myTradesSection(PulsThemeColors t) {
    const cap = 25;
    final trades = _trades.take(cap).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 12,
              decoration: BoxDecoration(
                color: t.brand,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.receipt_long_rounded, size: 12, color: t.brand),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'MY TRADES',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: t.textSubtle,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (trades.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: t.surfaceRaised,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.border),
            ),
            child: Row(
              children: [
                Icon(Icons.history_rounded, color: t.textMuted, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No trades yet — buy YES or NO on any market to start.',
                    style: TextStyle(color: t.textMuted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < trades.length; i++) ...[
            TradeHistoryRow(trade: trades[i], t: t),
            if (i < trades.length - 1) const SizedBox(height: 10),
          ],
        if (_trades.length > cap) ...[
          const SizedBox(height: 10),
          Text(
            'Showing $cap of ${_trades.length} trades',
            style: TextStyle(
                color: t.textSubtle, fontSize: 10.5, letterSpacing: 0.3),
          ),
        ],
      ],
    );
  }

  void _showEditProfileDialog() {
    final wallet = WalletServiceScope.of(context);
    final ws = wallet.state;
    if (ws.userId == null) return;

    final defaultName = ws.isExternalWallet
        ? (ws.walletAddress != null && ws.walletAddress!.length > 10
            ? '${ws.walletAddress!.substring(0, 6)}...${ws.walletAddress!.substring(ws.walletAddress!.length - 4)}'
            : ws.walletAddress ?? 'Puls Trader')
        : (_displayName ??
            Supabase
                .instance.client.auth.currentUser?.userMetadata?['full_name'] ??
            Supabase.instance.client.auth.currentUser?.userMetadata?['name'] ??
            'Puls Trader') as String;

    final nameController =
        TextEditingController(text: _displayName ?? defaultName);
    final bioController = TextEditingController(text: _bio ?? '');
    final avatarController = TextEditingController(text: _avatarUrl ?? '');

    showDialog(
      context: context,
      builder: (context) {
        final t = context.puls;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: cardDecoration(t, radius: 20),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit Profile',
                          style: TextStyle(
                              color: t.text,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5),
                        ),
                        const SizedBox(height: 16),
                        Text('DISPLAY NAME',
                            style: TextStyle(
                                color: t.textSubtle,
                                fontSize: 10,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextField(
                          controller: nameController,
                          style: TextStyle(color: t.text, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Enter name...',
                            hintStyle: TextStyle(color: t.textMuted),
                            filled: true,
                            fillColor: t.surface,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: t.border)),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: t.border)),
                            focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: t.brand)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text('BIO',
                            style: TextStyle(
                                color: t.textSubtle,
                                fontSize: 10,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextField(
                          controller: bioController,
                          style: TextStyle(color: t.text, fontSize: 14),
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText: 'Tell us about yourself...',
                            hintStyle: TextStyle(color: t.textMuted),
                            filled: true,
                            fillColor: t.surface,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: t.border)),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: t.border)),
                            focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: t.brand)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text('AVATAR URL',
                            style: TextStyle(
                                color: t.textSubtle,
                                fontSize: 10,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: avatarController,
                                style: TextStyle(color: t.text, fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: 'Paste image URL...',
                                  hintStyle: TextStyle(color: t.textMuted),
                                  filled: true,
                                  fillColor: t.surface,
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(color: t.border)),
                                  enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(color: t.border)),
                                  focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(color: t.brand)),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: Text('Cancel',
                                  style: TextStyle(
                                      color: t.textSubtle,
                                      fontWeight: FontWeight.bold)),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton(
                              onPressed: () async {
                                final snack = PulsSnack.of(context);
                                final newName = nameController.text.trim();
                                final newBio = bioController.text.trim();
                                final newAvatar = avatarController.text.trim();

                                if (newName.isEmpty) {
                                  snack.error('Name cannot be empty');
                                  return;
                                }

                                Navigator.of(context).pop();

                                snack.show('Updating profile…',
                                    duration: const Duration(seconds: 1));

                                try {
                                  await wallet.updateProfile(
                                    displayName: newName,
                                    bio: newBio,
                                    avatarUrl: newAvatar,
                                  );

                                  if (!ws.isExternalWallet) {
                                    await Supabase.instance.client.auth
                                        .updateUser(
                                      UserAttributes(
                                        data: {
                                          'full_name': newName,
                                          'avatar_url': newAvatar,
                                        },
                                      ),
                                    );
                                  }

                                  await _loadProfileData();

                                  snack
                                      .success('Profile updated successfully!');
                                } catch (e) {
                                  snack.error('Couldn\'t save — $e');
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: t.brand,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              child: const Text('Save',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = PulsStateScope.of(context);
    final wallet = WalletServiceScope.of(context);
    final t = context.puls;
    final isDark = appState.themeMode == ThemeMode.dark;
    final ws = wallet.state;
    final supaUser = Supabase.instance.client.auth.currentUser;

    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = kIsWeb && width >= 900;

    Widget body;
    if (isDesktop) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left Column: Profile Card + Wallet Control Panel
            Expanded(
              flex: 4,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ProfileCard(
                      t: t,
                      supaUser: supaUser,
                      ws: ws,
                      displayName: _displayName,
                      avatarUrl: _avatarUrl,
                      onEditTap: _showEditProfileDialog,
                    ),
                    if (ws.userId != null && _needsNickname) ...[
                      const SizedBox(height: 16),
                      _NicknameReminderCard(
                          t: t, onTap: _showEditProfileDialog),
                    ],
                    const SizedBox(height: 20),
                    _WalletCard(ws: ws, wallet: wallet, t: t),
                    if (kIsWeb && ws.userId != null) ...[
                      const SizedBox(height: 20),
                      _BridgeCard(t: t, onTap: () => BridgeSheet.show(context)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            // Right Column: Preferences, Arc Testnet details, About L1/Circle
            Expanded(
              flex: 5,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ApiKeysCard(),
                    const SizedBox(height: 20),
                    _Section(
                      title: 'Preferences',
                      icon: Icons.tune_rounded,
                      accent: t.brand,
                      t: t,
                      children: [
                        _ThemeModeSelector(
                          isDark: isDark,
                          t: t,
                          onChanged: appState.toggleThemeMode,
                        ),
                        _Row(
                          icon: Icons.hub_outlined,
                          title: 'AI Oracle Panel',
                          subtitle: appState.aiOracleEnabled
                              ? 'Shown on market pages'
                              : 'Off — show AI consensus on markets',
                          t: t,
                          trailing: Switch(
                            value: appState.aiOracleEnabled,
                            activeTrackColor: t.brand,
                            onChanged: (_) => appState.toggleAiOracle(),
                          ),
                        ),
                        _Row(
                          icon: Icons.motion_photos_paused_outlined,
                          title: 'Reduce motion',
                          subtitle: (appState.reduceMotionOverride ?? false)
                              ? 'Animations minimized'
                              : 'Full animations',
                          t: t,
                          trailing: Switch(
                            value: appState.reduceMotionOverride ?? false,
                            activeTrackColor: t.brand,
                            onChanged: (v) => appState.setReduceMotion(v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _FastBuySection(appState: appState, t: t),
                    const SizedBox(height: 20),
                    _Section(
                      title: 'Testnet Operations',
                      icon: Icons.science_outlined,
                      accent: PulsColors.amber,
                      t: t,
                      children: [
                        _Row(
                          icon: Icons.water_drop_outlined,
                          title: 'Get testnet USDC',
                          subtitle: 'faucet.circle.com → Arc Testnet',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://faucet.circle.com'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                        _Row(
                          icon: Icons.search_rounded,
                          title: 'Arcscan Explorer',
                          subtitle: 'testnet.arcscan.app',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://testnet.arcscan.app'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                        _Row(
                          icon: Icons.info_outline_rounded,
                          title: 'Factory contract',
                          subtitle:
                              '${factoryAddress.substring(0, 8)}...${factoryAddress.substring(factoryAddress.length - 4)}',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse(
                                'https://testnet.arcscan.app/address/$factoryAddress'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _Section(
                      title: 'Built on Arc + Circle',
                      icon: Icons.layers_rounded,
                      accent: PulsColors.brandMint,
                      t: t,
                      children: [
                        _Row(
                          icon: Icons.layers_rounded,
                          title: 'Built on Arc L1',
                          subtitle: 'USDC-native gas · L1 ecosystem',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://arc.network'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                        _Row(
                          icon: Icons.account_balance_rounded,
                          title: 'Powered by Circle SDKs',
                          subtitle: 'Non-custodial MPC wallets · USDC rails',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://circle.com'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                        _Row(
                          icon: Icons.show_chart_rounded,
                          title: 'Market data',
                          subtitle: 'Polymarket odds engine',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://polymarket.com'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                        _Row(
                          icon: Icons.shield_outlined,
                          title: 'Security & Audits',
                          subtitle: 'Smart contract security reports',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://docs.pulsmarket.tech/security'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                        _Row(
                          icon: Icons.info_outline_rounded,
                          title: 'About Puls',
                          subtitle: 'Manifesto & team',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://docs.pulsmarket.tech/about'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _Section(
                      title: 'Wallet & resources',
                      icon: Icons.account_balance_wallet_outlined,
                      accent: PulsColors.green,
                      t: t,
                      children: [
                        if (ws.userId != null) ...[
                          _Row(
                            icon: Icons.south_west_rounded,
                            title: 'Deposit USDC',
                            subtitle: 'Receive USDC to your Puls wallet on Arc',
                            t: t,
                            onTap: () => FundsSheet.show(context),
                            trailing: Icon(Icons.chevron_right_rounded,
                                size: 18, color: t.textSubtle),
                          ),
                          _Row(
                            icon: Icons.north_east_rounded,
                            title: 'Withdraw USDC',
                            subtitle: 'Send USDC to any Arc address',
                            t: t,
                            onTap: () =>
                                FundsSheet.show(context, withdraw: true),
                            trailing: Icon(Icons.chevron_right_rounded,
                                size: 18, color: t.textSubtle),
                          ),
                          if (kIsWeb)
                            _Row(
                              icon: Icons.swap_horiz_rounded,
                              title: 'Bridge USDC to Arc',
                              subtitle:
                                  'From Ethereum, Arbitrum or Avalanche via Circle CCTP',
                              t: t,
                              onTap: () => BridgeSheet.show(context),
                              trailing: Icon(Icons.chevron_right_rounded,
                                  size: 18, color: t.textSubtle),
                            ),
                          if (kIsWeb)
                            _Row(
                              icon: Icons.currency_exchange_rounded,
                              title: 'Swap USDC ↔ EURC',
                              subtitle:
                                  'Stablecoin swap on Arc, powered by Circle',
                              t: t,
                              onTap: () => SwapSheet.show(context),
                              trailing: Icon(Icons.chevron_right_rounded,
                                  size: 18, color: t.textSubtle),
                            ),
                        ],
                        _Row(
                          icon: Icons.menu_book_rounded,
                          title: 'Documentation',
                          subtitle: 'docs.pulsmarket.tech',
                          t: t,
                          onTap: () => launchUrl(
                            Uri.parse('https://docs.pulsmarket.tech'),
                            mode: LaunchMode.externalApplication,
                          ),
                          trailing: Icon(Icons.open_in_new_rounded,
                              size: 14, color: t.textSubtle),
                        ),
                        _Row(
                          icon: Icons.support_agent_rounded,
                          title: 'Support',
                          subtitle: 'Open a ticket — we reply within a day',
                          t: t,
                          onTap: () => Navigator.of(context).push(
                            pulsRoute(context,
                                builder: (_) => const SupportScreen()),
                          ),
                          trailing: Icon(Icons.chevron_right_rounded,
                              size: 18, color: t.textSubtle),
                        ),
                      ],
                    ),
                    if (ws.userId != null) ...[
                      const SizedBox(height: 20),
                      _myTradesSection(t),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
        children: [
          FadeInUp(
            delay: const Duration(milliseconds: 60),
            duration: const Duration(milliseconds: 350),
            child: _ProfileCard(
              t: t,
              supaUser: supaUser,
              ws: ws,
              displayName: _displayName,
              avatarUrl: _avatarUrl,
              onEditTap: _showEditProfileDialog,
            ),
          ),
          if (ws.userId != null && _needsNickname) ...[
            const SizedBox(height: 16),
            FadeInUp(
              delay: const Duration(milliseconds: 70),
              duration: const Duration(milliseconds: 350),
              child: _NicknameReminderCard(t: t, onTap: _showEditProfileDialog),
            ),
          ],
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 80),
            duration: const Duration(milliseconds: 350),
            child: _WalletCard(ws: ws, wallet: wallet, t: t),
          ),
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 92),
            duration: const Duration(milliseconds: 350),
            child: const ApiKeysCard(),
          ),
          if (kIsWeb && ws.userId != null) ...[
            const SizedBox(height: 16),
            FadeInUp(
              delay: const Duration(milliseconds: 95),
              duration: const Duration(milliseconds: 350),
              child: _BridgeCard(t: t, onTap: () => BridgeSheet.show(context)),
            ),
          ],
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 100),
            duration: const Duration(milliseconds: 350),
            child: _Section(
              title: 'Appearance',
              icon: Icons.tune_rounded,
              accent: t.brand,
              t: t,
              children: [
                _ThemeModeSelector(
                  isDark: isDark,
                  t: t,
                  onChanged: appState.toggleThemeMode,
                ),
                _Row(
                  icon: Icons.hub_outlined,
                  title: 'AI Oracle Panel',
                  subtitle: appState.aiOracleEnabled
                      ? 'Shown on market pages'
                      : 'Off — show AI consensus on markets',
                  t: t,
                  trailing: Switch(
                    value: appState.aiOracleEnabled,
                    activeTrackColor: t.brand,
                    onChanged: (_) => appState.toggleAiOracle(),
                  ),
                ),
                _Row(
                  icon: Icons.motion_photos_paused_outlined,
                  title: 'Reduce motion',
                  subtitle: (appState.reduceMotionOverride ?? false)
                      ? 'Animations minimized'
                      : 'Full animations',
                  t: t,
                  trailing: Switch(
                    value: appState.reduceMotionOverride ?? false,
                    activeTrackColor: t.brand,
                    onChanged: (v) => appState.setReduceMotion(v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 120),
            duration: const Duration(milliseconds: 350),
            child: _FastBuySection(appState: appState, t: t),
          ),
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 140),
            duration: const Duration(milliseconds: 350),
            child: _Section(
              title: 'Testnet',
              icon: Icons.science_outlined,
              accent: PulsColors.amber,
              t: t,
              children: [
                _Row(
                  icon: Icons.water_drop_outlined,
                  title: 'Get testnet USDC',
                  subtitle: 'faucet.circle.com',
                  t: t,
                  onTap: () => launchUrl(
                    Uri.parse('https://faucet.circle.com'),
                    mode: LaunchMode.externalApplication,
                  ),
                  trailing: Icon(Icons.open_in_new_rounded,
                      size: 14, color: t.textSubtle),
                ),
                _Row(
                  icon: Icons.search_rounded,
                  title: 'Arcscan Explorer',
                  subtitle: 'testnet.arcscan.app',
                  t: t,
                  onTap: () => launchUrl(
                    Uri.parse('https://testnet.arcscan.app'),
                    mode: LaunchMode.externalApplication,
                  ),
                  trailing: Icon(Icons.open_in_new_rounded,
                      size: 14, color: t.textSubtle),
                ),
                _Row(
                  icon: Icons.info_outline_rounded,
                  title: 'Factory contract',
                  subtitle:
                      '${factoryAddress.substring(0, 8)}...${factoryAddress.substring(factoryAddress.length - 4)}',
                  t: t,
                  onTap: () => launchUrl(
                    Uri.parse(
                        'https://testnet.arcscan.app/address/$factoryAddress'),
                    mode: LaunchMode.externalApplication,
                  ),
                  trailing: Icon(Icons.open_in_new_rounded,
                      size: 14, color: t.textSubtle),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 160),
            duration: const Duration(milliseconds: 350),
            child: _Section(
              title: 'Built on Arc + Circle',
              icon: Icons.layers_rounded,
              accent: PulsColors.brandMint,
              t: t,
              children: [
                _Row(
                  icon: Icons.layers_rounded,
                  title: 'Built on Arc',
                  subtitle: 'USDC-native gas · L1 ecosystem',
                  t: t,
                  onTap: () => launchUrl(
                    Uri.parse('https://arc.network'),
                    mode: LaunchMode.externalApplication,
                  ),
                  trailing: Icon(Icons.open_in_new_rounded,
                      size: 14, color: t.textSubtle),
                ),
                _Row(
                  icon: Icons.account_balance_rounded,
                  title: 'Powered by Circle',
                  subtitle: 'MPC wallets · USDC payments',
                  t: t,
                  onTap: () => launchUrl(
                    Uri.parse('https://circle.com'),
                    mode: LaunchMode.externalApplication,
                  ),
                  trailing: Icon(Icons.open_in_new_rounded,
                      size: 14, color: t.textSubtle),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 170),
            duration: const Duration(milliseconds: 350),
            child: _Section(
              title: 'Wallet & resources',
              icon: Icons.account_balance_wallet_outlined,
              accent: PulsColors.green,
              t: t,
              children: [
                if (ws.userId != null) ...[
                  _Row(
                    icon: Icons.south_west_rounded,
                    title: 'Deposit USDC',
                    subtitle: 'Receive USDC to your Puls wallet on Arc',
                    t: t,
                    onTap: () => FundsSheet.show(context),
                    trailing: Icon(Icons.chevron_right_rounded,
                        size: 18, color: t.textSubtle),
                  ),
                  _Row(
                    icon: Icons.north_east_rounded,
                    title: 'Withdraw USDC',
                    subtitle: 'Send USDC to any Arc address',
                    t: t,
                    onTap: () => FundsSheet.show(context, withdraw: true),
                    trailing: Icon(Icons.chevron_right_rounded,
                        size: 18, color: t.textSubtle),
                  ),
                  if (kIsWeb)
                    _Row(
                      icon: Icons.swap_horiz_rounded,
                      title: 'Bridge USDC to Arc',
                      subtitle:
                          'From Ethereum, Arbitrum or Avalanche via Circle CCTP',
                      t: t,
                      onTap: () => BridgeSheet.show(context),
                      trailing: Icon(Icons.chevron_right_rounded,
                          size: 18, color: t.textSubtle),
                    ),
                  if (kIsWeb)
                    _Row(
                      icon: Icons.currency_exchange_rounded,
                      title: 'Swap USDC ↔ EURC',
                      subtitle: 'Stablecoin swap on Arc, powered by Circle',
                      t: t,
                      onTap: () => SwapSheet.show(context),
                      trailing: Icon(Icons.chevron_right_rounded,
                          size: 18, color: t.textSubtle),
                    ),
                ],
                _Row(
                  icon: Icons.menu_book_rounded,
                  title: 'Documentation',
                  subtitle: 'docs.pulsmarket.tech',
                  t: t,
                  onTap: () => launchUrl(
                    Uri.parse('https://docs.pulsmarket.tech'),
                    mode: LaunchMode.externalApplication,
                  ),
                  trailing: Icon(Icons.open_in_new_rounded,
                      size: 14, color: t.textSubtle),
                ),
                _Row(
                  icon: Icons.support_agent_rounded,
                  title: 'Support',
                  subtitle: 'Open a ticket — we reply within a day',
                  t: t,
                  onTap: () => Navigator.of(context).push(
                    pulsRoute(context, builder: (_) => const SupportScreen()),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded,
                      size: 18, color: t.textSubtle),
                ),
              ],
            ),
          ),
          if (ws.userId != null) ...[
            const SizedBox(height: 16),
            FadeInUp(
              delay: const Duration(milliseconds: 190),
              duration: const Duration(milliseconds: 350),
              child: _myTradesSection(t),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(left: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: t.brandSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset('assets/logo.png', fit: BoxFit.cover),
              ),
              const SizedBox(width: 10),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Puls',
                      style: TextStyle(
                          fontFamily: PulsColors.fontDisplay,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                          letterSpacing: -0.3)),
                  AnimatedGradientText('Profile',
                      style: TextStyle(
                          fontFamily: PulsColors.fontDisplay,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3)),
                ],
              ),
            ],
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          Semantics(
            label: 'Open inbox',
            button: true,
            child: Tactile(
              onTap: () => Navigator.push(context,
                  pulsRoute(context, builder: (_) => const InboxScreen())),
              child: Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child: Icon(Icons.mail_outline_rounded,
                    size: 17, color: t.textSubtle),
              ),
            ),
          ),
          const HelpAction(tab: PulsTab.profile),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: t.brand,
          onRefresh: wallet.refreshBalance,
          child: isDesktop ? WebLayout(maxWidth: 1200, child: body) : body,
        ),
      ),
    );
  }
}

// ── Glassmorphic card container ───────────────────────────────────────────────
class GlassCard extends StatefulWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.border,
    this.gradient,
    this.onTap,
    this.radius = 16,
    this.blur = 0,
    this.fillAlpha,
    this.borderAlpha,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BoxBorder? border;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final double radius;
  final double blur;
  final double? fillAlpha;
  final double? borderAlpha;

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final defaultBorder = Border.all(
      color: _isHovered ? t.borderStrong : t.border,
      width: 1.0,
    );

    Widget container = AnimatedContainer(
      duration: context.motionDuration(const Duration(milliseconds: 200)),
      curve: Curves.easeInOut,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(widget.radius),
        border: widget.border ?? defaultBorder,
        gradient: widget.gradient,
      ),
      child: widget.child,
    );

    if (widget.onTap != null) {
      // Outer MouseRegion drives the hover decoration (border/glow); Tactile
      // adds the press-scale feedback + click cursor so the card feels
      // responsive on tap and pointer-aware on desktop.
      return MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: Tactile(
          onTap: widget.onTap!,
          child: container,
        ),
      );
    }
    return container;
  }
}

// ── Nickname reminder ────────────────────────────────────────────────────────
/// Shown in the profile when the signed-in user hasn't set a display name yet,
/// nudging them to pick one (tapping opens the Edit Profile dialog).
class _NicknameReminderCard extends StatelessWidget {
  const _NicknameReminderCard({required this.t, required this.onTap});

  final PulsThemeColors t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: t.brand.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: t.brand.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: t.brand,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.badge_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Set your nickname',
                      style: TextStyle(
                          color: t.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Pick a display name so you stand out on the leaderboard.',
                      style: TextStyle(
                          color: t.textSubtle, fontSize: 12, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: t.brand,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Set',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Profile details ──────────────────────────────────────────────────────────
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.t,
    this.supaUser,
    required this.ws,
    this.displayName,
    this.avatarUrl,
    this.onEditTap,
  });
  final PulsThemeColors t;
  final dynamic supaUser;
  final WalletState ws;
  final String? displayName;
  final String? avatarUrl;
  final VoidCallback? onEditTap;

  @override
  Widget build(BuildContext context) {
    final hasWallet = ws.userId != null;
    final defaultName = (ws.userId ==
            'supabase_231e1ae9-9f9f-47bb-a6f7-2e406ba29b10')
        ? 'Dr RDM'
        : (ws.isExternalWallet
            ? (ws.walletAddress != null && ws.walletAddress!.length > 10
                ? '${ws.walletAddress!.substring(0, 6)}...${ws.walletAddress!.substring(ws.walletAddress!.length - 4)}'
                : ws.walletAddress ?? 'Puls Trader')
            : (supaUser?.userMetadata?['full_name'] ??
                    supaUser?.userMetadata?['name'] ??
                    (ws.userId != null ? 'Puls Trader' : 'Guest Trader'))
                as String);

    final name = displayName ?? defaultName;
    final email = ws.isExternalWallet
        ? 'Connected via browser wallet'
        : (supaUser?.email ??
            (ws.userId != null ? 'Google Account' : 'Guest session')) as String;

    final avatar =
        avatarUrl ?? supaUser?.userMetadata?['avatar_url'] as String?;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          // Avatar with a quiet brand ring — calmer than the old triple-stop
          // gradient frame and consistent with the feed's logo tile.
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: t.brandSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.brand.withValues(alpha: 0.25)),
            ),
            child: PulsAvatar(
              url: avatar,
              name: name,
              size: 56,
              radius: 12,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5)),
                const SizedBox(height: 4),
                Text(email,
                    style: TextStyle(
                        color: t.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              hasWallet
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: t.yesBg,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: t.yes.withValues(alpha: 0.2)),
                      ),
                      child: Text(
                          ws.isExternalWallet
                              ? 'Wallet connected'
                              : 'Account connected',
                          style: TextStyle(
                              color: t.yes,
                              fontSize: 10,
                              fontWeight: FontWeight.w800)),
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: t.brandSubtle,
                        borderRadius: BorderRadius.circular(6),
                        border:
                            Border.all(color: t.brand.withValues(alpha: 0.2)),
                      ),
                      child: Text('GUEST MODE',
                          style: TextStyle(
                              color: t.brand,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5)),
                    ),
              if (hasWallet && onEditTap != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: onEditTap,
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(Icons.edit_rounded, size: 12, color: t.brand),
                  label: Text('Edit',
                      style: TextStyle(
                          color: t.brand,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ── Settings Sections ────────────────────────────────────────────────────────
/// A titled settings group.
///
/// [accent] tints the header rail and icon. Six sections all wearing the same
/// brand pink tick made the page one long undifferentiated stack; a per-group
/// hue plus [icon] lets you find "Testnet Operations" without reading it.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.t,
    required this.children,
    this.icon,
    this.accent,
  });
  final String title;
  final PulsThemeColors t;
  final List<Widget> children;
  final IconData? icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final a = accent ?? t.brand;
    // Children are statically known, so a shrink-wrapped ListView here only
    // buys scroll machinery this never uses. Interleave the dividers directly.
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Divider(color: t.border.withValues(alpha: 0.5), height: 1));
      }
      rows.add(children[i]);
    }

    return GlassCard(
      radius: 16,
      blur: context.reduceMotion ? 0 : 12,
      fillAlpha: context.isDark ? 0.055 : 0.72,
      borderAlpha: context.isDark ? 0.16 : 0.42,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 12,
                decoration: BoxDecoration(
                  color: a,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              if (icon != null) ...[
                Icon(icon, size: 12, color: a),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textSubtle,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...rows,
        ],
      ),
    );
  }
}

class _ThemeModeSelector extends StatelessWidget {
  const _ThemeModeSelector({
    required this.isDark,
    required this.t,
    required this.onChanged,
  });

  final bool isDark;
  final PulsThemeColors t;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final duration = context.motionDuration(const Duration(milliseconds: 420));
    return Semantics(
      container: true,
      label: 'Color theme',
      value: isDark ? 'Dark' : 'Light',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Theme',
                style: TextStyle(
                    color: t.text, fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text('Choose the atmosphere that fits your desk.',
                style: TextStyle(color: t.textMuted, fontSize: 12)),
            const SizedBox(height: 12),
            Container(
              height: 64,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: t.border),
              ),
              // stretch is the crucial bit: without it the Row shrink-wraps
              // to the icon+label height (~20px), leaving the Light/Dark
              // buttons as tiny strips floating in the tray instead of full
              // cells. stretch forces each segment to fill the whole cell
              // (64 − 8 padding − 2 border = 54px).
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _ThemeSegment(
                      label: 'Light',
                      icon: Icons.light_mode_rounded,
                      selected: !isDark,
                      t: t,
                      duration: duration,
                      onTap: isDark ? onChanged : null,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _ThemeSegment(
                      label: 'Dark',
                      icon: Icons.dark_mode_rounded,
                      selected: isDark,
                      t: t,
                      duration: duration,
                      onTap: isDark ? null : onChanged,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeSegment extends StatefulWidget {
  const _ThemeSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.t,
    required this.duration,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final PulsThemeColors t;
  final Duration duration;
  final VoidCallback? onTap;

  @override
  State<_ThemeSegment> createState() => _ThemeSegmentState();
}

class _ThemeSegmentState extends State<_ThemeSegment> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final selected = widget.selected;
    final hovered = _hovered;
    // Rest state uses surfaceRaised (distinct from the surface tray) so the
    // button is visible in BOTH themes — the old t.surface fill was white on
    // white (light) / navy on navy (dark), i.e. invisible. Hover adds a brand
    // tint + border + icon/text colour shift so the whole cell clearly reacts.
    final fill = selected
        ? null
        : hovered
            ? t.brand.withValues(alpha: 0.10)
            : t.surfaceRaised;
    final borderColor = selected
        ? t.brand.withValues(alpha: 0.5)
        : hovered
            ? t.brand.withValues(alpha: 0.45)
            : t.border;
    final fg = selected
        ? Colors.white
        : hovered
            ? t.text
            : t.textMuted;
    final iconFg = selected
        ? Colors.white
        : hovered
            ? t.brand
            : t.textMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: '${widget.label} theme',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            canRequestFocus: true,
            borderRadius: BorderRadius.circular(11),
            child: AnimatedContainer(
              duration: widget.duration,
              curve: PulsCurves.easeOutMagical,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: selected ? PulsColors.pulseGradient : null,
                color: fill,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: borderColor, width: 1.2),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: t.brand.withValues(alpha: 0.25),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        )
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(widget.icon, size: 20, color: iconFg),
                  const SizedBox(width: 8),
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.t,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final PulsThemeColors t;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: _hovered
                ? t.surface.withValues(alpha: 0.3)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _hovered ? t.brandSubtle : t.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _hovered ? t.brand.withValues(alpha: 0.3) : t.border,
                  ),
                ),
                child: Icon(
                  widget.icon,
                  color: _hovered ? t.brand : t.textMuted,
                  size: 18,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        color: t.text,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        color: t.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              widget.trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    color: widget.onTap != null
                        ? t.textSubtle
                        : Colors.transparent,
                    size: 18,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Wallet card ──────────────────────────────────────────────────────────────
/// Prominent, tappable "Bridge USDC to Arc" card for the profile.
class _BridgeCard extends StatelessWidget {
  const _BridgeCard({required this.t, required this.onTap});
  final PulsThemeColors t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              t.brand.withValues(alpha: 0.16),
              t.brand.withValues(alpha: 0.04)
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.brand.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: t.brand.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.swap_horiz_rounded, color: t.brand, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bridge USDC to Arc',
                      style: TextStyle(
                          color: t.text,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('From Ethereum, Arbitrum or Avalanche · Circle CCTP',
                      style: TextStyle(color: t.textMuted, fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: t.textSubtle, size: 20),
          ],
        ),
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.ws,
    required this.wallet,
    required this.t,
  });

  final WalletState ws;
  final WalletService wallet;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    if (ws.userId == null) {
      return GlassCard(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // A guest can browse first and choose a connection method when
            // ready to trade. Keep the two paths distinct and explicit.
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [t.brand, PulsColors.brandMint],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Center(
                      child: Icon(Icons.bolt_rounded,
                          color: Colors.white, size: 24)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Connect to trade',
                          style: TextStyle(
                              color: t.text,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5)),
                      const SizedBox(height: 4),
                      Text('Choose how you want to connect',
                          style: TextStyle(
                              color: t.textMuted,
                              fontSize: 14,
                              fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _ConnectionOption(
              icon: Icons.mail_outline_rounded,
              title: 'Create an account with Google',
              subtitle: 'Puls sets up an Arc wallet for your account.',
              t: t,
            ),
            if (kIsWeb) ...[
              const SizedBox(height: 12),
              _ConnectionOption(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Use an existing wallet',
                subtitle: 'Connect a browser wallet such as MetaMask.',
                t: t,
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: ws.isLoading ? null : wallet.signInWithGoogle,
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.brand,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                child: ws.isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.login_rounded, size: 20),
                          SizedBox(width: 10),
                          Text('Continue with Google',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16)),
                        ],
                      ),
              ),
            ),
            if (kIsWeb) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: ws.isLoading
                      ? null
                      : () async {
                          try {
                            await wallet.signInWithExternalWallet();
                          } catch (e) {
                            if (context.mounted) {
                              PulsSnack.error(context, 'Connection failed: $e');
                            }
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.text,
                    side: BorderSide(color: t.border, width: 1.5),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: ws.isLoading
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.5, color: t.brand))
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.account_balance_wallet_outlined,
                                size: 20, color: t.text),
                            const SizedBox(width: 10),
                            Text('Connect existing wallet',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    color: t.text)),
                          ],
                        ),
                ),
              ),
            ],
            if (ws.error != null) ...[
              const SizedBox(height: 14),
              Text(ws.error!,
                  style: TextStyle(
                      color: t.no, fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [t.brand, PulsColors.brandMint],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Center(
                  child: Icon(Icons.account_balance_wallet_rounded,
                      color: Colors.white, size: 20),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ws.isExternalWallet ? 'Connected wallet' : 'Puls wallet',
                      style: TextStyle(
                          color: t.text,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          letterSpacing: -0.3),
                    ),
                    if (ws.walletAddress != null &&
                        ws.walletAddress!.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(
                              ClipboardData(text: ws.walletAddress!));
                          PulsSnack.show(context, 'Address copied to clipboard',
                              duration: const Duration(seconds: 2));
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${ws.walletAddress!.substring(0, 6)}...${ws.walletAddress!.substring(ws.walletAddress!.length - 4)}',
                              style: TextStyle(
                                  color: t.textMuted,
                                  fontSize: 12,
                                  decoration: TextDecoration.underline,
                                  fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.copy_rounded,
                                size: 12, color: t.textSubtle),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: t.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: t.border),
                ),
                child: IconButton(
                  onPressed: ws.isLoading ? null : wallet.refreshBalance,
                  icon: ws.isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.refresh_rounded,
                          color: t.textMuted, size: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('USDC Balance',
                      style: TextStyle(
                          color: t.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '\$${double.tryParse(ws.usdcBalance)?.toStringAsFixed(2) ?? ws.usdcBalance}',
                        style: TextStyle(
                            color: t.text,
                            fontWeight: FontWeight.w900,
                            fontSize: 32,
                            letterSpacing: -1.0),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'USDC',
                        style: TextStyle(
                            color: t.textMuted,
                            fontWeight: FontWeight.bold,
                            fontSize: 14),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: t.yesBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: t.yes.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(radius: 3, backgroundColor: t.yes),
                    const SizedBox(width: 6),
                    Text(
                      'Arc L1 Testnet',
                      style: TextStyle(
                          color: t.yes,
                          fontSize: 10,
                          fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (ws.walletAddress != null && ws.walletAddress!.isNotEmpty) ...[
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: ws.walletAddress!));
                PulsSnack.show(context, 'Address copied to clipboard',
                    duration: const Duration(seconds: 2));
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: t.surface.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.border.withValues(alpha: 0.8)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        ws.walletAddress!,
                        style: TextStyle(
                            color: t.textMuted,
                            fontSize: 12,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.copy_rounded, size: 14, color: t.brand),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if ((double.tryParse(ws.usdcBalance) ?? 0) == 0)
            GestureDetector(
              onTap: () => launchUrl(Uri.parse('https://faucet.circle.com'),
                  mode: LaunchMode.externalApplication),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PulsColors.amberLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: PulsColors.amber.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.water_drop_rounded,
                        size: 18, color: PulsColors.amber),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: const TextSpan(
                          style: TextStyle(
                              color: PulsColors.amber,
                              fontSize: 12,
                              height: 1.4),
                          children: [
                            TextSpan(
                                text:
                                    'Wallet empty. Get free gas + testnet USDC from ',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                            TextSpan(
                              text: 'faucet.circle.com',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  decoration: TextDecoration.underline,
                                  color: Colors.amber),
                            ),
                            TextSpan(text: ' →'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: t.surface.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 16, color: t.textSubtle),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Top up gas / USDC anytime at faucet.circle.com (select Arc Testnet network)',
                      style: TextStyle(
                          color: t.textSubtle,
                          fontSize: 11,
                          height: 1.4,
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _showWalletInfo(context, ws, wallet, t),
                icon: Icon(Icons.analytics_outlined, size: 14, color: t.brand),
                label: Text('Diagnostic Info',
                    style: TextStyle(
                        color: t.brand,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  backgroundColor: t.brandSubtle,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: wallet.signOut,
                icon: Icon(Icons.logout_rounded, size: 14, color: t.no),
                label: Text('Disconnect',
                    style: TextStyle(
                        color: t.no,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  backgroundColor: t.noBg,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showWalletInfo(BuildContext context, WalletState ws,
      WalletService wallet, PulsThemeColors t) {
    PulsSheet.show(
      context,
      builder: (_) => PulsSheetSurface(
        raised: true,
        scrollable: true,
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Technical Details',
                style: TextStyle(
                    color: t.text, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            _InfoRow('Target Network', 'Arc L1', t),
            _InfoRow('Chain ID', '5042002', t),
            _InfoRow('Gas Fee Asset', 'USDC (Native gas)', t),
            _InfoRow(
                'Provider type',
                ws.isExternalWallet
                    ? 'External Web3 Wallet (MetaMask)'
                    : 'Circle Programmable Wallet (MPC)',
                t),
            if (ws.walletAddress != null) ...[
              const SizedBox(height: 12),
              Text('Full Wallet Hex Address',
                  style: TextStyle(color: t.textMuted, fontSize: 12)),
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: ws.walletAddress!));
                  final snack = PulsSnack.of(context);
                  Navigator.pop(context);
                  snack.show('Address copied!');
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: t.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(ws.walletAddress!,
                            style: TextStyle(
                                color: t.text,
                                fontSize: 12,
                                fontFamily: 'monospace')),
                      ),
                      Icon(Icons.copy_rounded, size: 16, color: t.brand),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.brand,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: const Text('Done',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, this.t);
  final String label;
  final String value;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: t.textMuted, fontSize: 13)),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  color: t.text, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}

class _ConnectionOption extends StatelessWidget {
  const _ConnectionOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.t,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: t.brandSubtle,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: t.brand),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      color: t.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(subtitle,
                  style:
                      TextStyle(color: t.textMuted, fontSize: 12, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Fast buy console ──────────────────────────────────────────────────────────
class _FastBuySection extends StatelessWidget {
  const _FastBuySection({required this.appState, required this.t});
  final PulsAppState appState;
  final PulsThemeColors t;

  static const _amounts = [0.5, 1.0, 2.0, 5.0, 10.0];

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      border: Border.all(
        color: appState.fastBuyEnabled
            ? t.brand.withValues(alpha: 0.5)
            : t.border.withValues(alpha: 0.4),
        width: appState.fastBuyEnabled ? 1.5 : 1.0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: appState.fastBuyEnabled ? t.brand : t.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                  boxShadow: appState.fastBuyEnabled
                      ? [
                          BoxShadow(
                            color: t.brand.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          )
                        ]
                      : null,
                ),
                child: Icon(
                  Icons.bolt_rounded,
                  color: appState.fastBuyEnabled ? Colors.white : t.textMuted,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fast Buy Console',
                        style: TextStyle(
                            color: t.text,
                            fontSize: 14,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(
                      appState.fastBuyEnabled
                          ? 'Swipe to trade instantly · \$${appState.fastBuyAmount.toStringAsFixed(appState.fastBuyAmount % 1 == 0 ? 0 : 1)} USDC'
                          : 'Skip confirmations & trade with swipe actions',
                      style: TextStyle(
                          color: t.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              Switch(
                value: appState.fastBuyEnabled,
                activeTrackColor: t.brand,
                onChanged: (_) => appState.toggleFastBuy(),
              ),
            ],
          ),
          if (appState.fastBuyEnabled) ...[
            const SizedBox(height: 18),
            Text('Auto-buy Amount limit',
                style: TextStyle(
                    color: t.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5)),
            const SizedBox(height: 10),
            Row(
              children: _amounts.map((amt) {
                final selected = appState.fastBuyAmount == amt;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () => appState.setFastBuyAmount(amt),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? t.brand : t.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? t.brand : t.border,
                        ),
                        boxShadow: selected
                            ? [
                                BoxShadow(
                                  color: t.brand.withValues(alpha: 0.2),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                )
                              ]
                            : null,
                      ),
                      child: Text(
                        '\$${amt.toStringAsFixed(amt % 1 == 0 ? 0 : 1)}',
                        style: TextStyle(
                          color: selected ? Colors.white : t.textMuted,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.brandSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: t.brand.withValues(alpha: 0.15)),
              ),
              child: Row(
                children: [
                  Icon(Icons.swipe_rounded, color: t.brand, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Swipe Right = Buy YES · Swipe Left = Buy NO (Instantly executes)',
                      style: TextStyle(
                          color: t.brand,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
