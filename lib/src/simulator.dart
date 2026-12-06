import 'dart:math' as math;

import 'card.dart';
import 'fsrs.dart';
import 'fsrs_model.dart';
import 'rating.dart';
import 'scheduler.dart';

/// How the simulated learner answers.
///
/// The learner's memory follows the FSRS-6 model with [parameters], which
/// serves as the "true" memory regardless of which scheduler is being
/// simulated. At each review the learner recalls the card with the model's
/// recall probability. A failed recall is rated [Rating.again]; a successful
/// one is rated hard, good or easy with [recallRatingWeights]. The first
/// rating of a new card is drawn from [firstRatingWeights].
///
/// The default weights are those used by the FSRS project's own simulator,
/// which were measured from real review logs.
class LearnerModel {
  /// Creates a learner model.
  ///
  /// Throws an [ArgumentError] if a weight list has the wrong length, a
  /// negative weight or no positive weight.
  LearnerModel({
    List<double> parameters = FsrsScheduler.defaultParameters,
    this.firstRatingWeights = const [0.24, 0.094, 0.495, 0.171],
    this.recallRatingWeights = const [0.224, 0.632, 0.144],
  }) : parameters = List.unmodifiable(parameters) {
    // Validates the weights by building a scheduler with them.
    FsrsScheduler(parameters: this.parameters);
    _checkWeights(firstRatingWeights, 4, 'firstRatingWeights');
    _checkWeights(recallRatingWeights, 3, 'recallRatingWeights');
    _model = FsrsModel(this.parameters);
  }

  /// FSRS-6 weights of the learner's true memory.
  final List<double> parameters;

  /// Relative chances of again, hard, good and easy on a card's first review.
  final List<double> firstRatingWeights;

  /// Relative chances of hard, good and easy when a card is recalled.
  final List<double> recallRatingWeights;

  late final FsrsModel _model;

  static void _checkWeights(List<double> w, int length, String name) {
    if (w.length != length ||
        w.any((x) => x.isNaN || x < 0) ||
        !w.any((x) => x > 0)) {
      throw ArgumentError.value(
        w,
        name,
        'must be $length non-negative weights, at least one positive',
      );
    }
  }

  static int _pick(List<double> weights, double u) {
    final total = weights.fold(0.0, (a, b) => a + b);
    var acc = 0.0;
    for (var i = 0; i < weights.length; i++) {
      acc += weights[i] / total;
      if (u < acc) return i;
    }
    return weights.length - 1;
  }
}

/// The learner's true memory of one card.
class _Memory {
  _Memory(this.stability, this.difficulty, this.lastReview);
  double stability;
  double difficulty;
  DateTime lastReview;
}

/// The outcome of a [Simulator] run.
class SimulationResult {
  /// Creates a result; normally made by [Simulator.run].
  SimulationResult({
    required List<int> dailyReviews,
    required List<int> dailyNewCards,
    required List<double> dailyRetention,
    required this.reviewSuccessRate,
  }) : dailyReviews = List.unmodifiable(dailyReviews),
       dailyNewCards = List.unmodifiable(dailyNewCards),
       dailyRetention = List.unmodifiable(dailyRetention);

  /// Reviews done each day, including first views of new cards and
  /// same-day learning steps.
  final List<int> dailyReviews;

  /// New cards introduced each day.
  final List<int> dailyNewCards;

  /// At the end of each day, the average probability that the learner would
  /// recall a card they have seen, over all cards seen so far. `0` before
  /// any card is introduced.
  final List<double> dailyRetention;

  /// Share of reviews, a day or more after the previous one, that the
  /// learner recalled. `0` if there were none.
  final double reviewSuccessRate;

  /// Total number of reviews.
  int get totalReviews => dailyReviews.fold(0, (a, b) => a + b);

  /// Average of [dailyRetention] over the days with at least one card seen:
  /// the estimated recall rate across the simulation.
  double get averageRetention {
    final days = [
      for (var i = 0; i < dailyRetention.length; i++)
        if (dailyNewCards.take(i + 1).any((n) => n > 0)) dailyRetention[i],
    ];
    return days.isEmpty ? 0 : days.reduce((a, b) => a + b) / days.length;
  }

  /// Average reviews per day.
  double get averageDailyReviews =>
      dailyReviews.isEmpty ? 0 : totalReviews / dailyReviews.length;

  /// Number of cards introduced over the whole simulation.
  int get cardsSeen => dailyNewCards.fold(0, (a, b) => a + b);

  /// Expected number of cards the learner remembers at the end of the last
  /// day: the final [dailyRetention] times [cardsSeen].
  double get rememberedCards =>
      dailyRetention.isEmpty ? 0 : dailyRetention.last * cardsSeen;

  /// [totalReviews] divided by [rememberedCards]: how many reviews each card
  /// still remembered at the end cost. Lower is more efficient. `0` if no
  /// card is remembered.
  double get reviewsPerRememberedCard {
    final remembered = rememberedCards;
    return remembered == 0 ? 0 : totalReviews / remembered;
  }

  @override
  String toString() =>
      'SimulationResult(${dailyReviews.length} days, $totalReviews reviews, '
      'average retention ${(averageRetention * 100).toStringAsFixed(1)}%)';
}

/// Simulates studying a deck with a [Scheduler] and reports the daily
/// workload and how much the learner remembers.
///
/// Each day the simulator introduces up to [newCardsPerDay] new cards (until
/// [cardCount] have been introduced), then reviews every card that is due
/// that day, including learning steps that fall on the same day, in order
/// of due time. Answers come from [learner]. Runs with the same settings and
/// [seed] give identical results.
///
/// ```dart
/// final result = Simulator(
///   scheduler: FsrsScheduler(),
///   cardCount: 1000,
///   days: 365,
///   newCardsPerDay: 20,
/// ).run();
/// print(result.dailyReviews);
/// print(result.averageRetention);
/// ```
class Simulator {
  /// Creates a simulation.
  ///
  /// - [maxReviewsPerDay]: if set, reviews beyond this many in a day are
  ///   left for later days, as a learner with limited time would.
  /// - [start]: the first day's start time (UTC). The default is a fixed
  ///   date, so results do not depend on when the simulation runs.
  ///
  /// Throws an [ArgumentError] for negative counts or a zero day count.
  Simulator({
    required this.scheduler,
    required this.cardCount,
    required this.days,
    required this.newCardsPerDay,
    this.seed = 0,
    this.maxReviewsPerDay,
    LearnerModel? learner,
    DateTime? start,
  }) : learner = learner ?? LearnerModel(),
       start = (start ?? DateTime.utc(2025)).toUtc() {
    if (cardCount < 0) {
      throw ArgumentError.value(cardCount, 'cardCount', 'must be >= 0');
    }
    if (days < 1) throw ArgumentError.value(days, 'days', 'must be >= 1');
    if (newCardsPerDay < 0) {
      throw ArgumentError.value(
        newCardsPerDay,
        'newCardsPerDay',
        'must be >= 0',
      );
    }
    final max = maxReviewsPerDay;
    if (max != null && max < 1) {
      throw ArgumentError.value(max, 'maxReviewsPerDay', 'must be >= 1');
    }
  }

  /// The algorithm under test.
  final Scheduler scheduler;

  /// Size of the deck.
  final int cardCount;

  /// Number of simulated days.
  final int days;

  /// New cards introduced per day.
  final int newCardsPerDay;

  /// Seed for the learner's random answers.
  final int seed;

  /// Optional daily review limit.
  final int? maxReviewsPerDay;

  /// How the learner answers.
  final LearnerModel learner;

  /// Start of the first day (UTC).
  final DateTime start;

  /// Safety limit on reviews of one card in one day.
  static const _maxSameDayReviews = 20;

  /// Runs the simulation.
  SimulationResult run() {
    final rng = math.Random(seed);
    final model = learner._model;
    final cards = <Card>[];
    final memory = <_Memory>[];
    final dailyReviews = <int>[];
    final dailyNew = <int>[];
    final dailyRetention = <double>[];
    var recalled = 0;
    var tested = 0;

    for (var day = 0; day < days; day++) {
      final dayStart = start.add(Duration(days: day));
      final dayEnd = dayStart.add(const Duration(days: 1));

      final newToday = math.min(newCardsPerDay, cardCount - cards.length);
      for (var i = 0; i < newToday; i++) {
        cards.add(Card.create(id: '${cards.length}', now: dayStart));
      }

      // Cards due today, ordered by due time; same-day steps are re-queued.
      final queue = [
        for (var i = 0; i < cards.length; i++)
          if (cards[i].due.isBefore(dayEnd)) i,
      ]..sort((a, b) => cards[a].due.compareTo(cards[b].due));
      final reviewsOfCard = <int, int>{};
      var reviews = 0;

      while (queue.isNotEmpty) {
        if (maxReviewsPerDay != null && reviews >= maxReviewsPerDay!) break;
        final i = queue.removeAt(0);
        final card = cards[i];
        final now = card.due.isBefore(dayStart) ? dayStart : card.due;

        Rating rating;
        if (i >= memory.length) {
          rating =
              Rating.values[LearnerModel._pick(
                learner.firstRatingWeights,
                rng.nextDouble(),
              )];
          memory.add(
            _Memory(
              model.initialStability(rating),
              model.initialDifficulty(rating),
              now,
            ),
          );
        } else {
          final m = memory[i];
          final elapsed =
              now.difference(m.lastReview).inMicroseconds /
              Duration.microsecondsPerDay;
          final r = model.retrievability(elapsed, m.stability);
          final ok = rng.nextDouble() < r;
          rating = ok
              ? Rating.values[1 +
                    LearnerModel._pick(
                      learner.recallRatingWeights,
                      rng.nextDouble(),
                    )]
              : Rating.again;
          if (elapsed >= 1) {
            tested++;
            if (ok) recalled++;
            m.stability = model.nextStability(
              m.difficulty,
              m.stability,
              r,
              rating,
            );
          } else {
            m.stability = model.shortTermStability(m.stability, rating);
          }
          m.difficulty = model.nextDifficulty(m.difficulty, rating);
          m.lastReview = now;
        }

        final (next, _) = scheduler.review(card, rating, now);
        cards[i] = next;
        reviews++;
        final count = (reviewsOfCard[i] ?? 0) + 1;
        reviewsOfCard[i] = count;
        if (next.due.isBefore(dayEnd) && count < _maxSameDayReviews) {
          var at = queue.length;
          for (var q = 0; q < queue.length; q++) {
            if (cards[queue[q]].due.isAfter(next.due)) {
              at = q;
              break;
            }
          }
          queue.insert(at, i);
        }
      }

      dailyReviews.add(reviews);
      dailyNew.add(newToday);
      var sum = 0.0;
      for (final m in memory) {
        final elapsed =
            dayEnd.difference(m.lastReview).inMicroseconds /
            Duration.microsecondsPerDay;
        sum += model.retrievability(elapsed, m.stability);
      }
      dailyRetention.add(memory.isEmpty ? 0 : sum / memory.length);
    }

    return SimulationResult(
      dailyReviews: dailyReviews,
      dailyNewCards: dailyNew,
      dailyRetention: dailyRetention,
      reviewSuccessRate: tested == 0 ? 0 : recalled / tested,
    );
  }
}
