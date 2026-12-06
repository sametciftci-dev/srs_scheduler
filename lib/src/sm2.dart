import 'dart:math' as math;

import 'card.dart';
import 'card_state.dart';
import 'json.dart';
import 'rating.dart';
import 'review_log.dart';
import 'scheduler.dart';
import 'util.dart';

/// The classic SuperMemo SM-2 algorithm (Piotr Woźniak, 1987).
///
/// Ratings map to SM-2 quality grades as: again = 1, hard = 3, good = 4,
/// easy = 5. A successful review (hard or better) schedules the card after
/// 1 day, then 6 days, then the previous interval times the card's ease
/// factor. A failed review starts the repetitions over with a 1-day
/// interval and keeps the ease factor, as in the original algorithm. The
/// ease factor changes by `0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)` after
/// every successful review and never drops below [minimumEase].
///
/// On a [Card], [Card.difficulty] holds the ease factor, [Card.stability]
/// the current interval in days, and [Card.step] the number of consecutive
/// successful repetitions.
class Sm2Scheduler extends Scheduler {
  /// Creates an SM-2 scheduler.
  ///
  /// Throws an [ArgumentError] if [initialEase] is below [minimumEase],
  /// [minimumEase] is not positive or [maximumInterval] is below 1.
  Sm2Scheduler({
    this.initialEase = 2.5,
    this.minimumEase = 1.3,
    this.maximumInterval = 36500,
  }) {
    if (!(minimumEase > 0)) {
      throw ArgumentError.value(minimumEase, 'minimumEase', 'must be > 0');
    }
    if (!(initialEase >= minimumEase)) {
      throw ArgumentError.value(
        initialEase,
        'initialEase',
        'must be at least minimumEase ($minimumEase)',
      );
    }
    if (maximumInterval < 1) {
      throw ArgumentError.value(
        maximumInterval,
        'maximumInterval',
        'must be at least 1 day',
      );
    }
  }

  /// Restores a scheduler written by [toJson].
  ///
  /// Throws a [FormatException] for missing or malformed fields.
  factory Sm2Scheduler.fromJson(Map<String, Object?> json) => Sm2Scheduler(
    initialEase: requiredDouble(json, 'initialEase'),
    minimumEase: requiredDouble(json, 'minimumEase'),
    maximumInterval: requiredInt(json, 'maximumInterval'),
  );

  /// The value of [algorithm] for this scheduler.
  static const algorithmName = 'sm2';

  /// Ease factor of a new card.
  final double initialEase;

  /// Lowest ease factor a card can reach.
  final double minimumEase;

  /// The longest interval, in days.
  final int maximumInterval;

  @override
  String get algorithm => algorithmName;

  /// The SM-2 quality grade (0–5) used for [rating].
  static int quality(Rating rating) => switch (rating) {
    Rating.again => 1,
    Rating.hard => 3,
    Rating.good => 4,
    Rating.easy => 5,
  };

  @override
  (Card, ReviewLog) review(Card card, Rating rating, DateTime now) {
    final t = now.toUtc();
    final q = quality(rating);
    var ease = card.difficulty ?? initialEase;
    final previousInterval = card.stability ?? 0;
    // Repetition count n; it is 0 for cards that are not in review.
    final n = card.state == CardState.review ? (card.step ?? 0) : 0;

    int intervalDays;
    int repetitions;
    CardState state;
    var lapses = card.lapses;
    if (q >= 3) {
      if (n == 0) {
        intervalDays = 1;
      } else if (n == 1) {
        intervalDays = 6;
      } else {
        intervalDays = (previousInterval * ease).round();
      }
      repetitions = n + 1;
      state = CardState.review;
      ease = math.max(
        minimumEase,
        ease + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)),
      );
    } else {
      intervalDays = 1;
      repetitions = 0;
      if (card.state == CardState.review) {
        state = CardState.relearning;
        lapses++;
      } else if (card.state == CardState.relearning) {
        state = CardState.relearning;
      } else {
        state = CardState.learning;
      }
    }
    intervalDays = intervalDays.clamp(1, maximumInterval);
    final interval = Duration(days: intervalDays);

    final last = card.lastReview;
    final next = Card(
      id: card.id,
      due: t.add(interval),
      state: state,
      step: repetitions,
      stability: intervalDays.toDouble(),
      difficulty: ease,
      reps: card.reps + 1,
      lapses: lapses,
      lastReview: t,
    );
    final log = ReviewLog(
      cardId: card.id,
      rating: rating,
      reviewedAt: t,
      stateBefore: card.state,
      stateAfter: state,
      elapsedDays: last == null ? null : wholeDaysBetween(last, t),
      interval: interval,
    );
    return (next, log);
  }

  /// Always `null`: SM-2 has no model of recall probability.
  @override
  double? retrievability(Card card, DateTime now) => null;

  @override
  Map<String, Object?> toJson() => {
    'algorithm': algorithm,
    'initialEase': initialEase,
    'minimumEase': minimumEase,
    'maximumInterval': maximumInterval,
  };
}
