// Simulates a year of study with FSRS and SM-2 and saves a chart of the
// daily review count to doc/simulation.png.
//
// Run from the package root: dart run example/compare.dart
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:srs_scheduler/srs_scheduler.dart';

const cardCount = 2000;
const days = 365;
const newCardsPerDay = 20;
const seed = 42;

SimulationResult simulate(Scheduler scheduler) => Simulator(
  scheduler: scheduler,
  cardCount: cardCount,
  days: days,
  newCardsPerDay: newCardsPerDay,
  seed: seed,
).run();

String percent(double x) => '${(x * 100).toStringAsFixed(1)}%';

void main() {
  // The two runs drawn in the chart.
  final runs = {
    'FSRS (90% target)': simulate(FsrsScheduler()),
    'SM-2': simulate(Sm2Scheduler()),
  };
  // Extra FSRS settings for the table only.
  final table = {
    ...runs,
    'FSRS, no same-day steps': simulate(
      FsrsScheduler(learningSteps: const [], relearningSteps: const []),
    ),
    'FSRS, 85% target': simulate(FsrsScheduler(desiredRetention: 0.85)),
  };

  // A Markdown table, as used in the README.
  print(
    '| | Reviews in a year | Per day | Recall at review | Average retention '
    '| Remembered at the end | Reviews per remembered card |',
  );
  print('| --- | ---: | ---: | ---: | ---: | ---: | ---: |');
  for (final MapEntry(key: name, value: r) in table.entries) {
    print(
      '| $name | ${r.totalReviews} '
      '| ${r.averageDailyReviews.toStringAsFixed(1)} '
      '| ${percent(r.reviewSuccessRate)} '
      '| ${percent(r.averageRetention)} '
      '| ${r.rememberedCards.round()} of ${r.cardsSeen} '
      '| ${r.reviewsPerRememberedCard.toStringAsFixed(1)} |',
    );
  }
  final out = File('doc/simulation.png');
  out.parent.createSync(recursive: true);
  out.writeAsBytesSync(img.encodePng(drawChart(runs)));
  print('Saved ${out.path}');
}

/// Draws a smooth 4 px line by stamping anti-aliased dots along it.
void stroke(
  img.Image image,
  double x0,
  double y0,
  double x1,
  double y1,
  img.Color color,
) {
  final length = math.sqrt(math.pow(x1 - x0, 2) + math.pow(y1 - y0, 2));
  final steps = math.max(1, (length * 2).ceil());
  for (var k = 0; k <= steps; k++) {
    final t = k / steps;
    img.fillCircle(
      image,
      x: (x0 + (x1 - x0) * t).round(),
      y: (y0 + (y1 - y0) * t).round(),
      radius: 2,
      color: color,
      antialias: true,
    );
  }
}

List<double> movingAverage(List<int> values, int window) => [
  for (var i = 0; i < values.length; i++)
    values
            .sublist(math.max(0, i - window + 1), i + 1)
            .fold(0, (a, b) => a + b) /
        (i - math.max(0, i - window + 1) + 1),
];

img.Image drawChart(Map<String, SimulationResult> runs) {
  const w = 1600, h = 900;
  const left = 110, right = 40, top = 150, bottom = 100;
  final plotW = w - left - right, plotH = h - top - bottom;
  final chart = img.Image(width: w, height: h)
    ..clear(img.ColorRgb8(255, 255, 255));
  final ink = img.ColorRgb8(30, 32, 40);
  final muted = img.ColorRgb8(110, 114, 125);
  final grid = img.ColorRgb8(232, 233, 238);
  final colors = [img.ColorRgb8(59, 111, 224), img.ColorRgb8(232, 121, 58)];
  final faint = [img.ColorRgb8(200, 214, 245), img.ColorRgb8(248, 214, 194)];

  final maxReviews = runs.values
      .expand((r) => r.dailyReviews)
      .fold(0, math.max);
  final step = maxReviews > 150 ? 50 : 20;
  final yMax = ((maxReviews / step).ceil() * step).toDouble();
  double x(int day) => left + day / (days - 1) * plotW;
  double y(num v) => top + plotH - v / yMax * plotH;

  img.drawString(
    chart,
    'Daily reviews: $cardCount cards, $newCardsPerDay new per day, $days days',
    font: img.arial24,
    x: left,
    y: 30,
    color: ink,
  );
  img.drawString(
    chart,
    'srs_scheduler Simulator, seed $seed. Thin lines: daily count; '
    'thick lines: 7-day average.',
    font: img.arial14,
    x: left,
    y: 68,
    color: muted,
  );

  for (var v = 0.0; v <= yMax; v += step) {
    img.drawLine(
      chart,
      x1: left,
      y1: y(v).round(),
      x2: w - right,
      y2: y(v).round(),
      color: grid,
    );
    final label = v.toInt().toString();
    img.drawString(
      chart,
      label,
      font: img.arial14,
      x: left - 14 - label.length * 8,
      y: y(v).round() - 8,
      color: muted,
    );
  }
  for (var d = 0; d < days; d += 30) {
    img.drawLine(
      chart,
      x1: x(d).round(),
      y1: top,
      x2: x(d).round(),
      y2: top + plotH,
      color: grid,
    );
    img.drawString(
      chart,
      'day ${d + 1}',
      font: img.arial14,
      x: x(d).round() - 18,
      y: top + plotH + 12,
      color: muted,
    );
  }
  img.drawLine(
    chart,
    x1: left,
    y1: top + plotH,
    x2: w - right,
    y2: top + plotH,
    color: muted,
    thickness: 2,
  );

  var i = 0;
  for (final r in runs.values) {
    final raw = r.dailyReviews;
    for (var d = 1; d < raw.length; d++) {
      img.drawLine(
        chart,
        x1: x(d - 1).round(),
        y1: y(raw[d - 1]).round(),
        x2: x(d).round(),
        y2: y(raw[d]).round(),
        color: faint[i],
        antialias: true,
      );
    }
    i++;
  }
  i = 0;
  for (final MapEntry(key: name, value: r) in runs.entries) {
    final avg = movingAverage(r.dailyReviews, 7);
    for (var d = 1; d < avg.length; d++) {
      stroke(chart, x(d - 1), y(avg[d - 1]), x(d), y(avg[d]), colors[i]);
    }
    const ly = 100;
    final lx = left + i * 700;
    img.fillRect(
      chart,
      x1: lx,
      y1: ly + 6,
      x2: lx + 28,
      y2: ly + 12,
      color: colors[i],
    );
    img.drawString(
      chart,
      '$name: ${r.totalReviews} reviews, '
      '${(r.averageRetention * 100).toStringAsFixed(1)}% average retention',
      font: img.arial14,
      x: lx + 38,
      y: ly,
      color: ink,
    );
    i++;
  }
  img.drawString(
    chart,
    'reviews',
    font: img.arial14,
    x: 20,
    y: top - 30,
    color: muted,
  );
  return chart;
}
