import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/services/live_stream_service.dart';
import 'package:puls/core/utils/formatters.dart';

void main() {
  group('formatCents', () {
    test('formats probability/price values to cents', () {
      expect(formatCents(0.0), '0¢');
      expect(formatCents(0.5), '50¢');
      expect(formatCents(0.99), '99¢');
      expect(formatCents(1.0), '100¢');
    });

    test('rounds fractional cents correctly (e.g. 0.615)', () {
      expect(formatCents(0.615), '62¢');
    });
  });

  group('withThousands edge cases', () {
    test('formats single digit, hundreds, and multi-thousands correctly', () {
      expect(withThousands(5), '5');
      expect(withThousands(100), '100');
      expect(withThousands(10000), '10,000');
      expect(withThousands(100000), '100,000');
    });
  });

  group('compactUsd edge cases', () {
    test('formats boundary values like exactly 1000 and 1000000', () {
      expect(compactUsd(1000), '\$1K');
      expect(compactUsd(1000000), '\$1.0M');
    });

    test('handles negative values with and without dashForZero', () {
      expect(compactUsd(-500), '\$-500');
      expect(compactUsd(-500, dashForZero: true), '—');
    });

    test('formats large millions correctly', () {
      expect(compactUsd(50000000), '\$50.0M');
      expect(compactUsd(123456789), '\$123.5M');
    });
  });

  group('timeAgo exact boundaries', () {
    test('renders correct labels at exact minute, hour, and day boundaries', () {
      final now = DateTime.now();
      expect(timeAgo(now.subtract(const Duration(minutes: 1))), '1m ago');
      expect(timeAgo(now.subtract(const Duration(hours: 1))), '1h ago');
      expect(timeAgo(now.subtract(const Duration(hours: 24))), '1d ago');
    });
  });

  group('timeAgoShort custom justNow', () {
    test('honours a custom justNow label', () {
      final now = DateTime.now();
      expect(
        timeAgoShort(now, justNow: 'just now'),
        'just now',
      );
    });
  });

  group('trimTrailingZeros extended cases', () {
    test('handles string with no decimal point', () {
      expect(trimTrailingZeros('123'), '123');
    });

    test('removes all trailing zeros after decimal point', () {
      expect(trimTrailingZeros('5.000'), '5');
    });

    test('removes single trailing zero after decimal point', () {
      expect(trimTrailingZeros('1.20'), '1.2');
    });
  });

  group('formatShortDateTime extended cases', () {
    test('formats different valid dates', () {
      expect(formatShortDateTime('2024-05-15T14:30:00'), '15/5 14:30');
      expect(formatShortDateTime('2025-12-31T23:59:00'), '31/12 23:59');
    });

    test('formats edge midnight time correctly', () {
      expect(formatShortDateTime('2024-01-01T00:00:00'), '1/1 0:00');
    });
  });

  group('trade stream parsing & formatting', () {
    test('parseTradeAmountUsdc supports numeric, string, and alias keys', () {
      expect(parseTradeAmountUsdc({'usdc_amount': 0.35}), 0.35);
      expect(parseTradeAmountUsdc({'usdc_amount': '2.499999'}), 2.499999);
      expect(parseTradeAmountUsdc({'amount': 1.55}), 1.55);
      expect(parseTradeAmountUsdc({'usdcAmount': '0.01'}), 0.01);
      expect(parseTradeAmountUsdc({'usdc_amount': -1.25}), -1.25);
      expect(parseTradeAmountUsdc({'usdc_amount': null}), 0.0);
      expect(parseTradeAmountUsdc({'usdc_amount': 'not-a-number'}), 0.0);
    });

    test('formatTradeUsd preserves sub-dollar agent bets without truncating to \$0', () {
      expect(formatTradeUsd(0), '\$0');
      expect(formatTradeUsd(0.35), '\$0.35');
      expect(formatTradeUsd(2.5), '\$2.50');
      expect(formatTradeUsd(2.499999), '\$2.50');
      expect(formatTradeUsd(1.925343), '\$1.93');
      expect(formatTradeUsd(2.0), '\$2');
      expect(formatTradeUsd(-0.35), '\$0.35');
      expect(formatTradeUsd(0.005), '\$0.005');
      expect(formatTradeUsd(0.000001), '\$0.000001');
    });

    test('parseTradeSideAction handles YES, NO, SELL_YES, SELL_NO, CLAIM', () {
      final buyNo = parseTradeSideAction('NO', 0.35);
      expect(buyNo.action, 'bought');
      expect(buyNo.sideLabel, 'NO');
      expect(buyNo.isYes, false);
      expect(buyNo.isClaim, false);

      final sellNo = parseTradeSideAction('SELL_NO', 2.5);
      expect(sellNo.action, 'sold');
      expect(sellNo.sideLabel, 'NO');
      expect(sellNo.isYes, false);

      final sellYes = parseTradeSideAction('SELL_YES', 1.9);
      expect(sellYes.action, 'sold');
      expect(sellYes.sideLabel, 'YES');
      expect(sellYes.isYes, true);

      final negSell = parseTradeSideAction('YES', -1.25);
      expect(negSell.action, 'sold');
      expect(negSell.sideLabel, 'YES');
      expect(negSell.isYes, true);

      final claim = parseTradeSideAction('CLAIM', 4.0);
      expect(claim.action, 'claimed');
      expect(claim.sideLabel, 'CLAIM');
      expect(claim.isClaim, true);
    });

    test('LiveEvent.fromJson accepts snake_case backend payloads', () {
      final ev = LiveEvent.fromJson('trade', {
        'id': 'trade-1',
        'user_id': 'agent_swarm_striker',
        'side': 'NO',
        'usdc_amount': 0.35,
        'entry_price': 0.575,
        'market_id': '0xabc',
        'tx_hash': '0x123',
        'created_at': '2026-12-10T10:14:14Z',
      });
      expect(ev.userId, 'agent_swarm_striker');
      expect(ev.amount, 0.35);
      expect(ev.entryPrice, 0.575);
      expect(ev.marketId, '0xabc');
      expect(ev.txHash, '0x123');
      expect(ev.createdAt, '2026-12-10T10:14:14Z');
    });
  });
}
