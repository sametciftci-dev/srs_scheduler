import 'dart:convert';

import 'package:srs_scheduler/src/card.dart';
import 'package:srs_scheduler/src/card_state.dart';
import 'package:srs_scheduler/src/fsrs.dart';
import 'package:srs_scheduler/src/rating.dart';
import 'package:srs_scheduler/src/review_log.dart';
import 'package:srs_scheduler/src/scheduler.dart';
import 'package:srs_scheduler/src/sm2.dart';
import 'package:test/test.dart';

/// Reviews a new card on time with [ratings] and returns the intervals in
/// days and the ease factor after each review.
(List<int>, List<double>) run(Scheduler s, List<Rating> ratings) {
  var card = Card.create(now: DateTime.utc(2024));
  final intervals = <int>[];
  final eases = <double>[];
  for (final r in ratings) {
    final (next, log) = s.review(card, r, card.due);
    intervals.add(log.interval.inDays);
    eases.add(next.difficulty!);
    card = next;
  }
  return (intervals, eases);
}

void main() {
  final sm2 = Sm2Scheduler();
  final t0 = DateTime.utc(2024, 1, 1);

  // Expected values are worked out by hand from the published SM-2
  // algorithm: I(1) = 1, I(2) = 6, I(n) = I(n-1) * EF, and
  // EF' = EF + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)), EF >= 1.3.
  group('matches the published SM-2 algorithm', () {
    test('good (q = 4) keeps the ease at 2.5', () {
      final (intervals, eases) = run(sm2, List.filled(5, Rating.good));
      expect(intervals, [1, 6, 15, 38, 95]);
      expect(eases, everyElement(closeTo(2.5, 1e-9)));
    });

    test('easy (q = 5) raises the ease by 0.1 each time', () {
      final (intervals, eases) = run(sm2, List.filled(4, Rating.easy));
      expect(intervals, [1, 6, 16, 45]);
      expect(eases.last, closeTo(2.9, 1e-9));
    });

    test('hard (q = 3) lowers the ease by 0.14 down to 1.3', () {
      final (intervals, eases) = run(sm2, List.filled(10, Rating.hard));
      expect(intervals, [1, 6, 13, 27, 52, 94, 156, 237, 327, 425]);
      expect(eases[0], closeTo(2.36, 1e-9));
      expect(eases[7], closeTo(1.38, 1e-9));
      expect(eases[8], 1.3);
      expect(eases[9], 1.3);
    });

    test('a failure restarts repetitions and keeps the ease', () {
      final (intervals, eases) = run(sm2, [
        Rating.easy,
        Rating.easy,
        Rating.easy,
        Rating.again,
        Rating.good,
        Rating.good,
        Rating.good,
      ]);
      expect(intervals, [1, 6, 16, 1, 1, 6, 17]);
      expect(eases[3], closeTo(2.8, 1e-9));
      expect(eases.last, closeTo(2.8, 1e-9));
    });
  });

  group('Sm2Scheduler', () {
    test('tracks state, reps and lapses', () {
      var card = Card.create(id: 's', now: t0);
      (card, _) = sm2.review(card, Rating.again, t0);
      expect(card.state, CardState.learning);
      expect(card.lapses, 0);
      (card, _) = sm2.review(card, Rating.again, card.due);
      expect(card.state, CardState.learning);
      (card, _) = sm2.review(card, Rating.good, card.due);
      expect(card.state, CardState.review);
      expect(card.step, 1);
      final ReviewLog log;
      (card, log) = sm2.review(card, Rating.again, card.due);
      expect(card.state, CardState.relearning);
      expect(card.lapses, 1);
      expect(log.stateBefore, CardState.review);
      expect(log.elapsedDays, 1);
      (card, _) = sm2.review(card, Rating.again, card.due);
      expect(card.state, CardState.relearning);
      expect(card.lapses, 1);
      expect(card.reps, 5);
      expect(card.id, 's');
    });

    test('repeated again never lowers the ease or grows the interval', () {
      var card = Card.create(now: t0);
      for (var i = 0; i < 50; i++) {
        (card, _) = sm2.review(card, Rating.again, card.due);
        expect(card.due.difference(card.lastReview!), const Duration(days: 1));
      }
      expect(card.difficulty, 2.5);
    });

    test('caps very long intervals', () {
      final capped = Sm2Scheduler(maximumInterval: 400);
      final (intervals, _) = run(capped, List.filled(12, Rating.easy));
      expect(intervals.last, 400);
      final (uncapped, _) = run(sm2, List.filled(30, Rating.easy));
      expect(uncapped.last, 36500);
    });

    test('late reviews are scheduled from the review time', () {
      var card = Card.create(now: t0);
      (card, _) = sm2.review(card, Rating.good, t0);
      final late = card.due.add(const Duration(days: 30));
      final (next, log) = sm2.review(card, Rating.good, late);
      expect(log.elapsedDays, 31);
      expect(next.due, late.add(const Duration(days: 6)));
    });

    test('has no recall model', () {
      expect(sm2.retrievability(Card.create(now: t0), t0), isNull);
      expect(Sm2Scheduler.quality(Rating.again), lessThan(3));
    });

    test('validates settings', () {
      expect(() => Sm2Scheduler(minimumEase: 0), throwsArgumentError);
      expect(() => Sm2Scheduler(initialEase: 1.2), throwsArgumentError);
      expect(() => Sm2Scheduler(maximumInterval: 0), throwsArgumentError);
    });

    test('round-trips through JSON', () {
      final custom = Sm2Scheduler(initialEase: 2.3, maximumInterval: 900);
      final json =
          jsonDecode(jsonEncode(custom.toJson())) as Map<String, Object?>;
      final restored = Scheduler.fromJson(json);
      expect(restored, isA<Sm2Scheduler>());
      expect(restored.toJson(), custom.toJson());
      expect(restored.algorithm, 'sm2');
    });
  });

  test('switching algorithms is one line', () {
    for (final Scheduler scheduler in [Sm2Scheduler(), FsrsScheduler()]) {
      final card = Card.create(now: t0);
      final (next, log) = scheduler.review(card, Rating.good, t0);
      expect(next.reps, 1);
      expect(log.rating, Rating.good);
      expect(scheduler.preview(card, t0).keys, Rating.values);
    }
  });
}
