import 'dart:convert';

import 'package:srs_scheduler/src/card.dart';
import 'package:srs_scheduler/src/card_state.dart';
import 'package:srs_scheduler/src/rating.dart';
import 'package:srs_scheduler/src/review_log.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2024, 1, 1, 9);

  group('Rating', () {
    test('maps to and from numeric grades', () {
      expect(Rating.values.map((r) => r.value), [1, 2, 3, 4]);
      expect(Rating.fromValue(3), Rating.good);
      expect(Rating.again.isPass, isFalse);
      expect(Rating.hard.isPass, isTrue);
      expect(() => Rating.fromValue(0), throwsArgumentError);
    });
  });

  group('CardState', () {
    test('uses readable JSON names', () {
      expect(CardState.values.map((s) => s.jsonName), [
        'new',
        'learning',
        'review',
        'relearning',
      ]);
      expect(CardState.fromJsonName('relearning'), CardState.relearning);
      expect(() => CardState.fromJsonName('done'), throwsFormatException);
    });
  });

  group('Card', () {
    test('create makes a due new card in UTC', () {
      final local = DateTime(2024, 5, 1, 12);
      final card = Card.create(id: 'a', now: local);
      expect(card.state, CardState.newCard);
      expect(card.due.isUtc, isTrue);
      expect(card.due, local.toUtc());
      expect(card.isDue(local), isTrue);
      expect(card.isDue(local.subtract(const Duration(seconds: 1))), isFalse);
      expect(card.stability, isNull);
      expect(card.reps, 0);
      expect(Card.create().due.isUtc, isTrue);
    });

    test('copyWith replaces and clears fields', () {
      final card = Card(
        id: 'x',
        due: t0,
        state: CardState.review,
        stability: 3,
        difficulty: 5,
        step: 2,
        lastReview: t0,
      );
      final changed = card.copyWith(stability: 4.5, reps: 3);
      expect(changed.stability, 4.5);
      expect(changed.reps, 3);
      expect(changed.difficulty, 5);
      expect(changed.id, 'x');
      final cleared = card.copyWith(
        id: null,
        step: null,
        lastReview: null,
        stability: null,
        difficulty: null,
      );
      expect(cleared.id, isNull);
      expect(cleared.step, isNull);
      expect(cleared.lastReview, isNull);
      expect(cleared.stability, isNull);
      expect(card.copyWith(), card);
      expect(card.copyWith().hashCode, card.hashCode);
    });

    test('rejects negative counters', () {
      expect(() => Card(due: t0, reps: -1), throwsArgumentError);
      expect(() => Card(due: t0, lapses: -1), throwsArgumentError);
    });

    test('round-trips through JSON', () {
      final card = Card(
        id: 'deck-1/42',
        due: t0.add(const Duration(days: 3)),
        state: CardState.relearning,
        step: 0,
        stability: 1.25,
        difficulty: 6.5,
        reps: 7,
        lapses: 2,
        lastReview: t0,
      );
      final decoded = Card.fromJson(
        jsonDecode(jsonEncode(card.toJson())) as Map<String, Object?>,
      );
      expect(decoded, card);
      expect(card.toString(), contains('relearning'));
      final fresh = Card.create(now: t0);
      expect(Card.fromJson(fresh.toJson()), fresh);
    });

    test('accepts whole-number doubles and plain integers in JSON', () {
      final card = Card.fromJson({
        'due': '2024-01-01T09:00:00Z',
        'state': 'review',
        'step': 1.0,
        'stability': 3,
      });
      expect(card.step, 1);
      expect(card.stability, 3.0);
      expect(card.reps, 0);
    });

    test('reports malformed JSON', () {
      expect(() => Card.fromJson({'state': 'new'}), throwsFormatException);
      expect(
        () => Card.fromJson({'due': 'tomorrow', 'state': 'new'}),
        throwsFormatException,
      );
      expect(
        () => Card.fromJson({'due': '2024-01-01', 'state': 'new', 'id': 3}),
        throwsFormatException,
      );
      expect(
        () => Card.fromJson({'due': '2024-01-01', 'state': 'new', 'step': 1.5}),
        throwsFormatException,
      );
      expect(
        () => Card.fromJson({
          'due': '2024-01-01',
          'state': 'new',
          'stability': 'high',
        }),
        throwsFormatException,
      );
    });
  });

  group('ReviewLog', () {
    test('round-trips through JSON', () {
      final log = ReviewLog(
        cardId: 'c',
        rating: Rating.hard,
        reviewedAt: t0,
        stateBefore: CardState.review,
        stateAfter: CardState.review,
        elapsedDays: 4,
        interval: const Duration(days: 9),
      );
      final decoded = ReviewLog.fromJson(
        jsonDecode(jsonEncode(log.toJson())) as Map<String, Object?>,
      );
      expect(decoded, log);
      expect(decoded.hashCode, log.hashCode);
      expect(log.toString(), contains('hard'));
      expect(
        () => ReviewLog.fromJson({...log.toJson(), 'rating': 9}),
        throwsArgumentError,
      );
      expect(
        () => ReviewLog.fromJson({...log.toJson()}..remove('intervalSeconds')),
        throwsFormatException,
      );
    });
  });
}
