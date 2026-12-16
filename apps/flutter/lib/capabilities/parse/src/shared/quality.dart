abstract interface class QualityCandidate {
  int? get width;
  int? get height;
}

int shortSide({int? width, int? height}) {
  final w = width ?? 0;
  final h = height ?? 0;
  if (w > 0 && h > 0) return w < h ? w : h;
  return w > h ? w : h;
}

({int min, int max})? qualityRange(List<({int? width, int? height})> items) {
  final sides = items
      .map((item) => shortSide(width: item.width, height: item.height))
      .where((side) => side > 0)
      .toList();
  if (sides.isEmpty) return null;
  var min = sides.first;
  var max = sides.first;
  for (final side in sides.skip(1)) {
    if (side < min) min = side;
    if (side > max) max = side;
  }
  return (min: min, max: max);
}

/// 过滤掉高于上限的候选；没有低于上限的候选时退回最低档，尽量保证能下载。
List<T> filterByMaxHeight<T>(
  List<T> items,
  int? maxHeight,
  ({int? width, int? height}) Function(T item) sizeOf,
) {
  if (maxHeight == null || maxHeight <= 0 || items.isEmpty) return items;

  final capped = items.where((item) {
    final size = sizeOf(item);
    final side = shortSide(width: size.width, height: size.height);
    return side > 0 && side <= maxHeight;
  }).toList();
  if (capped.isNotEmpty) return capped;

  final known = items.where((item) {
    final size = sizeOf(item);
    return shortSide(width: size.width, height: size.height) > 0;
  }).toList();
  if (known.isEmpty) return items;

  var minSide = shortSide(
    width: sizeOf(known.first).width,
    height: sizeOf(known.first).height,
  );
  for (final item in known.skip(1)) {
    final size = sizeOf(item);
    final side = shortSide(width: size.width, height: size.height);
    if (side < minSide) minSide = side;
  }
  return known.where((item) {
    final size = sizeOf(item);
    return shortSide(width: size.width, height: size.height) == minSide;
  }).toList();
}
