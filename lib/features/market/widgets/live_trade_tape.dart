import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../core/config.dart' show backendUrl;
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

/// Bloomberg-style live trade tape. Polls /api/trade/recent every 5s and
/// also listens to WebSocket TRADE_COMPLETE events for instant updates.
/// Each row: time | agent/human | market | YES/NO | amount | price.
class LiveTradeTape extends StatefulWidget {
  const LiveTradeTape({super.key, this.liveTrades = const []});
  final List<Map<String, dynamic>> liveTrades;

  @override
  State<LiveTradeTape> createState() => _LiveTradeTapeState();
}

class _LiveTradeTapeState extends State<LiveTradeTape> {
  List<Map<String, dynamic>> _trades = [];
  // Canonical keys of trades already shown — new WS/poll payloads are diffed
  // against this so unchanged lists never trigger a rebuild (and repeats never
  // get re-inserted).
  final Set<String> _seen = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _fetchTrades();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _fetchTrades());
  }

  @override
  void didUpdateWidget(LiveTradeTape old) {
    super.didUpdateWidget(old);
    if (widget.liveTrades.isEmpty ||
        identical(widget.liveTrades, old.liveTrades)) {
      return;
    }
    var changed = false;
    for (final trade in widget.liveTrades) {
      if (_seen.add(_key(trade))) changed = true;
    }
    if (changed && mounted) {
      setState(() =>
          _trades = [...widget.liveTrades, ..._trades].take(100).toList());
    }
  }

  static String _key(Map<String, dynamic> t) =>
      '${t['created_at']}|${t['user_id']}|${t['usdc_amount']}|${t['question']}';

  void _fetchTrades() async {
    try {
      final res = await http.get(
        Uri.parse('$backendUrl/api/trade/recent'),
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body);
      final rawList = data is List
          ? data
          : (data is Map ? data['trades'] as List? : null) ?? const [];
      final list = rawList
          .whereType<Map<String, dynamic>>()
          .toList();
      if (list.isEmpty) return;
      // Skip the rebuild when the payload matches what's already on screen.
      final known = _seen.contains(_key(list.first));
      if (known && list.length == _trades.length) return;
      for (final t in list) {
        _seen.add(_key(t));
      }
      if (mounted) {
        setState(() {
          _trades = list.take(100).toList();
          if (_seen.length > 200) {
            _seen.removeWhere((k) => !_trades.any((t) => _key(t) == k));
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _header(t),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: _trades.length,
              itemBuilder: (context, i) => _TradeRow(trade: _trades[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(PulsThemeColors t) {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: t.surfaceRaised,
      child: const Row(
        children: [
          _Hdr('TIME', 50),
          _Hdr('TRADER', 70),
          _Hdr('SIDE', 40),
          _Hdr('AMOUNT', 60),
          _Hdr('MARKET', 0, flex: true),
        ],
      ),
    );
  }
}

class _Hdr extends StatelessWidget {
  const _Hdr(this.label, this.width, {this.flex = false});
  final String label;
  final double width;
  final bool flex;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    if (flex) {
      return Expanded(
        child: Text(label,
            style: TextStyle(
                color: t.textSubtle,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                fontFamily: PulsColors.fontMono,
                letterSpacing: 1)),
      );
    }
    return SizedBox(
      width: width,
      child: Text(label,
          style: TextStyle(
              color: t.textSubtle,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              fontFamily: PulsColors.fontMono,
              letterSpacing: 1)),
    );
  }
}

class _TradeRow extends StatelessWidget {
  const _TradeRow({required this.trade});
  final Map<String, dynamic> trade;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final rawAmount = parseTradeAmountUsdc(trade);
    final parsedSide = parseTradeSideAction(trade['side']?.toString(), rawAmount);
    final side = parsedSide.sideLabel;
    final sideColor = parsedSide.isClaim
        ? t.brand
        : (parsedSide.isYes ? PulsColors.brandMint : PulsColors.brandPink);
    final userId = (trade['user_id'] as String? ?? 'unknown');
    final isAgent = userId.startsWith('agent_') || userId == 'house_pulse';
    final amount = rawAmount.abs();
    final question =
        (trade['question'] as String? ?? '').replaceAll('🤖 Agent:', '').trim();
    final q = question.length > 30 ? '${question.substring(0, 29)}…' : question;
    final ts = trade['created_at'] as String? ?? '';
    final time = ts.length >= 8 ? ts.substring(11, 19) : '--:--:--';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border, width: 0.5)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: Text(time,
                style: TextStyle(
                    color: t.textSubtle,
                    fontSize: 11,
                    fontFamily: PulsColors.fontMono)),
          ),
          SizedBox(
            width: 70,
            child: Text(isAgent ? 'AGENT' : 'HUMAN',
                style: TextStyle(
                    color: isAgent ? const Color(0xFFF59E0B) : t.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFamily: PulsColors.fontMono)),
          ),
          SizedBox(
            width: 40,
            child: Text(side,
                style: TextStyle(
                    color: sideColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFamily: PulsColors.fontMono)),
          ),
          SizedBox(
            width: 60,
            child: Text(formatTradeUsd(amount),
                style: TextStyle(
                    color: sideColor.withValues(alpha: 0.8),
                    fontSize: 11,
                    fontFamily: PulsColors.fontMono)),
          ),
          Expanded(
            child: Text(q,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: t.text,
                    fontSize: 11,
                    fontFamily: PulsColors.fontMono)),
          ),
        ],
      ),
    );
  }
}
