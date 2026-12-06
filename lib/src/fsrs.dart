import 'dart:math' as math;

import 'card.dart';
import 'card_state.dart';
import 'json.dart';
import 'rating.dart';
import 'review_log.dart';
import 'scheduler.dart';
import 'util.dart';

/// The FSRS-6 algorithm (Free Spaced Repetition Scheduler).
///
/// FSRS models each card's memory with a stability and a difficulty and
/// schedules the next review when the predicted recall probability drops to
/// [desiredRetention]. This implementation follows the reference
/// implementation py-fsrs 6.x and is tested against its output.
class FsrsScheduler extends Scheduler {
  /// Creates an FSRS scheduler.
  ///
  /// - [parameters]: the 21 FSRS-6 weights. Defaults to
  ///   [defaultParameters]; use weights from an FSRS optimizer to personalize.
  /// - [desiredRetention]: target recall probability at review time,
  ///   between 0 and 1 (exclusive). Higher means more reviews.
  /// - [learningSteps] / [relearningSteps]: short intervals for new and
  ///   forgotten cards before they move to day-based review.
  /// - [maximumInterval]: the longest interval, in days.
  /// - [enableFuzzing]: spreads intervals of 3 days or more by a few percent
  ///   so cards learned together don't stay due together. The fuzz is
  ///   derived from the card and review time, so it is reproducible.
  ///
  /// Throws an [ArgumentError] for out-of-range settings.
  FsrsScheduler({
    List<double> parameters = defaultParameters,
    this.desiredRetention = 0.9,
    List<Duration> learningSteps = const [
      Duration(minutes: 1),
      Duration(minutes: 10),
    ],
    List<Duration> relearningSteps = const [Duration(minutes: 10)],
    this.maximumInterval = 36500,
    this.enableFuzzing = true,
  }) : parameters = List.unmodifiable(parameters),
       learningSteps = List.unmodifiable(learningSteps),
       relearningSteps = List.unmodifiable(relearningSteps) {
    _validate();
    _decay = -this.parameters[20];
    _factor = math.pow(0.9, 1 / _decay).toDouble() - 1;
  }

  /// Restores a scheduler written by [toJson].
  ///
  /// Throws a [FormatException] for missing or malformed fields.
  factory FsrsScheduler.fromJson(Map<String, Object?> json) {
    List<Duration> steps(String key) => [
      for (final s in requiredList(json, key))
        if (s is int)
          Duration(seconds: s)
        else
          throw FormatException('"$key" must list whole seconds.'),
    ];
    return FsrsScheduler(
      parameters: [
        for (final p in requiredList(json, 'parameters'))
          if (p is num)
            p.toDouble()
          else
            throw const FormatException('"parameters" must list numbers.'),
      ],
      desiredRetention: requiredDouble(json, 'desiredRetention'),
      learningSteps: steps('learningSteps'),
      relearningSteps: steps('relearningSteps'),
      maximumInterval: requiredInt(json, 'maximumInterval'),
      enableFuzzing: requiredBool(json, 'enableFuzzing'),
    );
  }

  /// The value of [algorithm] for this scheduler.
  static const algorithmName = 'fsrs';

  /// Default FSRS-6 weights (from py-fsrs 6.x), trained on a large dataset
  /// of Anki review logs.
  static const defaultParameters = <double>[
    0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, //
    0.1666, 0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425,
    0.0912, 0.0658, 0.1542,
  ];

  static const _minStability = 0.001;
  static const _lowerBounds = <double>[
    _minStability, _minStability, _minStability, _minStability, 1.0, 0.001, //
    0.001, 0.001, 0.0, 0.0, 0.001, 0.001, 0.001, 0.001, 0.0, 0.0, 1.0, 0.0,
    0.0, 0.0, 0.1,
  ];
  static const _upperBounds = <double>[
    100.0, 100.0, 100.0, 100.0, 10.0, 4.0, 4.0, 0.75, 4.5, 0.8, 3.5, 5.0, //
    0.25, 0.9, 4.0, 1.0, 6.0, 2.0, 2.0, 0.8, 0.8,
  ];

  /// The 21 model weights.
  final List<double> parameters;

  /// Target probability of recall when a card comes due.
  final double desiredRetention;

  /// Steps for cards in [CardState.newCard] and [CardState.learning].
  final List<Duration> learningSteps;

  /// Steps for cards in [CardState.relearning].
  final List<Duration> relearningSteps;

  /// The longest interval, in days.
  final int maximumInterval;

  /// Whether intervals of 3 days or more are fuzzed.
  final bool enableFuzzing;

  late final double _decay;
  late final double _factor;

  @override
  String get algorithm => algorithmName;

  void _validate() {
    if (parameters.length != 21) {
      throw ArgumentError.value(
        parameters.length,
        'parameters',
        'FSRS-6 needs 21 parameters',
      );
    }
    for (var i = 0; i < 21; i++) {
      final p = parameters[i];
      if (p.isNaN || p < _lowerBounds[i] || p > _upperBounds[i]) {
        throw ArgumentError.value(
          p,
          'parameters[$i]',
          'must be between ${_lowerBounds[i]} and ${_upperBounds[i]}',
        );
      }
    }
    if (!(desiredRetention > 0 && desiredRetention < 1)) {
      throw ArgumentError.value(
        desiredRetention,
        'desiredRetention',
        'must be between 0 and 1',
      );
    }
    if (maximumInterval < 1) {
      throw ArgumentError.value(
        maximumInterval,
        'maximumInterval',
        'must be at least 1 day',
      );
    }
    for (final step in [...learningSteps, ...relearningSteps]) {
      if (step <= Duration.zero) {
        throw ArgumentError.value(step, 'steps', 'must be positive');
      }
    }
  }

  @override
  double retrievability(Card card, DateTime now) {
    final last = card.lastReview;
    final s = card.stability;
    if (last == null || s == null) return 0;
    final elapsed = math.max(0, wholeDaysBetween(last, now.toUtc()));
    return math.pow(1 + _factor * elapsed / s, _decay).toDouble();
  }

  @override
  (Card, ReviewLog) review(Card card, Rating rating, DateTime now) {
    final t = now.toUtc();
    final last = card.lastReview;
    final elapsedDays = last == null ? null : wholeDaysBetween(last, t);
    final sameDay = elapsedDays != null && elapsedDays < 1;

    var state = card.state == CardState.newCard
        ? CardState.learning
        : card.state;
    var step = card.state == CardState.newCard ? 0 : card.step;
    var stability = card.stability;
    var difficulty = card.difficulty;
    var lapses = card.lapses;
    Duration interval;

    // Update the memory state.
    if (stability == null || difficulty == null) {
      stability = _initialStability(rating);
      difficulty = _clampDifficulty(_initialDifficulty(rating));
    } else {
      if (sameDay) {
        stability = _shortTermStability(stability, rating);
      } else {
        final r = retrievability(card, t);
        stability = _nextStability(difficulty, stability, r, rating);
      }
      difficulty = _nextDifficulty(difficulty, rating);
    }

    // Pick the next interval.
    switch (state) {
      case CardState.newCard:
      case CardState.learning:
      case CardState.relearning:
        final steps = state == CardState.relearning
            ? relearningSteps
            : learningSteps;
        final s = step ?? 0;
        if (steps.isEmpty || (s >= steps.length && rating.isPass)) {
          state = CardState.review;
          step = null;
          interval = _reviewInterval(stability);
        } else {
          switch (rating) {
            case Rating.again:
              step = 0;
              interval = steps[0];
            case Rating.hard:
              step = s;
              if (s == 0 && steps.length == 1) {
                interval = scaleDuration(steps[0], 1.5);
              } else if (s == 0) {
                interval = scaleDuration(steps[0] + steps[1], 0.5);
              } else {
                interval = steps[s];
              }
            case Rating.good:
              if (s + 1 == steps.length) {
                state = CardState.review;
                step = null;
                interval = _reviewInterval(stability);
              } else {
                step = s + 1;
                interval = steps[s + 1];
              }
            case Rating.easy:
              state = CardState.review;
              step = null;
              interval = _reviewInterval(stability);
          }
        }
      case CardState.review:
        if (rating == Rating.again) {
          lapses++;
          if (relearningSteps.isEmpty) {
            interval = _reviewInterval(stability);
          } else {
            state = CardState.relearning;
            step = 0;
            interval = relearningSteps[0];
          }
        } else {
          interval = _reviewInterval(stability);
        }
    }

    if (enableFuzzing && state == CardState.review) {
      interval = _fuzz(interval, card, t);
    }

    final next = Card(
      id: card.id,
      due: t.add(interval),
      state: state,
      step: step,
      stability: stability,
      difficulty: difficulty,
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
      elapsedDays: elapsedDays,
      interval: interval,
    );
    return (next, log);
  }

  // ----------------------------------------------------------- formulas

  double _clampStability(double s) => math.max(s, _minStability);

  double _clampDifficulty(double d) => d.clamp(1.0, 10.0);

  double _initialStability(Rating rating) =>
      _clampStability(parameters[rating.value - 1]);

  double _initialDifficulty(Rating rating) =>
      parameters[4] - math.exp(parameters[5] * (rating.value - 1)) + 1;

  /// The interval in whole days for [stability], from 1 to [maximumInterval].
  int nextIntervalDays(double stability) {
    final raw =
        stability /
        _factor *
        (math.pow(desiredRetention, 1 / _decay).toDouble() - 1);
    return roundHalfEven(raw).clamp(1, maximumInterval);
  }

  Duration _reviewInterval(double stability) =>
      Duration(days: nextIntervalDays(stability));

  double _shortTermStability(double stability, Rating rating) {
    var increase =
        math.exp(parameters[17] * (rating.value - 3 + parameters[18])) *
        math.pow(stability, -parameters[19]);
    if (rating.isPass) increase = math.max(increase, 1.0);
    return _clampStability(stability * increase);
  }

  double _nextDifficulty(double difficulty, Rating rating) {
    final target = _initialDifficulty(Rating.easy);
    final delta = -(parameters[6] * (rating.value - 3));
    final damped = difficulty + (10.0 - difficulty) * delta / 9.0;
    return _clampDifficulty(
      parameters[7] * target + (1 - parameters[7]) * damped,
    );
  }

  double _nextStability(double d, double s, double r, Rating rating) {
    final next = rating == Rating.again
        ? math.min(
            parameters[11] *
                math.pow(d, -parameters[12]) *
                (math.pow(s + 1, parameters[13]) - 1) *
                math.exp((1 - r) * parameters[14]),
            s / math.exp(parameters[17] * parameters[18]),
          )
        : s *
              (1 +
                  math.exp(parameters[8]) *
                      (11 - d) *
                      math.pow(s, -parameters[9]) *
                      (math.exp((1 - r) * parameters[10]) - 1) *
                      (rating == Rating.hard ? parameters[15] : 1) *
                      (rating == Rating.easy ? parameters[16] : 1));
    return _clampStability(next.toDouble());
  }

  static const _fuzzRanges = [(2.5, 7.0, 0.15), (7.0, 20.0, 0.1)];

  /// The range of whole days a fuzzed [intervalDays] can land in.
  (int, int) fuzzRange(int intervalDays) {
    var delta = 1.0;
    for (final (start, end, factor) in _fuzzRanges) {
      delta +=
          factor *
          math.max(math.min(intervalDays.toDouble(), end) - start, 0.0);
    }
    delta += 0.05 * math.max(intervalDays - 20.0, 0.0);
    var lo = math.max(2, roundHalfEven(intervalDays - delta));
    final hi = math.min(roundHalfEven(intervalDays + delta), maximumInterval);
    lo = math.min(lo, hi);
    return (lo, hi);
  }

  Duration _fuzz(Duration interval, Card card, DateTime now) {
    final days = interval.inDays;
    if (days < 2.5) return interval;
    final (lo, hi) = fuzzRange(days);
    final seed = stableHash(
      '${card.id}|${card.reps}|${now.microsecondsSinceEpoch}',
    );
    final u = math.Random(seed).nextDouble();
    final fuzzed = math.min((u * (hi - lo + 1) + lo).floor(), maximumInterval);
    return Duration(days: fuzzed);
  }

  @override
  Map<String, Object?> toJson() => {
    'algorithm': algorithm,
    'parameters': parameters,
    'desiredRetention': desiredRetention,
    'learningSteps': [for (final s in learningSteps) s.inSeconds],
    'relearningSteps': [for (final s in relearningSteps) s.inSeconds],
    'maximumInterval': maximumInterval,
    'enableFuzzing': enableFuzzing,
  };
}
