import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/network/arc_network.dart';
import '../../../core/widgets/arc_network_selector.dart';
import '../../../core/utils/kv_store.dart';
import '../../../data/pari/pari_api_client.dart';
import '../../wallet/pari_wallet_bridge.dart' as wallet;
import '../../../core/widgets/skeleton.dart';
import '../../wallet/web3_wallet_bridge.dart' as browser_wallet;
import '../../shell/shell_nav.dart';
import 'pari_market_widgets.dart';

const pariPayoutWarning =
    'Payouts change as the pool grows. Your final payout is fixed at resolution '
    'and depends on the total staked on each side.';
const pariOneSidedLabel = 'One-sided pool · 1:1 refund';
const pariOneSidedExplanation =
    'No bets on the other side yet. If the pool stays one-sided, every stake '
    'is refunded at resolution, with no fee.';

/// Display formatting only. Odds and pool math always come from the pari API.
String pariDecimal(String value, {int digits = 2}) {
  final parts = value.split('.');
  final whole = parts.first.isEmpty ? '0' : parts.first;
  final fraction = parts.length > 1 ? parts[1] : '';
  return '$whole.${fraction.padRight(digits, '0').substring(0, digits)}';
}

/// Keep every supplied micro-USDC digit while showing at least two decimals.
String pariAmount(String value) {
  final parts = value.split('.');
  final fraction = (parts.length > 1 ? parts[1] : '')
      .replaceFirst(RegExp(r'0+$'), '')
      .padRight(2, '0');
  return '${parts.first}.$fraction';
}

bool _positive(String value) =>
    RegExp(r'^[0-9]+(?:\.[0-9]+)?$').hasMatch(value) &&
    value.replaceAll('.', '').replaceAll('0', '').isNotEmpty;

/// Compare API odds as decimals; pool and commission formulas stay on chain.
BigInt _decimalUnits(String value, int places) {
  final parts = value.split('.');
  final fraction = parts.length > 1 ? parts[1] : '';
  return BigInt.parse(
      '${parts[0]}${fraction.padRight(places, '0').substring(0, places)}');
}

bool pariOddsDropped(String before, String after) {
  final places = [before, after]
      .map((value) => value.contains('.') ? value.split('.')[1].length : 0)
      .reduce((a, b) => a > b ? a : b);
  return _decimalUnits(after, places) * BigInt.from(100) <
      _decimalUnits(before, places) * BigInt.from(95);
}

/// Multiply stake by the supplied contract quote, rounding down to micro-USDC.
/// This is a conditional display estimate, never a reconstructed pool multiplier.
String? pariCurrentPayout(String amount, String multiplier, bool oneSided) {
  try {
    final stake = BigInt.parse(pariUsdcUnits(amount));
    final places =
        multiplier.contains('.') ? multiplier.split('.')[1].length : 0;
    final micro = oneSided
        ? stake
        : stake *
            _decimalUnits(multiplier, places) ~/
            BigInt.from(10).pow(places);
    final padded = micro.toString().padLeft(7, '0');
    return '${padded.substring(0, padded.length - 6)}.${padded.substring(padded.length - 6)}';
  } on FormatException {
    return null;
  }
}

class PariBetPreview extends StatelessWidget {
  const PariBetPreview(
      {super.key,
      required this.amount,
      required this.multiplier,
      required this.oneSided});
  final String amount, multiplier;
  final bool oneSided;
  @override
  Widget build(BuildContext context) {
    final payout = pariCurrentPayout(amount, multiplier, oneSided);
    final t = context.puls;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!oneSided)
        Text('Current multiplier ×${pariDecimal(multiplier)}',
            key: const ValueKey('pari-current-multiplier'),
            style: TextStyle(color: t.textMuted, fontSize: 12)),
      if (payout != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Estimated payout ${pariAmount(payout)} USDC',
                key: const ValueKey('pari-current-payout'),
                style: TextStyle(
                    color: t.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    fontFeatures: PulsColors.tabularFigures))),
      if (payout != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                'At the current pool. Final payout is fixed at resolution.',
                style:
                    TextStyle(color: t.textMuted, fontSize: 11, height: 1.5))),
    ]);
  }
}

class PariMarketsScreen extends StatefulWidget {
  const PariMarketsScreen(
      {super.key,
      this.initialMarketId,
      this.initialMarketQuestion,
      this.initialIsYes,
      this.api});
  final String? initialMarketId;
  final String? initialMarketQuestion;
  final bool? initialIsYes;
  final PariApiClient? api;

  @override
  State<PariMarketsScreen> createState() => _PariMarketsScreenState();
}

class _PariMarketsScreenState extends State<PariMarketsScreen> {
  late PariApiClient _api;
  int _networkRevision = 0;
  final _searchController = TextEditingController();
  PariSession? _session;
  List<PariMarket> _markets = [];
  PariMarket? _selected;
  String? _intentMarketId;
  bool _initialIntentResolved = false;
  String? _address;
  String? _error;
  String _query = '';
  bool _loading = true;
  bool _connecting = false;
  Timer? _poll;
  DateTime? _lastDataAt;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _api = widget.api ??
        PariApiClient(config: ArcNetworkController.instance.config);
    if (widget.api == null) {
      ArcNetworkController.instance.addListener(_onNetworkChanged);
    }
    _query = widget.initialMarketQuestion ?? '';
    _searchController.text = _query;
    _address = browser_wallet.getBrowserWalletAddress();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (ModalRoute.of(context)?.isCurrent != false) _load(silent: true);
    });
  }

  void _onNetworkChanged() {
    _networkRevision++;
    _api.dispose();
    _api = PariApiClient(config: ArcNetworkController.instance.config);
    setState(() {
      _session = null;
      _markets = [];
      _selected = null;
      _intentMarketId = null;
      _query = '';
      _searchController.clear();
      _initialIntentResolved = true;
      _address = null;
      _error = null;
      _loading = true;
      _connecting = false;
      _lastDataAt = null;
      _refreshing = false;
    });
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    final revision = _networkRevision;
    final api = _api;
    final selectionAtStart = _selected?.id;
    if (!silent && mounted) setState(() => _loading = true);
    Object? sessionFailure;
    Object? marketsFailure;
    try {
      final session = await _tryLoad<PariSession>(
          api.session, (error) => sessionFailure = error);
      if (!mounted || revision != _networkRevision) return;
      final page = await _tryLoad<PariMarketPage>(
          () => api.listMarkets(limit: 100), (error) => marketsFailure = error);
      if (!mounted || revision != _networkRevision) return;
      final initialMarketId =
          _networkRevision == 0 ? widget.initialMarketId : null;
      final initialQuestion =
          _networkRevision == 0 ? widget.initialMarketQuestion : null;
      final question = _normalizeQuestion(initialQuestion ?? '');
      final seekingInitialQuestion =
          !_initialIntentResolved && initialQuestion != null;
      String? selectedId = _selected?.id ?? initialMarketId;
      if (seekingInitialQuestion && page != null) {
        selectedId = null;
        for (final item in page.items) {
          if (_normalizeQuestion(item.question) == question) {
            selectedId = item.id;
            _intentMarketId = item.id;
            break;
          }
        }
      } else if (selectedId == null &&
          initialMarketId == null &&
          initialQuestion == null &&
          page?.items.isNotEmpty == true) {
        selectedId = page!.items.first.id;
      }
      if (page?.total == 0) selectedId = null;
      PariMarket? selected = _selected;
      if (page != null) {
        selected = null;
        for (final item in page.items) {
          if (item.id == selectedId) selected = item;
        }
      }
      Object? detailFailure;
      if (selectedId != null && RegExp(r'^\d+$').hasMatch(selectedId)) {
        final fresh = await _tryLoad<PariMarket>(
            () => api.market(selectedId!), (error) => detailFailure = error);
        selected = fresh ?? selected ?? _selected;
      }
      if (!mounted || revision != _networkRevision) return;
      _initialIntentResolved = true;
      // A user may select another market while the network request is pending.
      if (_selected?.id != selectionAtStart) return;
      final stale = marketsFailure != null || detailFailure != null;
      setState(() {
        _session = session;
        if (page != null) _markets = page.items;
        _selected = selected;
        _address = browser_wallet.getBrowserWalletAddress();
        if (!stale && page != null) _lastDataAt = DateTime.now();
        _error = stale
            ? _staleMessage
            : sessionFailure != null
                ? 'Connection unavailable. You can browse pools, but trading is temporarily unavailable.'
                : page?.total != 0 &&
                        initialMarketId != null &&
                        selected == null
                    ? 'This market is unavailable. Choose another market.'
                    : page?.total != 0 &&
                            seekingInitialQuestion &&
                            selected == null
                        ? 'This market does not have a pool yet. Choose another market.'
                        : null;
        _loading = false;
      });
    } catch (_) {
      if (mounted && revision == _networkRevision) {
        setState(() {
          _error = _staleMessage;
          _loading = false;
          _session = null;
        });
      }
    } finally {
      if (revision == _networkRevision) {
        _refreshing = false;
        if (mounted && _loading) setState(() => _loading = false);
      }
    }
  }

  String get _staleMessage {
    final time = _lastDataAt?.toLocal();
    if (time == null) return 'Unable to load markets. Please try again.';
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return 'Connection unavailable · last updated $hour:$minute';
  }

  Future<T?> _tryLoad<T>(
      Future<T> Function() load, void Function(Object error) onError) async {
    try {
      return await load();
    } catch (error) {
      onError(error);
      return null;
    }
  }

  List<PariMarket> get _visibleMarkets {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _markets;
    return _markets
        .where((market) =>
            market.question.toLowerCase().contains(query) ||
            market.id.toLowerCase().contains(query))
        .toList(growable: false);
  }

  String _normalizeQuestion(String question) =>
      question.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _select(PariMarket market) async {
    final revision = _networkRevision;
    _searchController.clear();
    setState(() {
      _selected = market;
      _query = '';
      _error = _session == null
          ? 'Connection unavailable. You can browse pools, but trading is temporarily unavailable.'
          : null;
    });
    try {
      final fresh = await _api.market(market.id);
      if (mounted &&
          revision == _networkRevision &&
          _selected?.id == market.id) {
        setState(() {
          _selected = fresh;
          _lastDataAt = DateTime.now();
          _error = _session == null
              ? 'Connection unavailable. You can browse pools, but trading is temporarily unavailable.'
              : null;
        });
      }
    } catch (_) {
      if (mounted &&
          revision == _networkRevision &&
          _selected?.id == market.id) {
        setState(() => _error = _staleMessage);
      }
    }
  }

  Future<void> _connect() async {
    final revision = _networkRevision;
    final session = _session;
    if (session == null || _connecting) return;
    setState(() => _connecting = true);
    final result = await wallet.connectPariWallet(session);
    if (!mounted || revision != _networkRevision) return;
    setState(() {
      _connecting = false;
      _address = result.address ??
          browser_wallet.getBrowserWalletAddress() ??
          _address;
      _error = result.error;
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _searchController.dispose();
    if (widget.api == null) {
      ArcNetworkController.instance.removeListener(_onNetworkChanged);
      _api.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final embedded = ShellNavScope.maybeOf(context) != null &&
        !Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1280;
          final compact = constraints.maxWidth < 1000;
          final detail = _selected;
          return Column(children: [
            if (!embedded)
              Container(
                constraints: BoxConstraints(minHeight: compact ? 100 : 72),
                padding: EdgeInsets.symmetric(
                    horizontal: compact ? 16 : 32, vertical: 12),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.border))),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(children: [
                        if (Navigator.of(context).canPop()) ...[
                          IconButton(
                              tooltip: 'Back',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.arrow_back_rounded,
                                  size: 20)),
                          const SizedBox(width: 8),
                        ],
                        ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Image.asset('assets/logo.png',
                                width: 34, height: 34)),
                        if (constraints.maxWidth >= 380) ...[
                          const SizedBox(width: 10),
                          Text('PULS',
                              style: TextStyle(
                                  fontFamily: 'Geist',
                                  color: t.text,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2)),
                        ],
                        if (!compact) ...[
                          Container(
                              height: 22,
                              width: 1,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 26),
                              color: t.border),
                          Text('Markets',
                              style: TextStyle(
                                  color: t.text,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                        ],
                        const Spacer(),
                        if (!compact) ...[
                          Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                  color: _session == null ? t.textMuted : t.yes,
                                  shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Text(
                              _api.config.isTestnet
                                  ? 'Arc Testnet'
                                  : 'Arc Mainnet',
                              style:
                                  TextStyle(color: t.textMuted, fontSize: 12)),
                          const SizedBox(width: 12),
                        ],
                        if (widget.api == null && !compact) ...[
                          const ArcNetworkSelector(),
                          const SizedBox(width: 8),
                        ],
                        OutlinedButton.icon(
                          onPressed:
                              _session == null || _connecting ? null : _connect,
                          icon: Icon(Icons.account_balance_wallet_outlined,
                              size: 16, color: t.brand),
                          label: Text(_connecting
                              ? 'Connecting…'
                              : _address == null
                                  ? (compact ? 'Wallet' : 'Connect wallet')
                                  : _shortAddress(_address!)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.text,
                            minimumSize: const Size(0, 44),
                            padding: EdgeInsets.symmetric(
                                horizontal: compact ? 12 : 16),
                            textStyle: const TextStyle(
                                fontFamily: 'DM Sans',
                                fontSize: 12,
                                fontWeight: FontWeight.w600),
                            backgroundColor: t.surface,
                            side: BorderSide(color: t.borderStrong),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ]),
                      if (compact && widget.api == null) ...[
                        const SizedBox(height: 6),
                        Row(children: [
                          Expanded(
                              child: Text(_api.config.networkLabel,
                                  style: TextStyle(
                                      color: t.textMuted, fontSize: 12))),
                          const ArcNetworkSelector(),
                        ]),
                      ],
                    ]),
              ),
            if (_error != null)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                color: t.no.withValues(alpha: .06),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: t.no),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(_error!,
                          key: const ValueKey('pari-stale-data'),
                          style: TextStyle(color: t.no, fontSize: 12))),
                  TextButton(
                      onPressed: () => _load(), child: const Text('Retry')),
                ]),
              ),
            Expanded(
                child: _loading && _markets.isEmpty
                    ? _loadingState()
                    : _markets.isEmpty
                        ? _emptyState()
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                                if (wide)
                                  Container(
                                    width: 264,
                                    decoration: BoxDecoration(
                                        color: t.surface.withValues(alpha: .35),
                                        border: Border(
                                            right:
                                                BorderSide(color: t.border))),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      20, 20, 20, 20),
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(children: [
                                                      Expanded(
                                                          child: Text('Markets',
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                  color: t.text,
                                                                  fontSize: 21,
                                                                  fontFamily:
                                                                      'Geist',
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  letterSpacing:
                                                                      -.5))),
                                                      const SizedBox(width: 8),
                                                      Text(
                                                          _markets.length
                                                              .toString()
                                                              .padLeft(2, '0'),
                                                          style: TextStyle(
                                                              color:
                                                                  t.textMuted,
                                                              fontSize: 12)),
                                                      _refreshButton(),
                                                    ]),
                                                    const SizedBox(height: 18),
                                                    _searchField(),
                                                    const SizedBox(height: 20),
                                                    Text('Choose a market',
                                                        style: TextStyle(
                                                            color: t.textMuted,
                                                            fontSize: 13)),
                                                  ])),
                                          Expanded(child: _list()),
                                          Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Row(children: [
                                                Icon(Icons.hub_outlined,
                                                    size: 14,
                                                    color: t.textMuted),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                    child: Text(
                                                        'Pari-mutuel markets',
                                                        style: TextStyle(
                                                            color: t.textMuted,
                                                            fontSize: 11))),
                                              ])),
                                        ]),
                                  ),
                                Expanded(
                                    child: Align(
                                        alignment: Alignment.topCenter,
                                        child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                                maxWidth: 1384),
                                            child: SingleChildScrollView(
                                              padding: EdgeInsets.fromLTRB(
                                                  compact ? 18 : 32,
                                                  compact ? 20 : 30,
                                                  compact ? 18 : 32,
                                                  36),
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    if (!wide) ...[
                                                      Row(children: [
                                                        Expanded(
                                                            child: Text(
                                                                'Explore markets',
                                                                style: TextStyle(
                                                                    color:
                                                                        t.text,
                                                                    fontFamily:
                                                                        'Geist',
                                                                    fontSize:
                                                                        compact
                                                                            ? 30
                                                                            : 36,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    letterSpacing:
                                                                        -.5))),
                                                        _refreshButton(),
                                                      ]),
                                                      const SizedBox(
                                                          height: 16),
                                                      _searchField(),
                                                      if (_query.isEmpty &&
                                                          _markets.length >
                                                              1) ...[
                                                        const SizedBox(
                                                            height: 16),
                                                        _marketRail(),
                                                      ],
                                                      if (_query
                                                          .isNotEmpty) ...[
                                                        const SizedBox(
                                                            height: 8),
                                                        ..._visibleMarkets
                                                            .map(
                                                                (market) =>
                                                                    TextButton(
                                                                      onPressed:
                                                                          () =>
                                                                              _select(market),
                                                                      style: TextButton
                                                                          .styleFrom(
                                                                        alignment:
                                                                            Alignment.centerLeft,
                                                                        padding: const EdgeInsets
                                                                            .symmetric(
                                                                            horizontal:
                                                                                4,
                                                                            vertical:
                                                                                12),
                                                                        foregroundColor:
                                                                            t.text,
                                                                      ),
                                                                      child: Text(
                                                                          pariQuestionLabel(market
                                                                              .question),
                                                                          style:
                                                                              const TextStyle(fontSize: 13)),
                                                                    )),
                                                        if (_visibleMarkets
                                                            .isEmpty)
                                                          Padding(
                                                              padding: const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 12),
                                                              child: Text(
                                                                  'No markets found',
                                                                  style: TextStyle(
                                                                      color: t
                                                                          .textMuted,
                                                                      fontSize:
                                                                          13))),
                                                      ],
                                                      if (_query.isNotEmpty ||
                                                          _markets.length >
                                                              1) ...[
                                                        const SizedBox(
                                                            height: 12),
                                                        _mobileMarketPicker(
                                                            detail),
                                                      ],
                                                      const SizedBox(
                                                          height: 24),
                                                    ],
                                                    if (detail != null)
                                                      _session == null
                                                          ? _readOnlyDetail(
                                                              detail)
                                                          : _detail(detail,
                                                              scroll: false)
                                                    else
                                                      Text(
                                                          'Choose a market to explore the pool.',
                                                          style: TextStyle(
                                                              color:
                                                                  t.textMuted)),
                                                  ]),
                                            )))),
                              ])),
          ]);
        }),
      ),
    );
  }

  String _shortAddress(String address) => address.length > 12
      ? '${address.substring(0, 6)}…${address.substring(address.length - 4)}'
      : address;

  Widget _refreshButton() => IconButton(
        tooltip: 'Refresh markets',
        onPressed: _loading ? null : () => _load(),
        icon: Icon(Icons.refresh_rounded,
            size: 19, color: context.puls.textMuted),
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      );

  Widget _searchField() => TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _query = value),
        textInputAction: TextInputAction.search,
        style: TextStyle(color: context.puls.text, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Search markets',
          hintStyle: TextStyle(color: context.puls.textMuted, fontSize: 14),
          prefixIcon: Icon(Icons.search_rounded,
              size: 18, color: context.puls.textMuted),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                  icon: const Icon(Icons.close_rounded, size: 17)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      );

  Widget _loadingState() => Semantics(
        label: 'Loading markets',
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(width: 180, height: 32),
                  SizedBox(height: 24),
                  Skeleton(height: 200, radius: 18),
                  SizedBox(height: 24),
                  Skeleton(height: 28),
                  SizedBox(height: 12),
                  Skeleton(width: 180, height: 18),
                  SizedBox(height: 28),
                  Row(children: [
                    Expanded(child: Skeleton(height: 100, radius: 14)),
                    SizedBox(width: 12),
                    Expanded(child: Skeleton(height: 100, radius: 14)),
                  ]),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _marketRail() {
    final t = context.puls;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _markets.take(6).map((market) {
          final selected = market.id == _selected?.id;
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SizedBox(
              width: 252,
              child: Semantics(
                selected: selected,
                child: Material(
                  color: selected ? t.surfaceRaised : t.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: selected ? t.brand : t.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('pari-market-preview-${market.id}'),
                    onTap: () => _select(market),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PariMarketThumbnail(market: market, size: 42),
                                const SizedBox(width: 10),
                                Expanded(
                                    child: Text(
                                        pariQuestionLabel(market.question),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: t.text,
                                            fontSize: 13,
                                            height: 1.4,
                                            fontWeight: FontWeight.w600))),
                              ]),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                                child: Text(
                                    '${pariDecimal(market.poolTotal)} USDC pool',
                                    style: TextStyle(
                                        color: t.textMuted,
                                        fontSize: 12,
                                        fontFeatures:
                                            PulsColors.tabularFigures))),
                            Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.arrow_forward_rounded,
                                size: 16,
                                color: selected ? t.brand : t.textMuted),
                          ]),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _emptyState() {
    final t = context.puls;
    return Center(
        child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  _api.config.isTestnet
                      ? 'Arc Testnet · test USDC'
                      : 'Arc Mainnet · USDC',
                  style: TextStyle(color: t.textMuted, fontSize: 12)),
              const SizedBox(height: 20),
              Icon(Icons.insights_rounded, size: 36, color: t.brand),
              const SizedBox(height: 20),
              Text(
                  _error == null
                      ? 'Markets are launching'
                      : 'Unable to load markets',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Text('New prediction pools will appear here.',
                  style: TextStyle(color: t.textMuted, fontSize: 13)),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                  onPressed: () => _load(),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(_error == null ? 'Refresh' : 'Retry')),
            ])));
  }

  Widget _list() {
    final t = context.puls;
    final markets = _visibleMarkets;
    if (markets.isEmpty) {
      return Center(
          child:
              Text('No markets found', style: TextStyle(color: t.textMuted)));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      itemCount: markets.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final market = markets[index];
        final selected = market.id == _selected?.id;
        final open = market.canBetAt(DateTime.now());
        return Semantics(
            selected: selected,
            child: Material(
              color: selected
                  ? t.brand.withValues(alpha: .065)
                  : Colors.transparent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                      color: selected
                          ? t.brand.withValues(alpha: .35)
                          : Colors.transparent)),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _select(market),
                child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                    color: open ? t.yes : t.textMuted,
                                    shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Flexible(
                                child: Text(
                                    market.resolved
                                        ? 'Resolved'
                                        : open
                                            ? 'Open'
                                            : 'Awaiting resolution',
                                    style: TextStyle(
                                        color: t.textMuted, fontSize: 12))),
                            const Spacer(),
                            Text('#${market.id}',
                                style: TextStyle(
                                    color: t.textMuted, fontSize: 10)),
                            if (selected) ...[
                              const SizedBox(width: 6),
                              Icon(Icons.arrow_outward_rounded,
                                  size: 13, color: t.brand)
                            ],
                          ]),
                          const SizedBox(height: 12),
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PariMarketThumbnail(market: market, size: 40),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Text(
                                        pariQuestionLabel(market.question),
                                        style: TextStyle(
                                            color: t.text,
                                            fontSize: 14,
                                            height: 1.45,
                                            fontWeight: FontWeight.w600))),
                              ]),
                          const SizedBox(height: 12),
                          Text(
                              '${open ? 'Closes' : 'Closed'} '
                              '${pariDeadlineLabel(market.deadline)}',
                              style:
                                  TextStyle(color: t.textMuted, fontSize: 12)),
                          const SizedBox(height: 14),
                          if (!market.oneSided)
                            Wrap(spacing: 12, runSpacing: 8, children: [
                              Text('YES ×${pariDecimal(market.multiplierYes)}',
                                  style: TextStyle(
                                      color: t.yes,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600)),
                              Text('NO ×${pariDecimal(market.multiplierNo)}',
                                  style: TextStyle(
                                      color: t.no,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600)),
                            ])
                          else
                            Text('1:1 refund',
                                style: TextStyle(
                                    color: t.textMuted, fontSize: 11)),
                          const SizedBox(height: 10),
                          Text('${pariDecimal(market.poolTotal)} USDC pool',
                              style:
                                  TextStyle(color: t.textMuted, fontSize: 11)),
                        ])),
              ),
            ));
      },
    );
  }

  Widget _mobileMarketPicker(PariMarket? selected) {
    final t = context.puls;
    return OutlinedButton.icon(
      onPressed: () => _showMarketPicker(selected),
      icon: const Icon(Icons.swap_horiz_rounded),
      label: Text('Browse markets · ${_markets.length}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
          foregroundColor: t.text,
          side: BorderSide(color: t.border),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
    );
  }

  Future<void> _showMarketPicker(PariMarket? selected) async {
    final market = await showModalBottomSheet<PariMarket>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.puls.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _PariMarketPicker(
          markets: _markets, selectedId: selected?.id, initialQuery: _query),
    );
    if (market != null && mounted) await _select(market);
  }

  Widget _readOnlyDetail(PariMarket market) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PariMarketOverview(
              market: market,
              isTestnet: _api.config.isTestnet,
              pools: PariPoolsView(
                  poolYes: market.poolYes,
                  poolNo: market.poolNo,
                  multiplierYes: market.multiplierYes,
                  multiplierNo: market.multiplierNo,
                  oneSided: market.oneSided)),
          const SizedBox(height: 24),
          Text('Trading is temporarily unavailable. Refresh to try again.',
              style: TextStyle(color: context.puls.textMuted)),
        ],
      );

  Widget _detail(PariMarket market, {bool scroll = true}) {
    final detail = PariMarketPanel(
      key: ValueKey(
          '${_session!.chainId}:${_session!.factoryAddress}:${market.id}'),
      market: market,
      session: _session!,
      api: _api,
      walletAddress: _address,
      connecting: _connecting,
      initialIsYes: market.id == _intentMarketId ? widget.initialIsYes : null,
      onConnect: _connect,
      onChanged: () => _load(silent: true),
    );
    return scroll
        ? SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 4, 32, 40), child: detail)
        : detail;
  }
}

class PariMarketPanel extends StatefulWidget {
  const PariMarketPanel(
      {super.key,
      required this.market,
      required this.session,
      required this.api,
      this.walletAddress,
      this.connecting = false,
      this.initialIsYes,
      required this.onConnect,
      this.onChanged,
      this.walletActions = const wallet.PariWalletActions()});
  final PariMarket market;
  final PariSession session;
  final PariApiClient api;
  final String? walletAddress;
  final bool connecting;
  final bool? initialIsYes;
  final VoidCallback onConnect;
  final VoidCallback? onChanged;
  final wallet.PariWalletActions walletActions;

  @override
  State<PariMarketPanel> createState() => _PariMarketPanelState();
}

class _PariMarketPanelState extends State<PariMarketPanel> {
  final _amount = TextEditingController(text: '1.00');
  PariPreview? _preview;
  bool _yes = true;
  bool _sending = false;
  bool get _busy => _sending || _pendingHash != null;
  String? _pendingHash, _pendingKind;
  Timer? _receiptPoll;
  bool _checkingReceipt = false;
  bool _claimed = false;
  String? _message;
  bool _previewAvailable = false;
  int _previewRequest = 0;
  PariMarket? _quoteOverride;
  PariMarket get _market => _quoteOverride ?? widget.market;

  String get _claimKey =>
      'pari_claim_${widget.session.chainId}_${widget.session.factoryAddress}_${widget.market.id}_${widget.walletAddress}'
          .toLowerCase();
  String get _pendingKey => '${_claimKey}_pending';

  @override
  void initState() {
    super.initState();
    _yes = widget.initialIsYes ?? true;
    _restorePending();
    _loadPreview();
  }

  @override
  void didUpdateWidget(covariant PariMarketPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.market != widget.market) _quoteOverride = null;
    if (oldWidget.walletAddress != widget.walletAddress ||
        oldWidget.market.id != widget.market.id ||
        oldWidget.session.factoryAddress != widget.session.factoryAddress ||
        oldWidget.session.chainId != widget.session.chainId) {
      _preview = null;
      _claimed = false;
      _previewAvailable = false;
      _message = null;
      _restorePending();
    }
    if (oldWidget.walletAddress != widget.walletAddress ||
        oldWidget.market != widget.market) {
      _loadPreview();
    }
  }

  void _restorePending() {
    _receiptPoll?.cancel();
    _pendingHash = _pendingKind = null;
    final saved = kvGet(_pendingKey);
    if (saved == null || widget.walletAddress == null) return;
    try {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      if (!RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(data['hash'] as String) ||
          !['approval', 'bet', 'claim'].contains(data['kind'])) {
        return;
      }
      _pendingHash = data['hash'] as String;
      _pendingKind = data['kind'] as String;
      _message = 'Transaction submitted. Waiting for confirmation.';
      _receiptPoll =
          Timer.periodic(const Duration(seconds: 5), (_) => _checkPending());
    } catch (_) {
      kvRemove(_pendingKey);
    }
  }

  Future<void> _checkPending() async {
    if (_checkingReceipt || _pendingHash == null) return;
    _checkingReceipt = true;
    final hash = _pendingHash!, key = _pendingKey;
    try {
      final result = await widget.walletActions.receipt(widget.session, hash);
      if (!mounted || key != _pendingKey || hash != _pendingHash) return;
      if (result.pending) return;
      final kind = _pendingKind;
      kvRemove(key);
      _receiptPoll?.cancel();
      if (result.confirmed && kind == 'claim') {
        kvSet(_claimKey, 'confirmed');
        _claimed = true;
      }
      setState(() {
        _pendingHash = _pendingKind = null;
        _message = result.error ??
            (kind == 'approval'
                ? 'USDC approval confirmed. You can now place your prediction.'
                : kind == 'claim'
                    ? 'Payout received.'
                    : 'Prediction confirmed. Updating the pool.');
      });
      await _loadPreview();
      widget.onChanged?.call();
    } catch (_) {
      // Missing RPC responses keep the transaction locked for the next poll.
    } finally {
      _checkingReceipt = false;
    }
  }

  void _rememberPending(
      wallet.PariWalletResult result, String kind, String key) {
    final hash = result.txHash ?? result.approvalTxHash;
    if (!result.pending || hash == null) return;
    kvSet(
        '${key}_pending',
        jsonEncode(
            {'hash': hash, 'kind': result.txHash == null ? 'approval' : kind}));
    if (mounted && key == _claimKey) _restorePending();
  }

  Future<void> _loadPreview() async {
    final address = widget.walletAddress;
    if (address == null) return;
    final key = _claimKey;
    final request = ++_previewRequest;
    _claimed = _claimed || kvGet(key) == 'confirmed';
    try {
      final preview = await widget.api.preview(widget.market.id, user: address);
      if (!mounted || key != _claimKey || request != _previewRequest) return;
      setState(() {
        if (!_previewAvailable &&
            _message == 'Unable to check payout. Refresh to try again.') {
          _message = null;
        }
        _preview = preview;
        _previewAvailable = true;
        _claimed = _claimed || preview.claimed == true;
      });
    } catch (_) {
      if (mounted && key == _claimKey && request == _previewRequest) {
        setState(() {
          _previewAvailable = false;
          _message = 'Unable to check payout. Refresh to try again.';
        });
      }
    }
  }

  Future<void> _bet() async {
    if (_busy) return;
    if (widget.walletAddress == null) {
      widget.onConnect();
      return;
    }
    if (!_market.canBetAt(DateTime.now())) {
      setState(() =>
          _message = 'Predictions are closed. The market deadline has passed.');
      return;
    }
    final amount = _amount.text.trim().replaceAll(',', '.');
    try {
      pariUsdcUnits(amount);
    } on FormatException {
      setState(
          () => _message = 'Enter a USDC amount with up to 6 decimal places.');
      return;
    }
    final key = _claimKey;
    final side = _yes;
    var acceptedQuote = _market;
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      while (true) {
        final fresh = await widget.api.market(widget.market.id);
        if (!mounted || key != _claimKey) return;
        setState(() => _quoteOverride = fresh);
        if (!fresh.canBetAt(DateTime.now())) {
          setState(() => _message =
              'Predictions are closed. The market deadline has passed.');
          return;
        }
        final oldOdds =
            side ? acceptedQuote.multiplierYes : acceptedQuote.multiplierNo;
        final newOdds = side ? fresh.multiplierYes : fresh.multiplierNo;
        final dropped = !acceptedQuote.oneSided &&
            (fresh.oneSided || pariOddsDropped(oldOdds, newOdds));
        if (dropped) {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Payout multiplier changed'),
              content: Text(fresh.oneSided
                  ? 'The pool is now one-sided. The current payout is a 1:1 refund. Continue?'
                  : 'Odds changed from ×${pariDecimal(oldOdds)} to ×${pariDecimal(newOdds)}. Continue?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Continue')),
              ],
            ),
          );
          if (confirmed != true || !mounted || key != _claimKey) return;
          acceptedQuote = fresh;
          // Revalidate after the time spent considering the confirmation.
          continue;
        }
        // Device time is checked after every await, immediately before the wallet.
        if (!fresh.canBetAt(DateTime.now())) {
          setState(() => _message =
              'Predictions are closed. The market deadline has passed.');
          return;
        }
        final result = await widget.walletActions.bet(
            widget.session, fresh.id, side, amount, widget.walletAddress!,
            expectedMultiplier: acceptedQuote.oneSided
                ? null
                : (side
                    ? acceptedQuote.multiplierYes
                    : acceptedQuote.multiplierNo));
        _rememberPending(result, 'bet', key);
        if (!mounted || key != _claimKey) return;
        setState(() => _message = result.error ??
            (result.pending
                ? 'Transaction submitted. Waiting for confirmation.'
                : 'Prediction confirmed. Updating the pool.'));
        widget.onChanged?.call();
        return;
      }
    } catch (_) {
      if (mounted && key == _claimKey) {
        setState(() => _message =
            'Unable to refresh the market. Your prediction was not submitted. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _claim() async {
    if (_busy ||
        _claimed ||
        !_previewAvailable ||
        _preview?.canClaim != true ||
        _preview?.claimed == true ||
        _preview == null ||
        !_positive(_preview!.onChain)) {
      return;
    }
    final key = _claimKey;
    final request = ++_previewRequest;
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      final preview = await widget.api
          .preview(widget.market.id, user: widget.walletAddress!);
      if (!mounted || key != _claimKey || request != _previewRequest) return;
      setState(() {
        _preview = preview;
        _previewAvailable = true;
        _claimed = _claimed || preview.claimed == true;
      });
      if (_claimed || !preview.canClaim || !_positive(preview.onChain)) return;
      final result = await widget.walletActions
          .claim(widget.session, widget.market.id, widget.walletAddress!);
      _rememberPending(result, 'claim', key);
      if (result.confirmed) {
        kvSet(key, 'confirmed');
        if (key == _claimKey) _claimed = true;
      }
      if (!mounted || key != _claimKey) return;
      setState(() => _message = result.error ??
          (result.pending
              ? 'Payout submitted. Waiting for confirmation.'
              : 'Payout received.'));
      await _loadPreview();
      widget.onChanged?.call();
    } catch (_) {
      if (mounted && key == _claimKey) {
        setState(() {
          _previewAvailable = false;
          _message = 'Unable to check payout. Refresh to try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _receiptPoll?.cancel();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final market = _market;
    return LayoutBuilder(builder: (context, constraints) {
      final split = constraints.maxWidth >= 800;
      final canBet = market.canBetAt(DateTime.now());
      final ticket = _ticket(showSideButtons: split, closed: !canBet);
      final overview = PariMarketOverview(
        market: market,
        isTestnet: widget.session.isTestnet,
        afterPools: split ? null : ticket,
        pools: PariPoolsView(
          poolYes: market.poolYes,
          poolNo: market.poolNo,
          multiplierYes: market.multiplierYes,
          multiplierNo: market.multiplierNo,
          oneSided: market.oneSided,
          selectedSide: canBet ? _yes : null,
          onSelect:
              _busy || !canBet ? null : (yes) => setState(() => _yes = yes),
        ),
      );
      if (split) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: overview),
          const SizedBox(width: 28),
          SizedBox(width: 328, child: ticket),
        ]);
      }
      return overview;
    });
  }

  Widget _ticket({required bool showSideButtons, required bool closed}) {
    final market = _market;
    final t = context.puls;
    final accent = _yes ? t.yes : t.no;
    final compactOpenTicket = !showSideButtons && !closed;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compactOpenTicket ? 16 : 22),
      decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(
                  closed
                      ? market.resolved
                          ? 'Market resolved'
                          : 'Predictions closed'
                      : compactOpenTicket
                          ? 'Stake on ${_yes ? 'YES' : 'NO'}'
                          : 'Your prediction',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.3))),
          if (!compactOpenTicket)
            Icon(closed ? Icons.verified_outlined : Icons.tune_rounded,
                size: 18, color: t.textMuted),
        ]),
        if (!compactOpenTicket) ...[
          const SizedBox(height: 6),
          Text(
              closed
                  ? 'Settlement & payouts'
                  : 'Choose a side. Set your stake.',
              style: TextStyle(color: t.textMuted, fontSize: 13, height: 1.5)),
        ],
        if (!closed) ...[
          if (showSideButtons) ...[
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: _sideButton(true)),
              const SizedBox(width: 8),
              Expanded(child: _sideButton(false)),
            ]),
          ],
          SizedBox(height: compactOpenTicket ? 12 : 24),
          TextField(
            key: const ValueKey('pari-stake-amount'),
            controller: _amount,
            onChanged: (_) => setState(() {}),
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(
                color: t.text,
                fontSize: 25,
                fontWeight: FontWeight.w500,
                fontFeatures: PulsColors.tabularFigures),
            decoration: InputDecoration(
              labelText: 'Stake amount',
              floatingLabelBehavior: FloatingLabelBehavior.always,
              labelStyle: TextStyle(color: t.textMuted, fontSize: 13),
              suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 18,
                        height: 18,
                        decoration: const BoxDecoration(
                            color: Color(0xFF2775CA), shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: const Text('\$',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600))),
                    const SizedBox(width: 6),
                    Text('USDC',
                        style: TextStyle(
                            color: t.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ])),
              fillColor: t.bg.withValues(alpha: .5),
              contentPadding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            for (final value in ['1', '5', '10', '25']) ...[
              if (value != '1') const SizedBox(width: 6),
              Expanded(
                  child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _amount.text = '$value.00';
                        }),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: EdgeInsets.zero,
                  foregroundColor: t.textMuted,
                  side: BorderSide(color: t.border),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7)),
                  textStyle:
                      const TextStyle(fontFamily: 'DM Sans', fontSize: 12),
                ),
                child: Text('\$$value'),
              )),
            ]
          ]),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: accent.withValues(alpha: .055),
                borderRadius: BorderRadius.circular(10)),
            child: PariBetPreview(
                amount: _amount.text.trim().replaceAll(',', '.'),
                multiplier: _yes ? market.multiplierYes : market.multiplierNo,
                oneSided: market.oneSided),
          ),
          const SizedBox(height: 20),
          SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('pari-bet-button'),
                onPressed: _busy || widget.connecting ? null : _bet,
                style: FilledButton.styleFrom(
                  backgroundColor: t.brand,
                  foregroundColor: const Color(0xFF211322),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  textStyle: const TextStyle(
                      fontFamily: 'DM Sans',
                      fontSize: 13,
                      fontWeight: FontWeight.w700),
                ),
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(
                      widget.walletAddress == null
                          ? Icons.account_balance_wallet_outlined
                          : Icons.arrow_outward_rounded,
                      size: 16),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                        widget.connecting
                            ? 'Connecting…'
                            : _busy
                                ? 'Confirming…'
                                : widget.walletAddress == null
                                    ? 'Connect wallet'
                                    : 'Predict ${_yes ? 'YES' : 'NO'}',
                        textAlign: TextAlign.center),
                  ),
                ]),
              )),
          const SizedBox(height: 16),
        ] else
          const SizedBox(height: 20),
        if (market.resolved)
          widget.walletAddress == null
              ? SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                      onPressed: widget.connecting ? null : widget.onConnect,
                      child: Text(widget.connecting
                          ? 'Connecting…'
                          : 'Connect wallet to check payout')))
              : PariClaimPanel(
                  resolved: true,
                  oneSided: market.oneSided,
                  claimsClosed: market.claimsClosed,
                  claimed: _claimed,
                  preview: _preview?.onChain,
                  canClaim: _previewAvailable && _preview?.canClaim == true,
                  unavailable: !_previewAvailable,
                  busy: _busy,
                  onClaim: _claim,
                )
        else if (closed || widget.walletAddress != null)
          Text('Awaiting resolution',
              key: const ValueKey('pari-awaiting-result'),
              style: TextStyle(color: t.textMuted, fontSize: 13)),
        if (closed || widget.walletAddress != null) const SizedBox(height: 18),
        Text(pariPayoutWarning,
            key: const ValueKey('pari-payout-warning'),
            style: TextStyle(color: t.textMuted, height: 1.6, fontSize: 11)),
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1, color: t.border)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.lock_outline_rounded, size: 14, color: t.textMuted),
          const SizedBox(width: 7),
          Expanded(
              child: Text(
                  'Funds stay in the pool until resolution. No early withdrawal.',
                  style: TextStyle(
                      color: t.textMuted, fontSize: 11, height: 1.5))),
        ]),
        if (_message != null)
          Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_message!,
                  style: TextStyle(color: t.text, fontSize: 12, height: 1.5))),
        if (!_previewAvailable &&
            market.resolved &&
            widget.walletAddress != null)
          TextButton(
              onPressed: _sending ? null : _loadPreview,
              child: const Text('Retry')),
      ]),
    );
  }

  Widget _sideButton(bool yes) {
    final t = context.puls;
    final selected = _yes == yes;
    final color = yes ? t.yes : t.no;
    return OutlinedButton(
      onPressed: _busy ? null : () => setState(() => _yes = yes),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        backgroundColor:
            selected ? color.withValues(alpha: .12) : Colors.transparent,
        foregroundColor: selected ? color : t.textMuted,
        side: BorderSide(
            color: selected ? color.withValues(alpha: .6) : t.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (selected) ...[
          const Icon(Icons.check_rounded, size: 15),
          const SizedBox(width: 6)
        ],
        Flexible(
          child: Text(yes ? 'YES' : 'NO',
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

class PariPoolsView extends StatelessWidget {
  const PariPoolsView(
      {super.key,
      required this.poolYes,
      required this.poolNo,
      required this.multiplierYes,
      required this.multiplierNo,
      required this.oneSided,
      this.selectedSide,
      this.onSelect});
  final String poolYes, poolNo, multiplierYes, multiplierNo;
  final bool oneSided;
  final bool? selectedSide;
  final ValueChanged<bool>? onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (oneSided)
        Container(
          key: const ValueKey('pari-one-sided'),
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
              color: t.surface, borderRadius: BorderRadius.circular(10)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(pariOneSidedLabel,
                style: TextStyle(
                    color: t.text, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(pariOneSidedExplanation,
                style:
                    TextStyle(color: t.textMuted, height: 1.6, fontSize: 11)),
          ]),
        ),
      LayoutBuilder(builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
        if (largeText && constraints.maxWidth < 440) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _pool(context, true, poolYes, multiplierYes, t.yes),
                const SizedBox(height: 12),
                _pool(context, false, poolNo, multiplierNo, t.no),
              ]);
        }
        return Row(children: [
          Expanded(child: _pool(context, true, poolYes, multiplierYes, t.yes)),
          const SizedBox(width: 12),
          Expanded(child: _pool(context, false, poolNo, multiplierNo, t.no)),
        ]);
      }),
    ]);
  }

  Widget _pool(BuildContext context, bool yes, String pool, String multiplier,
      Color color) {
    final t = context.puls;
    final selected = selectedSide == yes;
    return Semantics(
        key: ValueKey(yes ? 'pari-outcome-yes' : 'pari-outcome-no'),
        button: selectedSide == null ? null : true,
        enabled: selectedSide == null ? null : onSelect != null,
        selected: selectedSide == null ? null : selected,
        child: Material(
          color: selected
              ? color.withValues(alpha: .075)
              : t.surface.withValues(alpha: .5),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                  color: selected ? color.withValues(alpha: .5) : t.border)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onSelect == null ? null : () => onSelect!(yes),
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Text(yes ? 'YES' : 'NO',
                            style: TextStyle(
                                color: color,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: .6)),
                        const Spacer(),
                        Icon(
                            selected
                                ? Icons.check_circle_rounded
                                : yes
                                    ? Icons.north_east_rounded
                                    : Icons.south_east_rounded,
                            size: 15,
                            color: color),
                      ]),
                      const SizedBox(height: 14),
                      if (!oneSided)
                        Text('×${pariDecimal(multiplier)}',
                            style: TextStyle(
                                color: t.text,
                                fontFamily: 'DM Sans',
                                fontSize: 30,
                                letterSpacing: -.8,
                                fontWeight: FontWeight.w600,
                                fontFeatures: PulsColors.tabularFigures))
                      else
                        Text('1:1',
                            style: TextStyle(
                                color: t.text,
                                fontSize: 28,
                                fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Text('Pool ${pariDecimal(pool)} USDC',
                          style: TextStyle(color: t.textMuted, fontSize: 11)),
                    ])),
          ),
        ));
  }
}

/// The API decides eligibility. A zero preview before resolution is not a loss.
class PariClaimPanel extends StatelessWidget {
  const PariClaimPanel(
      {super.key,
      required this.resolved,
      required this.oneSided,
      required this.claimed,
      required this.claimsClosed,
      required this.preview,
      required this.onClaim,
      this.canClaim = false,
      this.unavailable = false,
      this.busy = false});
  final bool resolved,
      oneSided,
      claimed,
      claimsClosed,
      busy,
      canClaim,
      unavailable;
  final String? preview;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    if (claimed) {
      return Text('Claimed',
          key: const ValueKey('pari-claimed'),
          style: TextStyle(color: t.yes, fontWeight: FontWeight.w700));
    }
    if (!resolved) {
      return Text('Awaiting resolution',
          key: const ValueKey('pari-awaiting-result'),
          style: TextStyle(color: t.textMuted));
    }
    if (unavailable || preview == null) {
      return Text(unavailable ? 'Payout check unavailable' : 'Checking payout…',
          style: TextStyle(color: t.textMuted));
    }
    if (!_positive(preview!)) {
      return Text('This position did not win',
          key: const ValueKey('pari-preview'),
          style: TextStyle(color: t.textMuted));
    }
    if (!canClaim || claimsClosed) {
      return Text('Payout is not available yet',
          style: TextStyle(color: t.textMuted));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Claim ${pariAmount(preview!)} USDC',
          key: const ValueKey('pari-preview'),
          style: TextStyle(color: t.textMuted)),
      const SizedBox(height: 12),
      SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const ValueKey('pari-claim-button'),
            onPressed: busy ? null : onClaim,
            child: Text(busy
                ? 'Confirming…'
                : oneSided
                    ? 'Claim refund'
                    : 'Claim payout'),
          )),
    ]);
  }
}

/// The sheet owns its controller until its closing animation has completed.
class _PariMarketPicker extends StatefulWidget {
  const _PariMarketPicker(
      {required this.markets,
      required this.selectedId,
      required this.initialQuery});
  final List<PariMarket> markets;
  final String? selectedId;
  final String initialQuery;
  @override
  State<_PariMarketPicker> createState() => _PariMarketPickerState();
}

class _PariMarketPickerState extends State<_PariMarketPicker> {
  late final _search = TextEditingController(text: widget.initialQuery);
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final query = _search.text.trim().toLowerCase();
    final visible = widget.markets
        .where((market) =>
            query.isEmpty ||
            market.question.toLowerCase().contains(query) ||
            market.id.toLowerCase().contains(query))
        .toList(growable: false);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
          child: SizedBox(
        height: (MediaQuery.sizeOf(context).height - keyboard) * .82,
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(children: [
                Expanded(
                    child: Text('Choose a market',
                        style: TextStyle(
                            color: t.text,
                            fontSize: 20,
                            fontWeight: FontWeight.w600))),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20)),
              ])),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    hintText: 'Search by question or market ID',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true),
              )),
          const SizedBox(height: 12),
          Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text('No markets found',
                          style: TextStyle(color: t.textMuted)))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final market = visible[index];
                        final selected = market.id == widget.selectedId;
                        return Material(
                          color:
                              selected ? t.brand.withValues(alpha: .06) : t.bg,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                  color: selected
                                      ? t.brand.withValues(alpha: .35)
                                      : t.border)),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.pop(context, market),
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            PariMarketThumbnail(
                                                market: market, size: 44),
                                            const SizedBox(width: 12),
                                            Expanded(
                                                child: Text(
                                                    pariQuestionLabel(
                                                        market.question),
                                                    style: TextStyle(
                                                        color: t.text,
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        height: 1.4))),
                                          ]),
                                      const SizedBox(height: 10),
                                      Row(children: [
                                        Icon(
                                            market.resolved
                                                ? Icons
                                                    .check_circle_outline_rounded
                                                : Icons.schedule_rounded,
                                            size: 14,
                                            color: t.textMuted),
                                        const SizedBox(width: 6),
                                        Expanded(
                                            child: Text(
                                                market.resolved
                                                    ? 'Result: ${market.outcome ? 'YES' : 'NO'}'
                                                    : '${market.canBetAt(DateTime.now()) ? 'Closes' : 'Closed'} '
                                                        '${pariDeadlineLabel(market.deadline)}',
                                                style: TextStyle(
                                                    color: t.textMuted,
                                                    fontSize: 11))),
                                        if (selected)
                                          Icon(Icons.check_rounded,
                                              size: 18, color: t.brand),
                                      ]),
                                    ])),
                          ),
                        );
                      },
                    )),
        ]),
      )),
    );
  }
}
