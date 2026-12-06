/// Rounds half to even, like Python's `round()`, which the FSRS reference
/// implementation uses for intervals.
int roundHalfEven(double x) {
  final floor = x.floorToDouble();
  final diff = x - floor;
  if (diff < 0.5) return floor.toInt();
  if (diff > 0.5) return floor.toInt() + 1;
  final f = floor.toInt();
  return f.isEven ? f : f + 1;
}

/// Whole days from [from] to [to], rounded down (negative if [to] is
/// earlier), like Python's `timedelta.days`.
int wholeDaysBetween(DateTime from, DateTime to) {
  const microsPerDay = Duration.microsecondsPerDay;
  final micros = to.difference(from).inMicroseconds;
  return (micros / microsPerDay).floor();
}

/// [d] multiplied by [factor], to the nearest microsecond.
Duration scaleDuration(Duration d, double factor) =>
    Duration(microseconds: (d.inMicroseconds * factor).round());

/// A 31-bit FNV-1a hash of [s], stable across runs and platforms.
int stableHash(String s) {
  var h = 0x811c9dc5;
  for (final unit in s.codeUnits) {
    h ^= unit;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}
