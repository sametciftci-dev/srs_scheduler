/// Where a card is in its learning life cycle.
enum CardState {
  /// Never reviewed.
  newCard('new'),

  /// Being learned for the first time, in short learning steps.
  learning('learning'),

  /// Learned, and scheduled in days.
  review('review'),

  /// Forgotten after being learned, and being learned again in short steps.
  relearning('relearning');

  const CardState(this.jsonName);

  /// The name used in JSON.
  final String jsonName;

  /// The state for a JSON name such as `"review"`.
  ///
  /// Throws a [FormatException] for an unknown name.
  static CardState fromJsonName(String name) {
    for (final state in values) {
      if (state.jsonName == name) return state;
    }
    throw FormatException('Unknown card state "$name".');
  }
}
