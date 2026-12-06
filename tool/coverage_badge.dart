// Reads coverage/lcov.info, prints the line coverage, writes an SVG badge
// and fails if coverage is below the minimum.
//
//   dart run coverage:test_with_coverage
//   dart run tool/coverage_badge.dart [badge.svg] [--min=90]
import 'dart:io';

void main(List<String> args) {
  final out = args.firstWhere((a) => !a.startsWith('--'), orElse: () => '');
  final minArg = args.firstWhere(
    (a) => a.startsWith('--min='),
    orElse: () => '--min=90',
  );
  final minimum = double.parse(minArg.substring(6));

  var found = 0, hit = 0;
  for (final line in File('coverage/lcov.info').readAsLinesSync()) {
    if (line.startsWith('LF:')) found += int.parse(line.substring(3));
    if (line.startsWith('LH:')) hit += int.parse(line.substring(3));
  }
  final percent = found == 0 ? 0.0 : hit * 100 / found;
  final label = '${percent.toStringAsFixed(1)}%';
  stdout.writeln('Line coverage: $label ($hit of $found lines)');

  if (out.isNotEmpty) {
    final color = percent >= 90
        ? '#2ea44f'
        : percent >= 75
        ? '#dbab09'
        : '#d73a49';
    File(out).writeAsStringSync(_badge('coverage', label, color));
  }
  if (percent < minimum) {
    stderr.writeln('Coverage $label is below the minimum of $minimum%.');
    exit(1);
  }
}

String _badge(String left, String right, String color) {
  // Approximate text widths for the 11px Verdana used by badges.
  int width(String s) => 10 + s.length * 7;
  final lw = width(left), rw = width(right);
  return '''
<svg xmlns="http://www.w3.org/2000/svg" width="${lw + rw}" height="20" role="img" aria-label="$left: $right">
  <linearGradient id="s" x2="0" y2="100%"><stop offset="0" stop-color="#bbb" stop-opacity=".1"/><stop offset="1" stop-opacity=".1"/></linearGradient>
  <clipPath id="r"><rect width="${lw + rw}" height="20" rx="3" fill="#fff"/></clipPath>
  <g clip-path="url(#r)">
    <rect width="$lw" height="20" fill="#555"/>
    <rect x="$lw" width="$rw" height="20" fill="$color"/>
    <rect width="${lw + rw}" height="20" fill="url(#s)"/>
  </g>
  <g fill="#fff" text-anchor="middle" font-family="Verdana,Geneva,DejaVu Sans,sans-serif" font-size="11">
    <text x="${lw / 2}" y="14">$left</text>
    <text x="${lw + rw / 2}" y="14">$right</text>
  </g>
</svg>
''';
}
