import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/pari/pari_models.dart';
import '../../../core/widgets/market_cover_image.dart';

/// Use the same clock for a market's deadline, price snapshot and list entry.
String pariDeadlineLabel(DateTime date) {
  final utc = date.toUtc();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = utc.hour.toString().padLeft(2, '0');
  final minute = utc.minute.toString().padLeft(2, '0');
  final second =
      utc.second == 0 ? '' : ':${utc.second.toString().padLeft(2, '0')}';
  return '${months[utc.month - 1]} ${utc.day}, ${utc.year} · '
      '$hour:$minute$second UTC';
}

final _coinbaseSpotQuestion = RegExp(
    r'^Will Coinbase (BTC|ETH|SOL)/USD spot exceed \$([0-9]+(?:\.[0-9]+)?) at (\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z)\?(?: Resolve from first Coinbase spot at/after deadline\.)?$');

RegExpMatch? _coinbaseQuestion(String question) {
  final match = _coinbaseSpotQuestion.firstMatch(question);
  if (match == null) return null;
  final parsed = DateTime.tryParse(match[3]!);
  if (parsed == null ||
      parsed.toIso8601String().substring(0, 19) != match[3]!.substring(0, 19)) {
    return null;
  }
  return match;
}

/// Shorten only the known generated Coinbase question. The source wording stays
/// available in Resolution rules; arbitrary market questions remain untouched.
String pariQuestionLabel(String question) {
  final match = _coinbaseQuestion(question);
  if (match == null) return question;
  const assetNames = {'BTC': 'Bitcoin', 'ETH': 'Ethereum', 'SOL': 'Solana'};
  final asset = assetNames[match[1]] ?? '${match[1]}/USD';
  final amount = match[2]!.split('.');
  final whole = amount.first.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'), (match) => '${match[1]},');
  final fraction = amount.length > 1 ? '.${amount[1]}' : '';
  return 'Will $asset exceed \$$whole$fraction?';
}

/// Preserve the API amount exactly while keeping at least two display decimals.
String _amountLabel(String value) {
  final parts = value.split('.');
  final fraction = (parts.length > 1 ? parts[1] : '')
      .replaceFirst(RegExp(r'0+$'), '')
      .padRight(2, '0');
  return '${parts.first}.$fraction';
}

double _displayPool(String value) {
  final parsed = double.tryParse(value);
  return parsed != null && parsed.isFinite && parsed > 0 ? parsed : 0;
}

/// Consistent compact identity for a market in the rail, picker and overview.
class PariMarketThumbnail extends StatelessWidget {
  const PariMarketThumbnail({
    super.key,
    required this.market,
    required this.size,
  });

  final PariMarket market;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isBitcoin = RegExp(r'\b(?:bitcoin|btc)\b', caseSensitive: false)
        .hasMatch('${market.category} ${market.question}');
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .2),
      child: isBitcoin && market.imageUrl.isEmpty
          ? Container(
              width: size,
              height: size,
              color: const Color(0xFFF7931A).withValues(alpha: .12),
              child: Icon(Icons.currency_bitcoin_rounded,
                  size: size * .5, color: const Color(0xFFF7931A)),
            )
          : MarketCoverImage(
              url: market.imageUrl,
              question: market.question,
              category: market.category,
              width: size,
              height: size,
            ),
    );
  }
}

/// The information side of a market. Transaction controls live in the ticket.
class PariMarketOverview extends StatelessWidget {
  const PariMarketOverview({
    super.key,
    required this.market,
    required this.pools,
    required this.isTestnet,
    this.afterPools,
  });

  final PariMarket market;
  final Widget pools;
  final bool isTestnet;
  final Widget? afterPools;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final isOpen = market.canBetAt(DateTime.now());
    final status = market.resolved
        ? 'Resolved · ${market.outcome ? 'Yes' : 'No'}'
        : isOpen
            ? 'Open for predictions'
            : 'Awaiting resolution';
    final statusColor = market.resolved
        ? t.brand
        : isOpen
            ? t.yes
            : t.textMuted;

    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 480;
      final match = _coinbaseQuestion(market.question);
      final quotedAt = match == null ? null : DateTime.tryParse(match[3]!);
      final coinbase = quotedAt == null ? null : match;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            PariMarketThumbnail(market: market, size: compact ? 64 : 72),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Text('Market #${market.id}',
                            style: TextStyle(
                                color: t.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500)),
                        Icon(Icons.chevron_right_rounded,
                            size: 14, color: t.textSubtle),
                        Text(
                            market.category.isEmpty
                                ? (coinbase == null
                                    ? 'Prediction market'
                                    : 'Crypto')
                                : market.category,
                            style: TextStyle(color: t.textMuted, fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                        coinbase == null
                            ? 'USDC prediction market'
                            : 'Coinbase · ${coinbase[1]}/USD',
                        style: TextStyle(
                            color: t.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ]),
            ),
          ]),
          SizedBox(height: compact ? 18 : 24),
          Text(
            pariQuestionLabel(market.question),
            key: const ValueKey('pari-market-heading'),
            style: TextStyle(
              fontFamily: 'Geist',
              color: t.text,
              fontSize: compact ? 24 : 30,
              height: 1.2,
              letterSpacing: -0.6,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: statusColor, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Flexible(
                    child: Text(status,
                        style: TextStyle(
                            color: statusColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600))),
              ]),
              Text(
                isTestnet ? 'Arc Testnet · test USDC' : 'Arc Mainnet · USDC',
                style: TextStyle(color: t.textMuted, fontSize: 13),
              ),
              Text(
                quotedAt == null
                    ? '${isOpen ? 'Betting closes' : 'Betting closed'} '
                        '${pariDeadlineLabel(market.deadline)}'
                    : 'Price check · ${pariDeadlineLabel(quotedAt)}',
                style: TextStyle(color: t.textMuted, fontSize: 12),
              ),
            ],
          ),
          SizedBox(height: compact ? 18 : 24),
          pools,
          if (afterPools != null) ...[
            const SizedBox(height: 12),
            afterPools!,
          ],
          const SizedBox(height: 26),
          _PoolBreakdown(market: market),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Divider(height: 1, color: t.border),
          ),
          _MarketMetrics(market: market, isOpen: isOpen),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Divider(height: 1, color: t.border),
          ),
          if (pariQuestionLabel(market.question) != market.question) ...[
            ExpansionTile(
              key: const ValueKey('pari-resolution-rules'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 18),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              shape: const Border(),
              collapsedShape: const Border(),
              iconColor: t.textMuted,
              collapsedIconColor: t.textMuted,
              title: Text('Resolution rules',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600)),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(market.question,
                      key: const ValueKey('pari-original-question'),
                      style: TextStyle(
                          color: t.textMuted, fontSize: 12, height: 1.7)),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 22),
              child: Divider(height: 1, color: t.border),
            ),
          ],
          Text('How this market works',
              style: TextStyle(
                  color: t.text, fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          const _ExplanationRow(
            icon: Icons.hub_outlined,
            text: 'Winning stakes share the pool. Final payout multipliers are '
                'fixed at resolution.',
          ),
          const SizedBox(height: 10),
          const _ExplanationRow(
            icon: Icons.lock_outline_rounded,
            text: 'Stakes stay in the pool until resolution. A one-sided pool '
                'receives a full refund, with no fee.',
          ),
        ],
      );
    });
  }
}

class _PoolBreakdown extends StatelessWidget {
  const _PoolBreakdown({required this.market});
  final PariMarket market;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final yes = _displayPool(market.poolYes);
    final no = _displayPool(market.poolNo);
    // The larger value normalizes the pair before adding, avoiding overflow.
    // These percentages describe stake distribution only, never market odds.
    final scale = yes > no ? yes : no;
    final hasStakes = scale > 0;
    final normalizedTotal = hasStakes ? yes / scale + no / scale : 0;
    final yesShare = hasStakes ? (yes / scale) / normalizedTotal : 0.0;
    final noShare = hasStakes ? 1 - yesShare : 0.0;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Text('Pool breakdown',
                style: TextStyle(
                    color: t.text, fontSize: 15, fontWeight: FontWeight.w600))),
        const SizedBox(width: 12),
        Flexible(
            child: Text(hasStakes ? 'Share of stakes' : 'No stakes yet',
                textAlign: TextAlign.end,
                style: TextStyle(color: t.textMuted, fontSize: 13))),
      ]),
      const SizedBox(height: 13),
      Semantics(
        label: hasStakes
            ? 'Pool distribution. Yes ${(yesShare * 100).toStringAsFixed(1)} '
                'percent. No ${(noShare * 100).toStringAsFixed(1)} percent.'
            : 'No stakes in this pool yet.',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            width: double.infinity,
            height: 6,
            child: !hasStakes
                ? ColoredBox(color: t.border)
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        if (yesShare > 0)
                          Expanded(
                              flex: (yesShare * 10000)
                                  .round()
                                  .clamp(1, 10000)
                                  .toInt(),
                              child: ColoredBox(color: t.yes)),
                        if (noShare > 0)
                          Expanded(
                              flex: (noShare * 10000)
                                  .round()
                                  .clamp(1, 10000)
                                  .toInt(),
                              child: ColoredBox(color: t.no)),
                      ]),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: _PoolLegend(
            side: 'Yes',
            amount: _amountLabel(market.poolYes),
            percentage: hasStakes ? yesShare * 100 : null,
            color: t.yes,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _PoolLegend(
            side: 'No',
            amount: _amountLabel(market.poolNo),
            percentage: hasStakes ? noShare * 100 : null,
            color: t.no,
            alignEnd: true,
          ),
        ),
      ]),
    ]);
  }
}

class _PoolLegend extends StatelessWidget {
  const _PoolLegend({
    required this.side,
    required this.amount,
    required this.percentage,
    required this.color,
    this.alignEnd = false,
  });
  final String side, amount;
  final double? percentage;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          percentage == null
              ? side
              : '$side · ${percentage!.toStringAsFixed(1)}%',
          style: TextStyle(
              color: color, fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 5),
        Text('$amount USDC',
            textAlign: alignEnd ? TextAlign.right : TextAlign.left,
            style: TextStyle(
                color: t.textMuted,
                fontSize: 13,
                fontFeatures: PulsColors.tabularFigures)),
      ],
    );
  }
}

class _MarketMetrics extends StatelessWidget {
  const _MarketMetrics({required this.market, required this.isOpen});
  final PariMarket market;
  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 470;
      final metrics = [
        _Metric(
            label: 'Total pool',
            value: '${_amountLabel(market.poolTotal)} USDC'),
        _Metric(
            label: 'Fee on losing pool',
            value: market.oneSided
                ? 'No fee'
                : '${(market.feeBps / 100).toStringAsFixed(2)}%'),
        _Metric(
            label: isOpen ? 'Betting closes' : 'Betting closed',
            value: pariDeadlineLabel(market.deadline)),
      ];
      if (compact) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: metrics[0]),
            const SizedBox(width: 16),
            Expanded(child: metrics[1]),
          ]),
          const SizedBox(height: 18),
          metrics[2],
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 3, child: metrics[0]),
        const SizedBox(width: 16),
        Expanded(flex: 3, child: metrics[1]),
        const SizedBox(width: 16),
        Expanded(flex: 5, child: metrics[2]),
      ]);
    });
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(color: t.textMuted, fontSize: 13)),
      const SizedBox(height: 7),
      Text(value,
          style: TextStyle(
              color: t.text,
              fontSize: 14,
              height: 1.5,
              fontWeight: FontWeight.w500,
              fontFeatures: PulsColors.tabularFigures)),
    ]);
  }
}

class _ExplanationRow extends StatelessWidget {
  const _ExplanationRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 15, color: t.textSubtle),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(text,
            style: TextStyle(color: t.textMuted, fontSize: 13, height: 1.6)),
      ),
    ]);
  }
}
