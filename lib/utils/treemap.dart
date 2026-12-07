import 'dart:math' as math;
import 'dart:ui';

/// Squarified treemap. Positive weights are given in display order (typically
/// largest first). Each output rectangle represents its share of the bounds.
List<Rect> layoutTreemap(List<int> weights, Rect bounds) {
  if (weights.isEmpty || bounds.isEmpty) return const [];
  assert(weights.every((weight) => weight > 0));
  final total = weights.reduce((a, b) => a + b);
  final area = bounds.width * bounds.height;
  final areas = weights.map((weight) => area * (weight / total)).toList();

  final cells = <Rect>[];
  var available = bounds;
  var start = 0;
  while (start < areas.length) {
    final vertical = available.width >= available.height;
    final side = vertical ? available.height : available.width;
    var end = start + 1;
    var sum = areas[start];
    var smallest = sum;
    var largest = sum;

    double worst(double rowArea, double minArea, double maxArea) {
      final edge = side * side;
      final squaredArea = rowArea * rowArea;
      return math.max(
        edge * maxArea / squaredArea,
        squaredArea / (edge * minArea),
      );
    }

    var ratio = worst(sum, smallest, largest);
    while (end < areas.length) {
      final next = areas[end];
      final minArea = math.min(smallest, next);
      final maxArea = math.max(largest, next);
      final nextRatio = worst(sum + next, minArea, maxArea);
      if (nextRatio > ratio) break;
      sum += next;
      smallest = minArea;
      largest = maxArea;
      ratio = nextRatio;
      end++;
    }

    final thickness = end == areas.length
        ? (vertical ? available.width : available.height)
        : sum / side;
    final rowStart = vertical ? available.top : available.left;
    final rowEnd = rowStart + side;
    var offset = rowStart;
    for (var i = start; i < end; i++) {
      final edge = i == end - 1 ? rowEnd : offset + side * areas[i] / sum;
      cells.add(
        vertical
            ? Rect.fromLTRB(
                available.left,
                offset,
                available.left + thickness,
                edge,
              )
            : Rect.fromLTRB(
                offset,
                available.top,
                edge,
                available.top + thickness,
              ),
      );
      offset = edge;
    }
    available = vertical
        ? Rect.fromLTRB(
            available.left + thickness,
            available.top,
            available.right,
            available.bottom,
          )
        : Rect.fromLTRB(
            available.left,
            available.top + thickness,
            available.right,
            available.bottom,
          );
    start = end;
  }
  return cells;
}
