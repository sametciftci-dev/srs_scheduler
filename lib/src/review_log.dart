import 'card_state.dart';
import 'json.dart';
import 'rating.dart';

/// A record of one review, for history, statistics or later re-scheduling.
class ReviewLog {
  /// Creates a review log. Times are stored in UTC.
  ReviewLog({
    this.cardId,
    required this.rating,
    required DateTime reviewedAt,
    required this.stateBefore,
    required this.stateAfter,
    this.elapsedDays,
    required this.interval,
  }) : reviewedAt = reviewedAt.toUtc();

  /// Restores a log written by [toJson].
  ///
  /// Throws a [FormatException] if a field is missing or has the wrong type.
  factory ReviewLog.fromJson(Map<String, Object?> json) => ReviewLog(
    cardId: optionalString(json, 'cardId'),
    rating: Rating.fromValue(requiredInt(json, 'rating')),
    reviewedAt: requiredDate(json, 'reviewedAt'),
    stateBefore: CardState.fromJsonName(requiredString(json, 'stateBefore')),
    stateAfter: CardState.fromJsonName(requiredString(json, 'stateAfter')),
    elapsedDays: optionalInt(json, 'elapsedDays'),
    interval: Duration(seconds: requiredInt(json, 'intervalSeconds')),
  );

  /// The reviewed card's [Card.id].
  final String? cardId;

  /// The rating given.
  final Rating rating;

  /// When the review happened (UTC).
  final DateTime reviewedAt;

  /// The card's state before the review.
  final CardState stateBefore;

  /// The card's state after the review.
  final CardState stateAfter;

  /// Whole days since the previous review, or `null` for the first review.
  final int? elapsedDays;

  /// Time from this review until the card is due again.
  final Duration interval;

  /// A JSON-compatible map.
  Map<String, Object?> toJson() => {
    'cardId': cardId,
    'rating': rating.value,
    'reviewedAt': reviewedAt.toIso8601String(),
    'stateBefore': stateBefore.jsonName,
    'stateAfter': stateAfter.jsonName,
    'elapsedDays': elapsedDays,
    'intervalSeconds': interval.inSeconds,
  };

  @override
  bool operator ==(Object other) =>
      other is ReviewLog &&
      other.cardId == cardId &&
      other.rating == rating &&
      other.reviewedAt == reviewedAt &&
      other.stateBefore == stateBefore &&
      other.stateAfter == stateAfter &&
      other.elapsedDays == elapsedDays &&
      other.interval == interval;

  @override
  int get hashCode => Object.hash(
    cardId,
    rating,
    reviewedAt,
    stateBefore,
    stateAfter,
    elapsedDays,
    interval,
  );

  @override
  String toString() =>
      'ReviewLog(${rating.name} at ${reviewedAt.toIso8601String()}, '
      '${stateBefore.jsonName} -> ${stateAfter.jsonName}, next in $interval)';
}
