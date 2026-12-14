import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/walrus_proof_service.dart';
import '../../core/network/arc_network.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/agent_pfp.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/gradient_text.dart';
import '../../core/widgets/puls_avatar.dart';
import '../../core/widgets/puls_loader.dart';
import '../../core/widgets/puls_snack.dart';
import '../../core/widgets/tab_visibility.dart';
import '../../core/widgets/walrus_proof_badge.dart';

/// Verifiable Walrus + Morse Proof feed inside the Proof tab.
///
/// Backed by `GET /api/proofs/recent`, allowing users and judges to inspect every
/// Walrus blob, Sui Morse publication entry, Arc `PulsWalrusRegistry` anchor tx,
/// and run live client-side SHA-256 verification (`Walrus == Arc`).
class WalrusProofsFeed extends StatefulWidget {
  const WalrusProofsFeed({super.key, this.loadProofs});

  final Future<Map<String, dynamic>> Function()? loadProofs;

  @override
  State<WalrusProofsFeed> createState() => _WalrusProofsFeedState();
}

class _WalrusProofsFeedState extends State<WalrusProofsFeed> {
  List<WalrusProofRecord> _proofs = const [];
  int _totalProofs = 0;
  String? _registryAddress;
  String? _explorerUrl;
  int? _arcChainId;
  String? _storageNetwork = 'mainnet';
  bool _loadFailed = false;
  bool _fetching = false;
  int _request = 0;
  bool _loading = true;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    ArcNetworkController.instance.addListener(_changeNetwork);
    TabVisibility.ensureListening();
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!TabVisibility.visible) return;
      _load();
    });
  }

  @override
  void dispose() {
    ArcNetworkController.instance.removeListener(_changeNetwork);
    _refresh?.cancel();
    super.dispose();
  }

  void _changeNetwork() {
    setState(() {
      _loading = true;
      _fetching = false;
      _proofs = const [];
      _totalProofs = 0;
      _registryAddress = null;
      _explorerUrl = null;
      _storageNetwork = 'mainnet';
    });
    _load();
  }

  Future<void> _load() async {
    if (_fetching) return;
    _fetching = true;
    final request = ++_request;
    final chainId = ArcNetworkController.instance.chainId;
    Map<String, dynamic> data;
    try {
      data =
          await (widget.loadProofs ?? WalrusProofService.fetchRecentProofs)();
    } catch (_) {
      data = const {};
    }
    if (!mounted || request != _request) return;
    _fetching = false;
    final raw = (data['proofs'] as List<WalrusProofRecord>?) ?? const [];
    final list = raw.where((p) => p.arcChainId == chainId).toList();
    setState(() {
      _loadFailed = data.isEmpty ||
          data['unavailable'] == true ||
          data['arcChainId'] != chainId;
      if (!_loadFailed) {
        _proofs = list;
        _totalProofs = list.length == raw.length
            ? (data['totalProofs'] as int?) ?? list.length
            : list.length;
        _registryAddress = data['registryAddress'] as String?;
        _explorerUrl = data['explorerUrl'] as String?;
        _arcChainId = data['arcChainId'] as int?;
      }
      _loading = false;
    });
  }

  void _copy(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    PulsSnack.show(context, '$label copied',
        duration: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final visibleProofs = _proofs
        .where((p) =>
            _storageNetwork == null || p.storageNetwork == _storageNetwork)
        .toList();
    if (_loading) {
      return const PulsLoader();
    }
    return RefreshIndicator(
      color: t.brand,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          _summaryCard(t),
          const SizedBox(height: 14),
          if (_registryAddress != null && _registryAddress!.isNotEmpty) ...[
            _registryCard(t),
            const SizedBox(height: 20),
          ] else
            const SizedBox(height: 6),
          Text(
            ArcNetworkController.instance.isTestnet
                ? 'Arc Testnet proofs'
                : 'Arc Mainnet receipts',
            style: TextStyle(
                color: t.text, fontWeight: FontWeight.w900, fontSize: 17),
          ),
          const SizedBox(height: 4),
          Text(
            'Inspect live Walrus blobs and Morse publication entries. Storage networks and Arc anchors are shown separately for every receipt.',
            style: TextStyle(color: t.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          if (ArcNetworkController.instance.isTestnet)
            Wrap(
              spacing: 8,
              children: [
                for (final option in const [
                  ('mainnet', 'Mainnet'),
                  ('testnet', 'Testnet history'),
                  (null, 'All'),
                ])
                  ChoiceChip(
                    label: Text(option.$2),
                    selected: _storageNetwork == option.$1,
                    selectedColor: t.brandSubtle,
                    backgroundColor: t.surface,
                    labelStyle: TextStyle(
                      color:
                          _storageNetwork == option.$1 ? t.brand : t.textMuted,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) =>
                        setState(() => _storageNetwork = option.$1),
                  ),
              ],
            ),
          const SizedBox(height: 14),
          if (_loadFailed) ...[
            Text(
              _proofs.isEmpty
                  ? 'Proofs could not be loaded. Pull down to retry.'
                  : 'Refresh failed. Showing the last received proofs.',
              style: TextStyle(color: t.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
          ],
          if (visibleProofs.isEmpty)
            _emptyCard(t)
          else
            ...visibleProofs.map((p) => _proofCard(t, p)),
          const SizedBox(height: 8),
          _howItWorks(t),
        ],
      ),
    );
  }

  Widget _summaryCard(PulsThemeColors t) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: t.yesBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.yes.withValues(alpha: 0.35)),
                ),
                child:
                    Icon(Icons.verified_user_rounded, color: t.yes, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AnimatedGradientText(
                      'Walrus + Morse Proofs',
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Cryptographic AI auditability · Walrus + Sui Morse + Arc',
                      style: TextStyle(color: t.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${_proofs.where((p) => p.storageNetwork == 'mainnet').length} recent Walrus Mainnet receipts',
            key: const ValueKey('proof-storage-network'),
            style: TextStyle(
                color: t.yes, fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Morse entries on Sui · Arc anchors tracked separately',
            key: const ValueKey('proof-anchor-network'),
            style: TextStyle(color: t.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            ArcNetworkController.instance.networkLabel,
            style: TextStyle(color: t.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _stat(t, '$_totalProofs', 'total receipts'),
              _statDivider(t),
              _stat(t, '${_proofs.length}', 'recent blobs'),
              _statDivider(t),
              _stat(t, 'SHA-256', 'integrity check'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(PulsThemeColors t, String value, String label) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: t.text,
              fontWeight: FontWeight.w900,
              fontSize: 18,
              letterSpacing: -0.4,
              fontFeatures: PulsColors.tabularFigures,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: t.textMuted, fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _statDivider(PulsThemeColors t) => Container(
      width: 1,
      height: 30,
      color: t.border,
      margin: const EdgeInsets.symmetric(horizontal: 10));

  Widget _registryCard(PulsThemeColors t) {
    final addr = _registryAddress!;
    final short = addr.length > 12
        ? '${addr.substring(0, 6)}…${addr.substring(addr.length - 4)}'
        : addr;
    final url = _explorerUrl;
    final network = switch (_arcChainId) {
      5042 => 'Arc Mainnet',
      5042002 => 'Arc Testnet',
      _ => 'Arc',
    };
    return InkWell(
      onTap: url == null
          ? null
          : () =>
              launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: t.yesBg, shape: BoxShape.circle),
              child: Icon(Icons.hub_rounded, color: t.yes, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PulsWalrusRegistry',
                    style: TextStyle(
                        color: t.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$network contract $short · Inspect recorded anchors',
                    style: TextStyle(color: t.textMuted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.copy_rounded, size: 15, color: t.textMuted),
              tooltip: 'Copy contract address',
              onPressed: () => _copy(addr, 'Registry address'),
            ),
            if (url != null)
              Icon(Icons.open_in_new_rounded, size: 16, color: t.brand),
          ],
        ),
      ),
    );
  }

  Widget _proofCard(PulsThemeColors t, WalrusProofRecord p) {
    final agentRaw = p.agentId ?? '';
    final actorName = agentDisplayName(agentRaw) ??
        (agentRaw.isNotEmpty
            ? agentRaw
            : (p.proofType == 2 ? 'Market Resolution' : 'Autonomous AI Agent'));
    final marketLabel = p.question?.trim().isNotEmpty == true
        ? p.question!
        : p.marketId.isEmpty
            ? 'Arc Market'
            : (RegExp(r'^\d+$').hasMatch(p.marketId)
                ? 'Market #${p.marketId}'
                : p.marketId.replaceAll('-', ' '));
    final when = (p.timestamp != null && p.timestamp! > 0)
        ? timeAgoShort(
            DateTime.fromMillisecondsSinceEpoch(p.timestamp! * 1000,
                isUtc: true),
          )
        : '';
    final sideUpper = p.side?.toUpperCase();
    final isYes = sideUpper == 'YES' || sideUpper == 'SELL_YES';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PulsAvatar(url: null, name: actorName, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            actorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: t.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: t.brandSubtle,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            p.proofType == 2
                                ? 'RESOLUTION'
                                : sideUpper == 'SEALED'
                                    ? 'SEALED SIGNAL'
                                    : 'AI TRADE',
                            style: TextStyle(
                              color: t.brand,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      when.isEmpty ? marketLabel : '$marketLabel · $when',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (sideUpper != null && sideUpper.isNotEmpty) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: (isYes ? t.yes : t.no).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        sideUpper,
                        style: TextStyle(
                          color: isYes ? t.yes : t.no,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (p.amountUsdc != null && p.amountUsdc!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '\$${p.amountUsdc} USDC',
                        style: TextStyle(
                          color: t.textSubtle,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: PulsColors.tabularFigures,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            p.networkLabel,
            style: TextStyle(color: t.textMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 6),
          Text(
            p.hasArcAnchor
                ? 'Arc anchor recorded'
                : 'Published on Walrus · Arc anchor pending',
            style: TextStyle(
                color: p.hasArcAnchor ? t.yes : t.textMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 6),
          WalrusProofBadge(proof: p, compact: true),
        ],
      ),
    );
  }

  Widget _emptyCard(PulsThemeColors t) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        children: [
          Icon(Icons.verified_user_outlined, size: 32, color: t.textMuted),
          const SizedBox(height: 10),
          Text(
            _storageNetwork == 'testnet'
                ? 'No Testnet proofs in the recent feed'
                : _storageNetwork == 'mainnet'
                    ? 'No Mainnet proofs in the recent feed'
                    : 'No Walrus proofs yet',
            style: TextStyle(
                color: t.text, fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            ArcNetworkController.instance.isTestnet
                ? 'Pull down to refresh, or select All to inspect receipts from other storage networks.'
                : 'Pull down to refresh Arc Mainnet receipts.',
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _howItWorks(PulsThemeColors t) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How Walrus + Arc verification works',
            style: TextStyle(
                color: t.text, fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            '1. Each AI trade receipt or sealed thesis JSON is uploaded to Walrus decentralized storage.\n'
            '2. The blob is indexed in Sui via Morse, producing an immutable entry ID.\n'
            '3. When an Arc anchor transaction is recorded, its network and transaction link appear on the receipt.\n'
            '4. Tap "Verify SHA-256" to compare the blob with the recorded hash in your browser. Hash match alone does not confirm an Arc transaction.',
            style: TextStyle(color: t.textMuted, fontSize: 12, height: 1.45),
          ),
        ],
      ),
    );
  }
}
