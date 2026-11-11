/// Rounds exact fractions `numerators[i] / denominator` to whole numbers
/// so that they add up to exactly [total].
///
/// Everyone first gets the whole part of their fraction. The units left
/// over go one each to the biggest remainders. Ties go to whoever comes
/// first in the list.
///
/// The exact fractions must already add up to [total], i.e.
/// `sum(numerators) == total * denominator`.
List<int> roundLargestRemainder(
  List<int> numerators,
  int denominator,
  int total,
) {
  if (denominator <= 0) {
    throw ArgumentError.value(denominator, 'denominator', 'must be > 0');
  }
  final numeratorSum = numerators.fold(0, (a, b) => a + b);
  if (numeratorSum != total * denominator) {
    throw ArgumentError(
      'The fractions add up to $numeratorSum/$denominator, '
      'not $total.',
    );
  }

  // floorDiv/floorMod so this also works for negative numerators.
  final rounded = [for (final n in numerators) _floorDiv(n, denominator)];
  final remainders = [
    for (var i = 0; i < numerators.length; i++)
      numerators[i] - rounded[i] * denominator,
  ];

  var leftOver = total - rounded.fold(0, (a, b) => a + b);
  final order = List.generate(numerators.length, (i) => i)
    ..sort((a, b) {
      final byRemainder = remainders[b].compareTo(remainders[a]);
      return byRemainder != 0 ? byRemainder : a.compareTo(b);
    });

  for (final i in order) {
    if (leftOver == 0) break;
    rounded[i]++;
    leftOver--;
  }
  return rounded;
}

int _floorDiv(int a, int b) {
  final q = a ~/ b;
  return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
}
