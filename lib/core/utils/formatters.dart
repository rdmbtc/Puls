/// Shared formatting helpers used across the app.
///
/// These were previously re-implemented as private `_ago`, `_fmt`,
/// `_formatShares`, `_formatTime`, etc. methods in many widgets. Keeping them
/// here avoids drift between the copies and gives us one place to test.
library;

/// Relative time with an " ago" suffix, e.g. "just now", "5m ago", "3h ago",
/// "2d ago".
///
/// The input is normalised to local time so callers can pass UTC timestamps.
String timeAgo(DateTime time, {String justNow = 'just now'}) {
  final d = DateTime.now().difference(time.toLocal());
  if (d.inMinutes < 1) return justNow;
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// Compact relative time without the " ago" suffix, e.g. "now", "5m", "3h",
/// "2d" (and "1y" when [includeYears] is set).
///
/// When [includeSeconds] is set, durations under a minute render as "12s"
/// instead of [justNow].
String timeAgoShort(
  DateTime time, {
  String justNow = 'now',
  bool includeSeconds = false,
  bool includeYears = false,
}) {
  final d = DateTime.now().difference(time.toLocal());
  if (includeSeconds && d.inSeconds < 60) return '${d.inSeconds}s';
  if (d.inMinutes < 1) return justNow;
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (includeYears && d.inDays >= 365) return '${d.inDays ~/ 365}y';
  return '${d.inDays}d';
}

/// Formats an integer with thousands separators, e.g. 1234567 -> "1.2M".
String withThousands(int value) {
  final absValue = value.abs();
  if (absValue >= 1000000) {
    final formatted = (absValue / 1000000).toStringAsFixed(1);
    final str = trimTrailingZeros(formatted);
    return value < 0 ? '-${str}M' : '${str}M';
  }
  final negative = value < 0;
  final s = absValue.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return negative ? '-$b' : b.toString();
}

/// Compact USD amount, e.g. "$1.2M", "$34K", "$120".
///
/// When [dashForZero] is set, non-positive values render as "—".
String compactUsd(double v, {bool dashForZero = false}) {
  if (dashForZero && v <= 0) return '—';
  if (v >= 1e6) return '\$${(v / 1e6).toStringAsFixed(1)}M';
  if (v >= 1e3) return '\$${(v / 1e3).toStringAsFixed(0)}K';
  return '\$${v.toStringAsFixed(0)}';
}

/// Formats a probability or price (0.0 to 1.0) as cents, e.g. 0.62 -> "62¢".
String formatCents(double value) {
  return '${(value * 100).round()}¢';
}

/// Removes trailing zeros (and a dangling decimal point) from a fixed-decimal
/// string, e.g. "1.2500" -> "1.25", "3.0" -> "3".
String trimTrailingZeros(String value) {
  var str = value;
  while (str.contains('.') && (str.endsWith('0') || str.endsWith('.'))) {
    if (str.endsWith('.')) {
      str = str.substring(0, str.length - 1);
      break;
    }
    str = str.substring(0, str.length - 1);
  }
  return str;
}

/// Short local date/time, e.g. "7/10 14:05". Returns an empty string when the
/// input cannot be parsed.
String formatShortDateTime(String iso) {
  try {
    final dt = DateTime.parse(iso).toLocal();
    return '${dt.day}/${dt.month} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';
  } catch (_) {
    return '';
  }
}

/// Parses a trade's signed USDC amount from any backend payload shape
/// (`usdc_amount`, `amount`, or `usdcAmount`, numeric or string).
/// Returns 0.0 when missing or invalid.
double parseTradeAmountUsdc(Map<String, dynamic> json) {
  final raw = json['usdc_amount'] ?? json['amount'] ?? json['usdcAmount'];
  if (raw == null) return 0.0;
  final parsed = raw is num
      ? raw.toDouble()
      : double.tryParse(raw.toString().trim());
  if (parsed == null || !parsed.isFinite) return 0.0;
  return parsed;
}

/// Formats a USDC trade amount for live feed rows without truncating sub-$1
/// agent bets to "$0":
///   0 -> "$0"
///   0.005 -> "$0.005"
///   0.35 -> "$0.35"
///   2.499999 -> "$2.50"
///   2.0 -> "$2"
String formatTradeUsd(double amount) {
  final v = amount.isFinite ? amount.abs() : 0.0;
  if (v == 0) return '\$0';
  if (v < 0.0001) return '\$${trimTrailingZeros(v.toStringAsFixed(6))}';
  if (v < 0.01) return '\$${trimTrailingZeros(v.toStringAsFixed(4))}';
  if ((v - v.roundToDouble()).abs() < 1e-6) return '\$${v.round()}';
  return '\$${v.toStringAsFixed(2)}';
}

/// Normalizes trade side strings (`YES`, `NO`, `SELL_YES`, `SELL_NO`, `CLAIM`)
/// and signed amounts into UI action + badge metadata.
({String action, String sideLabel, bool isYes, bool isClaim})
    parseTradeSideAction(String? rawSide, double signedAmount) {
  final side = (rawSide ?? 'YES').trim().toUpperCase();
  final isClaim = side == 'CLAIM';
  final isSell = !isClaim && (side.startsWith('SELL_') || signedAmount < 0);
  final isYes = side == 'YES' || side == 'SELL_YES';
  final action = isClaim ? 'claimed' : (isSell ? 'sold' : 'bought');
  final sideLabel = isClaim ? 'CLAIM' : (isYes ? 'YES' : 'NO');
  return (action: action, sideLabel: sideLabel, isYes: isYes, isClaim: isClaim);
}
