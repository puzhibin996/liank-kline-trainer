String two(int v) => v.toString().padLeft(2, '0');

String fmtPrice(double v) => v.toStringAsFixed(2);

String fmtPct(double v, {int digits = 2, bool sign = true}) {
  final s = (v * 100).toStringAsFixed(digits);
  if (!sign) return '$s%';
  return '${v > 0 ? '+' : ''}$s%';
}

/// 格式化以百分比数值存储的数据，例如 2.35 输出为 +2.35%。
String fmtPercent(double v, {int digits = 2, bool sign = true}) {
  final s = v.toStringAsFixed(digits);
  if (!sign) return '$s%';
  return '${v > 0 ? '+' : ''}$s%';
}

String fmtMoney(double v, {int digits = 0}) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(digits).split('.');
  final buf = StringBuffer();
  final intPart = parts[0];
  for (int i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
    buf.write(intPart[i]);
  }
  final body = parts.length > 1 ? '$buf.${parts[1]}' : buf.toString();
  return '${neg ? '-' : ''}$body';
}

String fmtCompact(double v) {
  final a = v.abs();
  if (a >= 100000000) return '${(v / 100000000).toStringAsFixed(2)}亿';
  if (a >= 10000) {
    return '${(v / 10000).toStringAsFixed(a >= 1000000 ? 0 : 1)}万';
  }
  return v.toStringAsFixed(0);
}

String fmtDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String fmtDateShort(DateTime d) => '${two(d.month)}/${two(d.day)}';
String fmtTime(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String fmtDateTime(DateTime d) =>
    '${fmtDate(d)} ${two(d.hour)}:${two(d.minute)}';
