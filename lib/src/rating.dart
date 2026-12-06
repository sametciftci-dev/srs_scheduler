/// How well the learner remembered a card when reviewing it.
enum Rating {
  /// Forgot the answer.
  again(1),

  /// Remembered, with serious difficulty.
  hard(2),

  /// Remembered after some hesitation.
  good(3),

  /// Remembered easily.
  easy(4);

  const Rating(this.value);

  /// The numeric grade used by FSRS: 1 (again) to 4 (easy).
  final int value;

  /// Whether the card was remembered (every rating except [again]).
  bool get isPass => this != again;

  /// The rating for a numeric [value] from 1 to 4.
  ///
  /// Throws an [ArgumentError] for any other value.
  static Rating fromValue(int value) {
    for (final rating in values) {
      if (rating.value == value) return rating;
    }
    throw ArgumentError.value(value, 'value', 'must be 1, 2, 3 or 4');
  }
}
