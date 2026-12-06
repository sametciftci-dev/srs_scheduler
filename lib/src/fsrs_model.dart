import 'dart:math' as math;

import 'rating.dart';

/// The FSRS-6 memory formulas, shared by the scheduler and the simulator's
/// learner model. Internal; not exported.
class FsrsModel {
  /// Creates the model for 21 FSRS-6 [w]eights (not validated here).
  FsrsModel(this.w)
    : decay = -w[20],
      factor = math.pow(0.9, 1 / -w[20]).toDouble() - 1;

  /// The weights.
  final List<double> w;

  /// Exponent of the forgetting curve (negative).
  final double decay;

  /// Scales elapsed time so that recall is 90% after `stability` days.
  final double factor;

  /// Smallest allowed stability.
  static const minStability = 0.001;

  double _clampS(double s) => math.max(s, minStability);

  double _clampD(double d) => d.clamp(1.0, 10.0);

  /// Probability of recall after [elapsedDays] for [stability].
  double retrievability(double elapsedDays, double stability) =>
      math.pow(1 + factor * elapsedDays / stability, decay).toDouble();

  /// Stability after the first review.
  double initialStability(Rating rating) => _clampS(w[rating.value - 1]);

  /// Difficulty after the first review, clamped to 1..10.
  double initialDifficulty(Rating rating) =>
      _clampD(_rawInitialDifficulty(rating));

  double _rawInitialDifficulty(Rating rating) =>
      w[4] - math.exp(w[5] * (rating.value - 1)) + 1;

  /// Difficulty after a review.
  double nextDifficulty(double difficulty, Rating rating) {
    final target = _rawInitialDifficulty(Rating.easy);
    final delta = -(w[6] * (rating.value - 3));
    final damped = difficulty + (10.0 - difficulty) * delta / 9.0;
    return _clampD(w[7] * target + (1 - w[7]) * damped);
  }

  /// Stability after a review on the same day as the previous one.
  double shortTermStability(double stability, Rating rating) {
    var increase =
        math.exp(w[17] * (rating.value - 3 + w[18])) *
        math.pow(stability, -w[19]);
    if (rating.isPass) increase = math.max(increase, 1.0);
    return _clampS(stability * increase);
  }

  /// Stability after a review a day or more after the previous one, when
  /// recall probability was [r].
  double nextStability(double d, double s, double r, Rating rating) {
    final num next = rating == Rating.again
        ? math.min(
            w[11] *
                math.pow(d, -w[12]) *
                (math.pow(s + 1, w[13]) - 1) *
                math.exp((1 - r) * w[14]),
            s / math.exp(w[17] * w[18]),
          )
        : s *
              (1 +
                  math.exp(w[8]) *
                      (11 - d) *
                      math.pow(s, -w[9]) *
                      (math.exp((1 - r) * w[10]) - 1) *
                      (rating == Rating.hard ? w[15] : 1) *
                      (rating == Rating.easy ? w[16] : 1));
    return _clampS(next.toDouble());
  }

  /// Days until recall drops to [retention], before rounding.
  double intervalFor(double stability, double retention) =>
      stability / factor * (math.pow(retention, 1 / decay).toDouble() - 1);
}
