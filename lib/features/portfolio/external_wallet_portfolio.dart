import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/arc_network.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/puls_snack.dart';
import '../../data/pari/pari_api_client.dart';
import '../market/pari/pari_markets_screen.dart';
import '../wallet/wallet_service.dart';

/// A browser wallet has no Circle account. Its positions are read by wallet
/// address from the selected factory, keeping market IDs scoped to a chain.
class ExternalWalletPortfolio extends StatefulWidget {
  const ExternalWalletPortfolio({super.key, required this.wallet});
  final WalletService wallet;

  @override
  State<ExternalWalletPortfolio> createState() =>
      _ExternalWalletPortfolioState();
}

class _ExternalWalletPortfolioState extends State<ExternalWalletPortfolio> {
  late final PariApiClient _api =
      PariApiClient(config: ArcNetworkController.instance.config);
  final List<({PariMarket market, PariPreview preview})> _positions = [];
  String? _error;
  bool _loading = true;
  int _offset = 0;
  int _total = 0;
  int _request = 0;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ModalRoute.of(context)?.isCurrent != false) _load();
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _api.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    final address = widget.wallet.state.walletAddress;
    if (address == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Validate the chain and factory before reading any numeric market IDs.
      await _api.session();
      final page =
          await _api.listMarkets(limit: 100, offset: more ? _offset : 0);
      final positions = <({PariMarket market, PariPreview preview})>[];
      for (var start = 0; start < page.items.length; start += 6) {
        final batch = page.items.skip(start).take(6);
        final previews = await Future.wait(batch.map((market) async => (
              market: market,
              preview: await _api.preview(market.id, user: address)
            )));
        for (final item in previews) {
          final yes = double.tryParse(item.preview.stakeYes ?? '0') ?? 0;
          final no = double.tryParse(item.preview.stakeNo ?? '0') ?? 0;
          if (yes > 0 ||
              no > 0 ||
              item.preview.canClaim ||
              item.preview.claimed == true) {
            positions.add(item);
          }
        }
      }
      if (!mounted ||
          request != _request ||
          widget.wallet.state.walletAddress != address) return;
      setState(() {
        if (!more) _positions.clear();
        _positions.addAll(positions);
        _offset = (more ? _offset : 0) + 100;
        _total = page.total;
        _loading = false;
      });
    } catch (error) {
      if (mounted && request == _request) {
        setState(() {
          _error =
              'Positions could not be loaded for ${_api.config.networkLabel}. Try refreshing.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _openMarket([String? id]) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PariMarketsScreen(initialMarketId: id)));
    if (!mounted) return;
    widget.wallet.refreshBalance();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final state = widget.wallet.state;
    final address = state.walletAddress ?? '';
    final short = address.length > 12
        ? '${address.substring(0, 6)}…${address.substring(address.length - 4)}'
        : address;
    return RefreshIndicator(
      onRefresh: () async {
        await widget.wallet.refreshBalance();
        await _load();
      },
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.border),
                borderRadius: BorderRadius.circular(20)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(_api.config.networkLabel,
                        style: TextStyle(
                            color: t.brand, fontWeight: FontWeight.w700))),
                TextButton(
                    onPressed: state.isLoading ? null : widget.wallet.signOut,
                    child: const Text('Disconnect')),
              ]),
              const SizedBox(height: 14),
              Text('${state.usdcBalance} USDC',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      fontFeatures: PulsColors.tabularFigures)),
              const SizedBox(height: 8),
              Text(
                  _api.config.isTestnet
                      ? 'Test USDC · no real funds'
                      : 'Mainnet USDC · real funds',
                  style: TextStyle(color: t.textMuted)),
              const SizedBox(height: 16),
              Wrap(spacing: 12, runSpacing: 8, children: [
                OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: address));
                      PulsSnack.show(context, 'Wallet address copied');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(short)),
                TextButton.icon(
                    onPressed: () => launchUrl(
                        Uri.parse(
                            '${_api.config.explorerUrl}/address/$address'),
                        mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('View wallet')),
              ]),
              if (state.error != null) ...[
                const SizedBox(height: 12),
                Text(state.error!, style: TextStyle(color: t.no)),
                TextButton(
                    onPressed: state.isLoading
                        ? null
                        : widget.wallet.signInWithExternalWallet,
                    child: Text('Connect to ${_api.config.networkLabel}')),
              ],
            ])),
        const SizedBox(height: 24),
        Row(children: [
          Expanded(
              child: Text('Wallet positions',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w700))),
          TextButton(
              onPressed: () => _openMarket(),
              child: const Text('Browse markets')),
          IconButton(
              tooltip: 'Refresh positions',
              onPressed: _loading ? null : () => _load(),
              icon: const Icon(Icons.refresh_rounded)),
        ]),
        const SizedBox(height: 8),
        if (_loading)
          LinearProgressIndicator(
              color: t.brand, backgroundColor: t.surfaceRaised),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(_error!, style: TextStyle(color: t.no))),
        if (!_loading && _error == null && _positions.isEmpty)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                  'No positions on ${_api.config.networkLabel} in these markets.',
                  style: TextStyle(color: t.textMuted))),
        for (final item in _positions)
          Card(
              color: t.surface,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                  side: BorderSide(color: t.border),
                  borderRadius: BorderRadius.circular(14)),
              child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: Text(item.market.question,
                      style: TextStyle(
                          color: t.text, fontWeight: FontWeight.w600)),
                  subtitle: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                          'YES ${item.preview.stakeYes ?? '—'} USDC · NO ${item.preview.stakeNo ?? '—'} USDC\n${item.preview.claimed == true ? 'Payout claimed' : item.preview.canClaim ? 'Claimable ${item.preview.onChain} USDC' : item.market.resolved ? 'Resolved' : 'Open position'}',
                          style: TextStyle(
                              color:
                                  item.preview.canClaim ? t.yes : t.textMuted,
                              height: 1.7))),
                  trailing: Icon(Icons.arrow_forward_rounded,
                      color: t.textMuted, size: 18),
                  onTap: () => _openMarket(item.market.id))),
        if (_offset < _total)
          OutlinedButton(
              onPressed: _loading ? null : () => _load(more: true),
              child: const Text('Load more markets')),
      ]),
    );
  }
}
