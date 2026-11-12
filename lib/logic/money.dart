/// An amount of money in Egyptian pounds, stored as whole piastres
/// (1 EGP = 100 piastres). Never use double for money.
class Money implements Comparable<Money> {
  const Money(this.piastres);

  /// Money from whole pounds, e.g. `Money.egp(780)`.
  const Money.egp(int pounds) : piastres = pounds * 100;

  static const zero = Money(0);

  final int piastres;

  bool get isZero => piastres == 0;
  bool get isNegative => piastres < 0;
  bool get isPositive => piastres > 0;

  /// True when there are no loose piastres (e.g. 780.00 EGP).
  bool get isWholePounds => piastres % 100 == 0;

  Money operator +(Money other) => Money(piastres + other.piastres);
  Money operator -(Money other) => Money(piastres - other.piastres);
  Money operator -() => Money(-piastres);
  Money operator *(int factor) => Money(piastres * factor);

  bool operator <(Money other) => piastres < other.piastres;
  bool operator <=(Money other) => piastres <= other.piastres;
  bool operator >(Money other) => piastres > other.piastres;
  bool operator >=(Money other) => piastres >= other.piastres;

  static Money sum(Iterable<Money> amounts) =>
      amounts.fold(Money.zero, (total, amount) => total + amount);

  /// "780 EGP", "2,333 EGP", "−400 EGP" (true minus sign), "12.50 EGP".
  String format() => '${formatNumber()} EGP';

  /// The number without "EGP": "2,333", "−400", "12.50".
  String formatNumber() {
    final sign = piastres < 0 ? '−' : '';
    final abs = piastres.abs();
    final pounds = _withThousands(abs ~/ 100);
    final rest = abs % 100;
    final decimals = rest == 0 ? '' : '.${rest.toString().padLeft(2, '0')}';
    return '$sign$pounds$decimals';
  }

  static String _withThousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  @override
  int compareTo(Money other) => piastres.compareTo(other.piastres);

  @override
  bool operator ==(Object other) =>
      other is Money && other.piastres == piastres;

  @override
  int get hashCode => piastres.hashCode;

  @override
  String toString() => format();
}
