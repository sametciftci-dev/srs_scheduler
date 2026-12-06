import 'package:srs_scheduler/srs_scheduler.dart';
import 'package:test/test.dart';

void main() {
  Simulator sim(
    Scheduler s, {
    int cards = 300,
    int days = 60,
    int perDay = 10,
    int seed = 1,
    int? max,
  }) => Simulator(
    scheduler: s,
    cardCount: cards,
    days: days,
    newCardsPerDay: perDay,
    seed: seed,
    maxReviewsPerDay: max,
  );

  group('Simulator', () {
    test('is reproducible with the same seed', () {
      for (final Scheduler s in [FsrsScheduler(), Sm2Scheduler()]) {
        final a = sim(s, seed: 7).run();
        final b = sim(s, seed: 7).run();
        expect(a.dailyReviews, b.dailyReviews);
        expect(a.dailyRetention, b.dailyRetention);
        expect(a.reviewSuccessRate, b.reviewSuccessRate);
        final c = sim(s, seed: 8).run();
        expect(c.dailyReviews, isNot(a.dailyReviews));
      }
    });

    test('introduces new cards up to the deck size', () {
      final r = sim(FsrsScheduler(), cards: 95, days: 20, perDay: 10).run();
      expect(r.dailyNewCards.take(10), [10, 10, 10, 10, 10, 10, 10, 10, 10, 5]);
      expect(r.dailyNewCards.skip(10), everyElement(0));
      expect(r.dailyNewCards.fold(0, (a, b) => a + b), 95);
      expect(r.dailyReviews, hasLength(20));
      // Every new card is seen on its first day, at least once.
      expect(r.dailyReviews.first, greaterThanOrEqualTo(10));
    });

    test('FSRS reaches its target recall rate', () {
      final r = Simulator(
        scheduler: FsrsScheduler(desiredRetention: 0.85),
        cardCount: 1000,
        days: 200,
        newCardsPerDay: 10,
      ).run();
      expect(r.reviewSuccessRate, closeTo(0.85, 0.02));
      expect(r.averageRetention, inExclusiveRange(0.85, 1));
      expect(r.dailyRetention, everyElement(inInclusiveRange(0, 1)));
    });

    test('higher desired retention costs more reviews', () {
      int total(double retention) => sim(
        FsrsScheduler(desiredRetention: retention),
        cards: 400,
        days: 120,
      ).run().totalReviews;
      expect(total(0.95), greaterThan(total(0.8)));
    });

    test('respects the daily review limit', () {
      final r = sim(Sm2Scheduler(), max: 15, perDay: 10).run();
      expect(r.dailyReviews, everyElement(lessThanOrEqualTo(15)));
      expect(r.dailyReviews.where((n) => n == 15), isNotEmpty);
    });

    test('handles an empty deck', () {
      final r = sim(FsrsScheduler(), cards: 0, days: 5).run();
      expect(r.totalReviews, 0);
      expect(r.averageRetention, 0);
      expect(r.reviewSuccessRate, 0);
      expect(r.dailyRetention, everyElement(0));
      expect(r.averageDailyReviews, 0);
      expect(r.cardsSeen, 0);
      expect(r.rememberedCards, 0);
      expect(r.reviewsPerRememberedCard, 0);
    });

    test('counts reviews per remembered card', () {
      final r = sim(FsrsScheduler(), cards: 100, days: 30).run();
      expect(r.cardsSeen, 100);
      expect(r.rememberedCards, closeTo(r.dailyRetention.last * 100, 1e-9));
      expect(r.rememberedCards, inExclusiveRange(0, 100));
      expect(
        r.reviewsPerRememberedCard,
        closeTo(r.totalReviews / r.rememberedCards, 1e-9),
      );
      // Every remembered card took at least its first view.
      expect(r.reviewsPerRememberedCard, greaterThan(1));

      final made = SimulationResult(
        dailyReviews: const [4, 2],
        dailyNewCards: const [2, 0],
        dailyRetention: const [1, 0.5],
        reviewSuccessRate: 1,
      );
      expect(made.rememberedCards, 1);
      expect(made.reviewsPerRememberedCard, 6);
    });

    test('summarizes itself', () {
      final r = sim(Sm2Scheduler(), days: 10).run();
      expect(r.toString(), contains('10 days'));
      expect(r.averageDailyReviews, r.totalReviews / 10);
      expect(() => r.dailyReviews.add(1), throwsUnsupportedError);
    });

    test('validates settings', () {
      final s = Sm2Scheduler();
      expect(() => sim(s, cards: -1), throwsArgumentError);
      expect(() => sim(s, days: 0), throwsArgumentError);
      expect(() => sim(s, perDay: -1), throwsArgumentError);
      expect(() => sim(s, max: 0), throwsArgumentError);
    });

    test('uses UTC start times', () {
      final s = Simulator(
        scheduler: Sm2Scheduler(),
        cardCount: 1,
        days: 1,
        newCardsPerDay: 1,
        start: DateTime(2025, 6, 1),
      );
      expect(s.start.isUtc, isTrue);
    });
  });

  group('LearnerModel', () {
    test('rejects bad weights', () {
      expect(
        () => LearnerModel(firstRatingWeights: const [1, 1]),
        throwsArgumentError,
      );
      expect(
        () => LearnerModel(recallRatingWeights: const [0, 0, 0]),
        throwsArgumentError,
      );
      expect(
        () => LearnerModel(recallRatingWeights: const [-1, 1, 1]),
        throwsArgumentError,
      );
      expect(() => LearnerModel(parameters: const [1]), throwsArgumentError);
    });

    test('a learner who rates easier needs fewer reviews', () {
      int total(LearnerModel learner) => Simulator(
        scheduler: FsrsScheduler(),
        cardCount: 200,
        days: 90,
        newCardsPerDay: 10,
        learner: learner,
      ).run().totalReviews;
      final easy = LearnerModel(
        firstRatingWeights: const [0, 0, 0, 1],
        recallRatingWeights: const [0, 0, 1],
      );
      expect(total(easy), lessThan(total(LearnerModel())));
    });
  });
}
