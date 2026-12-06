import 'card.dart';
import 'fsrs.dart';
import 'rating.dart';
import 'review_log.dart';
import 'sm2.dart';

/// A spaced repetition algorithm.
///
/// Every algorithm in this package implements this interface, so switching
/// algorithms is a one-line change:
///
/// ```dart
/// final Scheduler scheduler = FsrsScheduler(); // or Sm2Scheduler()
/// final (card, log) = scheduler.review(Card.create(), Rating.good, DateTime.now());
/// ```
abstract class Scheduler {
  /// Const constructor for subclasses.
  const Scheduler();

  /// Restores a scheduler written by [toJson], picking the implementation
  /// from its `"algorithm"` field.
  ///
  /// Throws a [FormatException] for an unknown algorithm or bad fields.
  factory Scheduler.fromJson(Map<String, Object?> json) {
    switch (json['algorithm']) {
      case FsrsScheduler.algorithmName:
        return FsrsScheduler.fromJson(json);
      case Sm2Scheduler.algorithmName:
        return Sm2Scheduler.fromJson(json);
      default:
        throw FormatException('Unknown algorithm "${json['algorithm']}".');
    }
  }

  /// A short identifier, such as `"fsrs"` or `"sm2"`.
  String get algorithm;

  /// Reviews [card] with [rating] at [now] and returns the updated card and a
  /// log of the review. [card] itself is not changed.
  (Card, ReviewLog) review(Card card, Rating rating, DateTime now);

  /// The card each rating would produce at [now], for showing the next
  /// interval on each answer button.
  Map<Rating, Card> preview(Card card, DateTime now) => {
    for (final rating in Rating.values) rating: review(card, rating, now).$1,
  };

  /// The estimated probability, from 0 to 1, that [card] is recalled at
  /// [now], or `null` if the algorithm has no memory model (SM-2).
  double? retrievability(Card card, DateTime now);

  /// A JSON-compatible map of the settings, including `"algorithm"`.
  Map<String, Object?> toJson();
}
