import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:srs_scheduler/src/card.dart';
import 'package:srs_scheduler/src/card_state.dart';
import 'package:srs_scheduler/src/fsrs.dart';
import 'package:srs_scheduler/src/rating.dart';
import 'package:srs_scheduler/src/scheduler.dart';
import 'package:srs_scheduler/src/util.dart';
import 'package:test/test.dart';

/// py-fsrs states: 1 = Learning, 2 = Review, 3 = Relearning.
const _states = {
  1: CardState.learning,
  2: CardState.review,
  3: CardState.relearning,
};

FsrsScheduler _schedulerFor(Map<String, Object?> config) => FsrsScheduler(
  parameters: config['parameters'] == null
      ? FsrsScheduler.defaultParameters
      : [for (final p in config['parameters'] as List) (p as num).toDouble()],
  desiredRetention: (config['desired_retention'] as num?)?.toDouble() ?? 0.9,
  learningSteps: [
    for (final s in (config['learning_steps'] as List?) ?? [60, 600])
      Duration(seconds: s as int),
  ],
  relearningSteps: [
    for (final s in (config['relearning_steps'] as List?) ?? [600])
      Duration(seconds: s as int),
  ],
  maximumInterval: (config['maximum_interval'] as int?) ?? 36500,
  enableFuzzing: false,
);

void main() {
  final t0 = DateTime.utc(2024, 1, 1, 9);

  group('matches py-fsrs reference output', () {
    final fixture =
        jsonDecode(File('test/fixtures/fsrs_reference.json').readAsStringSync())
            as Map<String, Object?>;
    for (final c in (fixture['cases'] as List).cast<Map<String, Object?>>()) {
      test(c['name'], () {
        final scheduler = _schedulerFor(c['config'] as Map<String, Object?>);
        var card = Card(id: '1', due: DateTime.parse(c['start'] as String));
        final steps = (c['steps'] as List).cast<Map<String, Object?>>();
        for (var i = 0; i < steps.length; i++) {
          final s = steps[i];
          final when = DateTime.parse(s['review'] as String);
          final rating = Rating.fromValue(s['rating'] as int);
          (card, _) = scheduler.review(card, rating, when);
          final where = '${c['name']}, review ${i + 1} (${rating.name})';
          expect(card.state, _states[s['state']], reason: where);
          expect(card.step, s['step'], reason: where);
          expect(
            card.stability,
            closeTo((s['stability'] as num).toDouble(), 1e-9),
            reason: where,
          );
          expect(
            card.difficulty,
            closeTo((s['difficulty'] as num).toDouble(), 1e-9),
            reason: where,
          );
          expect(card.due, DateTime.parse(s['due'] as String), reason: where);
          expect(card.lastReview, when.toUtc(), reason: where);
          expect(
            scheduler.retrievability(card, card.due),
            closeTo((s['retrievability_at_due'] as num).toDouble(), 1e-9),
            reason: where,
          );
        }
      });
    }
  });

  group('FsrsScheduler', () {
    final fsrs = FsrsScheduler(enableFuzzing: false);

    test('new cards start in learning steps', () {
      final card = Card.create(id: 'n', now: t0);
      final preview = fsrs.preview(card, t0);
      expect(preview[Rating.again]!.due, t0.add(const Duration(minutes: 1)));
      expect(
        preview[Rating.hard]!.due,
        t0.add(const Duration(minutes: 5, seconds: 30)),
      );
      expect(preview[Rating.good]!.due, t0.add(const Duration(minutes: 10)));
      expect(preview[Rating.easy]!.state, CardState.review);
      expect(preview[Rating.easy]!.due.difference(t0).inDays, greaterThan(5));
      for (final c in preview.values) {
        expect(c.reps, 1);
        expect(c.id, 'n');
      }
    });

    test('returns a log describing the review', () {
      final (card, log) = fsrs.review(
        Card.create(id: 'x', now: t0),
        Rating.good,
        t0,
      );
      expect(log.cardId, 'x');
      expect(log.rating, Rating.good);
      expect(log.stateBefore, CardState.newCard);
      expect(log.stateAfter, CardState.learning);
      expect(log.elapsedDays, isNull);
      expect(log.interval, const Duration(minutes: 10));
      expect(card.due, t0.add(log.interval));
      final (_, log2) = fsrs.review(
        card,
        Rating.good,
        card.due.add(const Duration(days: 2)),
      );
      expect(log2.elapsedDays, 2);
    });

    test('repeated again keeps a card in short steps and stays bounded', () {
      var card = Card.create(now: t0);
      var now = t0;
      for (var i = 0; i < 4; i++) {
        (card, _) = fsrs.review(card, Rating.good, now);
        now = card.due;
      }
      expect(card.state, CardState.review);
      for (var i = 0; i < 30; i++) {
        (card, _) = fsrs.review(card, Rating.again, now);
        expect(card.state, CardState.relearning);
        expect(card.due.difference(now), const Duration(minutes: 10));
        now = card.due;
        (card, _) = fsrs.review(card, Rating.good, now);
        now = card.due;
        expect(card.stability, greaterThanOrEqualTo(0.001));
        expect(card.difficulty, inInclusiveRange(1, 10));
      }
      expect(card.lapses, 30);
      expect(card.difficulty, closeTo(10, 0.5));
      expect(card.due.difference(now).inDays, lessThanOrEqualTo(2));
    });

    test('again in learning never counts as a lapse', () {
      var card = Card.create(now: t0);
      for (var i = 0; i < 5; i++) {
        (card, _) = fsrs.review(card, Rating.again, card.due);
      }
      expect(card.lapses, 0);
      expect(card.reps, 5);
      expect(card.state, CardState.learning);
      // Mean reversion keeps difficulty just under the maximum.
      expect(card.difficulty, closeTo(10, 0.1));
    });

    test('very long intervals are capped at maximumInterval', () {
      final capped = FsrsScheduler(maximumInterval: 180, enableFuzzing: false);
      var card = Card.create(now: t0);
      for (var i = 0; i < 25; i++) {
        (card, _) = capped.review(card, Rating.easy, card.due);
      }
      expect(card.due.difference(card.lastReview!).inDays, 180);
      expect(card.stability, greaterThan(10000));
      expect(capped.nextIntervalDays(1e9), 180);
      expect(fsrs.nextIntervalDays(1e9), 36500);
      expect(fsrs.nextIntervalDays(0.001), 1);
    });

    test('late reviews grow stability more than on-time ones', () {
      var card = Card.create(now: t0);
      (card, _) = fsrs.review(card, Rating.easy, t0);
      final (onTime, _) = fsrs.review(card, Rating.good, card.due);
      final (late, _) = fsrs.review(
        card,
        Rating.good,
        card.due.add(const Duration(days: 60)),
      );
      expect(late.stability, greaterThan(onTime.stability!));
      expect(
        fsrs.retrievability(card, card.due.add(const Duration(days: 60))),
        lessThan(0.9),
      );
      // A forgotten long-overdue card still gets a sane, short interval.
      final (lapsed, _) = fsrs.review(
        card,
        Rating.again,
        card.due.add(const Duration(days: 3000)),
      );
      expect(lapsed.state, CardState.relearning);
      expect(lapsed.stability, lessThan(card.stability!));
    });

    test(
      'retrievability is 1 right after review and decays to 0.9 at stability',
      () {
        var card = Card.create(now: t0);
        (card, _) = fsrs.review(card, Rating.easy, t0);
        expect(fsrs.retrievability(card, t0), 1);
        expect(fsrs.retrievability(Card.create(now: t0), t0), 0);
        final s = card.stability!;
        final at = t0.add(Duration(days: s.round()));
        expect(fsrs.retrievability(card, at), closeTo(0.9, 0.01));
        // Times before the last review count as zero elapsed days.
        expect(
          fsrs.retrievability(card, t0.subtract(const Duration(days: 9))),
          1,
        );
      },
    );

    test('higher desired retention gives shorter intervals', () {
      final strict = FsrsScheduler(
        desiredRetention: 0.97,
        enableFuzzing: false,
      );
      final loose = FsrsScheduler(desiredRetention: 0.8, enableFuzzing: false);
      expect(strict.nextIntervalDays(50), lessThan(fsrs.nextIntervalDays(50)));
      expect(
        loose.nextIntervalDays(50),
        greaterThan(fsrs.nextIntervalDays(50)),
      );
      expect(fsrs.nextIntervalDays(50), 50);
    });

    test('accepts non-UTC times', () {
      final local = DateTime(2024, 3, 1, 8);
      final (card, log) = fsrs.review(
        Card.create(now: local),
        Rating.easy,
        local,
      );
      expect(card.lastReview, local.toUtc());
      expect(log.reviewedAt.isUtc, isTrue);
    });

    test('a step index beyond the configured steps graduates the card', () {
      final card = Card(
        due: t0,
        state: CardState.learning,
        step: 5,
        stability: 2,
        difficulty: 5,
      );
      final (next, _) = fsrs.review(card, Rating.hard, t0);
      expect(next.state, CardState.review);
      final (again, _) = fsrs.review(card, Rating.again, t0);
      expect(again.step, 0);
      expect(again.state, CardState.learning);
    });

    test('relearning hard on the first of two steps waits the average', () {
      final two = FsrsScheduler(
        relearningSteps: const [Duration(minutes: 10), Duration(hours: 1)],
        enableFuzzing: false,
      );
      final card = Card(
        due: t0,
        state: CardState.relearning,
        step: 0,
        stability: 1,
        difficulty: 5,
        lastReview: t0,
      );
      final (next, _) = two.review(card, Rating.hard, t0);
      expect(next.due.difference(t0), const Duration(minutes: 35));
      final (onStep1, _) = two.review(card.copyWith(step: 1), Rating.hard, t0);
      expect(onStep1.due.difference(t0), const Duration(hours: 1));
      final (good, _) = two.review(card, Rating.good, t0);
      expect(good.step, 1);
      final (easy, _) = two.review(card, Rating.easy, t0);
      expect(easy.state, CardState.review);
    });

    test('validates settings', () {
      expect(
        () => FsrsScheduler(parameters: const [1, 2, 3]),
        throwsArgumentError,
      );
      final bad = [...FsrsScheduler.defaultParameters]..[4] = 20;
      expect(() => FsrsScheduler(parameters: bad), throwsArgumentError);
      expect(() => FsrsScheduler(desiredRetention: 1), throwsArgumentError);
      expect(() => FsrsScheduler(desiredRetention: 0), throwsArgumentError);
      expect(() => FsrsScheduler(maximumInterval: 0), throwsArgumentError);
      expect(
        () => FsrsScheduler(learningSteps: const [Duration.zero]),
        throwsArgumentError,
      );
    });

    test('round-trips through JSON', () {
      final custom = FsrsScheduler(
        desiredRetention: 0.85,
        learningSteps: const [Duration(minutes: 5)],
        relearningSteps: const [],
        maximumInterval: 1000,
        enableFuzzing: false,
      );
      final json =
          jsonDecode(jsonEncode(custom.toJson())) as Map<String, Object?>;
      final restored = Scheduler.fromJson(json) as FsrsScheduler;
      expect(restored.toJson(), custom.toJson());
      expect(restored.algorithm, 'fsrs');
      expect(
        () => Scheduler.fromJson({'algorithm': 'leitner'}),
        throwsFormatException,
      );
      expect(
        () => FsrsScheduler.fromJson({
          ...json,
          'learningSteps': ['1m'],
        }),
        throwsFormatException,
      );
      expect(
        () => FsrsScheduler.fromJson({
          ...json,
          'parameters': ['x'],
        }),
        throwsFormatException,
      );
    });
  });

  group('fuzzing', () {
    final fuzzy = FsrsScheduler();
    final plain = FsrsScheduler(enableFuzzing: false);

    test('keeps intervals within the fuzz range and is reproducible', () {
      final spread = <int>{};
      for (var i = 0; i < 200; i++) {
        final card = Card(
          id: 'card-$i',
          due: t0,
          state: CardState.review,
          stability: 40,
          difficulty: 5,
          lastReview: t0.subtract(const Duration(days: 40)),
        );
        final (a, _) = fuzzy.review(card, Rating.good, t0);
        final (b, _) = fuzzy.review(card, Rating.good, t0);
        expect(a, b);
        final (unfuzzed, _) = plain.review(card, Rating.good, t0);
        final base = unfuzzed.due.difference(t0).inDays;
        final (lo, hi) = fuzzy.fuzzRange(base);
        final days = a.due.difference(t0).inDays;
        expect(days, inInclusiveRange(lo, hi));
        spread.add(days);
      }
      expect(spread.length, greaterThan(3));
    });

    test('leaves short intervals and learning steps alone', () {
      final card = Card.create(id: 'f', now: t0);
      expect(
        fuzzy.review(card, Rating.good, t0).$1,
        plain.review(card, Rating.good, t0).$1,
      );
      expect(fuzzy.fuzzRange(3), (2, 4));
      final review = Card(
        id: 'g',
        due: t0,
        state: CardState.review,
        stability: 1,
        difficulty: 5,
        lastReview: t0.subtract(const Duration(days: 1)),
      );
      expect(
        fuzzy.review(review, Rating.hard, t0).$1.due,
        plain.review(review, Rating.hard, t0).$1.due,
      );
    });

    test('fuzz ranges match the reference formula', () {
      expect(fuzzy.fuzzRange(10), (8, 12));
      expect(fuzzy.fuzzRange(100), (93, 107));
      final small = FsrsScheduler(maximumInterval: 100);
      expect(small.fuzzRange(100), (93, 100));
    });
  });

  group('roundHalfEven', () {
    test('rounds like Python', () {
      expect([0.5, 1.5, 2.5, 2.4, 2.6, -0.5].map(roundHalfEven), [
        0,
        2,
        2,
        2,
        3,
        0,
      ]);
    });

    test('wholeDaysBetween floors like timedelta.days', () {
      expect(wholeDaysBetween(t0, t0.add(const Duration(hours: 47))), 1);
      expect(wholeDaysBetween(t0, t0.subtract(const Duration(hours: 1))), -1);
      expect(math.max(0, wholeDaysBetween(t0, t0)), 0);
    });
  });
}
