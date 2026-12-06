import 'card_state.dart';
import 'json.dart';

const Object _unset = Object();

/// A flashcard's scheduling state. Instances are immutable: a review returns
/// a new [Card].
///
/// The meaning of [stability] and [difficulty] depends on the algorithm:
///
/// | Field | FSRS | SM-2 |
/// | --- | --- | --- |
/// | [stability] | Days until recall probability falls to 90% | Current interval in days |
/// | [difficulty] | 1 (easy) to 10 (hard) | Ease factor, at least 1.3 |
/// | [step] | Index into the (re)learning steps | Consecutive successful repetitions |
class Card {
  /// Creates a card. Prefer [Card.create] for a brand-new card.
  ///
  /// Times are stored in UTC.
  Card({
    this.id,
    required DateTime due,
    this.state = CardState.newCard,
    this.step,
    this.stability,
    this.difficulty,
    this.reps = 0,
    this.lapses = 0,
    DateTime? lastReview,
  }) : due = due.toUtc(),
       lastReview = lastReview?.toUtc() {
    if (reps < 0) throw ArgumentError.value(reps, 'reps', 'must be >= 0');
    if (lapses < 0) throw ArgumentError.value(lapses, 'lapses', 'must be >= 0');
  }

  /// A new, never-reviewed card that is due at [now] (default: the current
  /// time).
  factory Card.create({String? id, DateTime? now}) =>
      Card(id: id, due: now ?? DateTime.now());

  /// Restores a card written by [toJson].
  ///
  /// Throws a [FormatException] if a field is missing or has the wrong type.
  factory Card.fromJson(Map<String, Object?> json) => Card(
    id: optionalString(json, 'id'),
    due: requiredDate(json, 'due'),
    state: CardState.fromJsonName(requiredString(json, 'state')),
    step: optionalInt(json, 'step'),
    stability: optionalDouble(json, 'stability'),
    difficulty: optionalDouble(json, 'difficulty'),
    reps: optionalInt(json, 'reps') ?? 0,
    lapses: optionalInt(json, 'lapses') ?? 0,
    lastReview: optionalDate(json, 'lastReview'),
  );

  /// An optional identifier of your choice. It is carried along unchanged.
  final String? id;

  /// When the card should be reviewed next (UTC).
  final DateTime due;

  /// The card's learning state.
  final CardState state;

  /// Algorithm-specific step counter; see the table in the class docs.
  final int? step;

  /// Memory stability; see the table in the class docs. `null` until the
  /// first review.
  final double? stability;

  /// Difficulty or ease; see the table in the class docs. `null` until the
  /// first review.
  final double? difficulty;

  /// Number of reviews so far.
  final int reps;

  /// Number of times the card was forgotten after being learned, that is,
  /// rated `Rating.again` in the [CardState.review] state.
  final int lapses;

  /// When the card was last reviewed (UTC), or `null` for a new card.
  final DateTime? lastReview;

  /// Whether the card is due at [now].
  bool isDue(DateTime now) => !due.isAfter(now);

  /// Returns a copy with the given fields replaced. Pass `null` explicitly
  /// to clear a nullable field.
  Card copyWith({
    Object? id = _unset,
    DateTime? due,
    CardState? state,
    Object? step = _unset,
    Object? stability = _unset,
    Object? difficulty = _unset,
    int? reps,
    int? lapses,
    Object? lastReview = _unset,
  }) => Card(
    id: identical(id, _unset) ? this.id : id as String?,
    due: due ?? this.due,
    state: state ?? this.state,
    step: identical(step, _unset) ? this.step : step as int?,
    stability: identical(stability, _unset)
        ? this.stability
        : stability as double?,
    difficulty: identical(difficulty, _unset)
        ? this.difficulty
        : difficulty as double?,
    reps: reps ?? this.reps,
    lapses: lapses ?? this.lapses,
    lastReview: identical(lastReview, _unset)
        ? this.lastReview
        : lastReview as DateTime?,
  );

  /// A JSON-compatible map; times are ISO 8601 strings in UTC.
  Map<String, Object?> toJson() => {
    'id': id,
    'due': due.toIso8601String(),
    'state': state.jsonName,
    'step': step,
    'stability': stability,
    'difficulty': difficulty,
    'reps': reps,
    'lapses': lapses,
    'lastReview': lastReview?.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is Card &&
      other.id == id &&
      other.due == due &&
      other.state == state &&
      other.step == step &&
      other.stability == stability &&
      other.difficulty == difficulty &&
      other.reps == reps &&
      other.lapses == lapses &&
      other.lastReview == lastReview;

  @override
  int get hashCode => Object.hash(
    id,
    due,
    state,
    step,
    stability,
    difficulty,
    reps,
    lapses,
    lastReview,
  );

  @override
  String toString() =>
      'Card(${id == null ? '' : '$id, '}${state.jsonName}, due: '
      '${due.toIso8601String()}, stability: $stability, difficulty: '
      '$difficulty, reps: $reps, lapses: $lapses)';
}
