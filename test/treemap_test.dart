import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hamstapp/utils/treemap.dart';

void main() {
  test('each tile gets a proportional area without overlap', () {
    const weights = [620, 240, 150, 60, 15, 3, 1];
    final total = weights.reduce((a, b) => a + b);
    for (final size in [const Size(360, 640), const Size(880, 350)]) {
      final cells = layoutTreemap(weights, Offset.zero & size);
      expect(cells, hasLength(weights.length));
      for (var i = 0; i < cells.length; i++) {
        final rect = cells[i];
        expect(rect.isEmpty, isFalse);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width + 0.000001));
        expect(rect.bottom, lessThanOrEqualTo(size.height + 0.000001));
        expect(
          rect.width * rect.height,
          closeTo(size.width * size.height * weights[i] / total, 0.000001),
        );
        for (final other in cells.take(i)) {
          final overlap = rect.intersect(other);
          if (!overlap.isEmpty) {
            expect(overlap.width * overlap.height, lessThan(0.000001));
          }
        }
      }
    }
  });
}
