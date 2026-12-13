import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/pari/pari_models.dart';
import '../../../core/widgets/market_cover_image.dart';

/// Locale-independent date copy for market deadlines, in the device time zone.
String pariDeadlineLabel(DateTime date) {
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
  final local = date.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${months[local.month - 1]} ${local.day}, ${local.year} · $hour:$minute';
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text('Market #${market.id}',
                  style: TextStyle(
                      color: t.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
              Icon(Icons.chevron_right_rounded, size: 15, color: t.textSubtle),
              Text('Prediction market',
                  style: TextStyle(color: t.textSubtle, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 24),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: MarketCoverImage(
              url: market.imageUrl,
              question: market.question,
              category: market.category,
              width: double.infinity,
              height: compact ? 140 : 180,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: t.surfaceRaised.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child:
                    Icon(Icons.insights_rounded, color: t.textMuted, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isTestnet ? 'Arc Testnet · test USDC' : 'Arc Mainnet · USDC',
                  style: TextStyle(
                      color: t.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            market.question,
            style: TextStyle(
              fontFamily: PulsColors.fontSans,
              color: t.text,
              fontSize: compact ? 24 : 30,
              height: 1.25,
              letterSpacing: -0.8,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                      color: statusColor, shape: BoxShape.circle)),
              const SizedBox(width: 7),
              Text(status,
                  style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(height: 24),
          pools,
          if (afterPools != null) ...[
            const SizedBox(height: 24),
            afterPools!,
          ],
          const SizedBox(height: 26),
          _PoolBreakdown(market: market),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Divider(height: 1, color: t.border),
          ),
          _MarketMetrics(market: market),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Divider(height: 1, color: t.border),
          ),
          Text('How this market works',
              style: TextStyle(
                  color: t.text, fontSize: 13, fontWeight: FontWeight.w600)),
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
                    color: t.text, fontSize: 13, fontWeight: FontWeight.w600))),
        const SizedBox(width: 12),
        Flexible(
            child: Text(hasStakes ? 'Share of stakes' : 'No stakes yet',
                textAlign: TextAlign.end,
                style: TextStyle(color: t.textMuted, fontSize: 11))),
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
              color: color, fontSize: 11, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 5),
        Text('$amount USDC',
            textAlign: alignEnd ? TextAlign.right : TextAlign.left,
            style: TextStyle(
                color: t.textMuted,
                fontSize: 12,
                fontFeatures: PulsColors.tabularFigures)),
      ],
    );
  }
}

class _MarketMetrics extends StatelessWidget {
  const _MarketMetrics({required this.market});
  final PariMarket market;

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
            label: 'Betting closes', value: pariDeadlineLabel(market.deadline)),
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
      Text(label, style: TextStyle(color: t.textMuted, fontSize: 11)),
      const SizedBox(height: 7),
      Text(value,
          style: TextStyle(
              color: t.text,
              fontSize: 12,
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
            style: TextStyle(color: t.textMuted, fontSize: 12, height: 1.6)),
      ),
    ]);
  }
}
