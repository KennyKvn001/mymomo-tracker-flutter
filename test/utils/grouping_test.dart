import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/utils/grouping.dart';

void main() {
  test('heatLevels ranks days into four shades, ignoring empty days', () {
    expect(
      heatLevels({'a': 100, 'b': 200, 'c': 300, 'd': 400, 'none': 0}),
      {'a': 1, 'b': 2, 'c': 3, 'd': 4},
    );
  });

  test('heatLevels does not let one huge day wash out the rest', () {
    final levels = heatLevels({'small': 500, 'medium': 900, 'huge': 1e6});
    expect(levels['huge'], 4);
    expect(levels['medium'], 3);
    expect(levels['small'], greaterThan(0));
  });

  test('a single day with money is the darkest shade', () {
    expect(heatLevels({'only': 1.0}), {'only': 4});
  });
}
