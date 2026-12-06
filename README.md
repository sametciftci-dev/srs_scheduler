# srs_scheduler

[![pub package](https://img.shields.io/pub/v/srs_scheduler.svg)](https://pub.dev/packages/srs_scheduler)
[![CI](https://github.com/sametciftci-dev/srs_scheduler/actions/workflows/ci.yml/badge.svg)](https://github.com/sametciftci-dev/srs_scheduler/actions/workflows/ci.yml)
![coverage](https://raw.githubusercontent.com/sametciftci-dev/srs_scheduler/badges/coverage.svg)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Spaced repetition scheduling for flashcard apps in pure Dart. FSRS-6 and SM-2
share one interface, and a workload simulator shows what each one costs your
learners before you ship it.

![Daily reviews over a year with FSRS and SM-2](https://raw.githubusercontent.com/sametciftci-dev/srs_scheduler/main/doc/simulation.png)

## Usage

```dart
final scheduler = FsrsScheduler(desiredRetention: 0.9); // or Sm2Scheduler()
final (card, log) = scheduler.review(Card.create(), Rating.good, DateTime.now());
print('Next review: ${card.due}');
```

`Card`, `ReviewLog` and both schedulers are immutable and round-trip through
JSON, so you can store them in any database:

```dart
final json = card.toJson();               // Map<String, Object?>
final restored = Card.fromJson(json);
final settings = Scheduler.fromJson(scheduler.toJson()); // FSRS or SM-2
```

Show what each answer button would do with `preview`:

```dart
for (final MapEntry(key: rating, value: next)
    in scheduler.preview(card, DateTime.now()).entries) {
  print('${rating.name}: due ${next.due}');
}
```

## Simulate before you ship

```dart
final result = Simulator(
  scheduler: FsrsScheduler(desiredRetention: 0.85),
  cardCount: 2000,
  days: 365,
  newCardsPerDay: 20,
  seed: 42,
).run();

print(result.dailyReviews);       // reviews on each day
print(result.averageRetention);   // estimated share of cards remembered
print(result.reviewSuccessRate);  // share of reviews answered correctly
print(result.reviewsPerRememberedCard); // cost of each card kept
```

The simulated learner's memory follows the FSRS-6 model with default weights,
and their answer buttons follow rating frequencies measured from real review
logs. Runs with the same seed are identical. You can cap daily reviews with
`maxReviewsPerDay` or change the learner with `LearnerModel`.

The chart above comes from [`example/compare.dart`](example/compare.dart)
(2000 cards, 20 new per day, 365 days, seed 42):

| | Reviews in a year | Per day | Recall at review | Average retention | Remembered at the end | Reviews per remembered card |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| FSRS, 90% target | 26,282 | 72.0 | 89.4% | 94.3% | 1,892 of 2,000 | 13.9 |
| SM-2 | 18,897 | 51.8 | 89.2% | 94.1% | 1,854 of 2,000 | 10.2 |
| FSRS, no same-day steps | 20,630 | 56.5 | 89.0% | 94.6% | 1,899 of 2,000 | 10.9 |
| FSRS, 85% target | 21,097 | 57.8 | 84.6% | 91.3% | 1,835 of 2,000 | 11.5 |

*Remembered at the end* is the expected number of cards the learner would
recall on the last day. *Reviews per remembered card* is the year's reviews
divided by that number (`result.reviewsPerRememberedCard`), so lower means
less work for each card kept. The first three rows recall about 89% at
review, so they compare the cost of the same recall rate.

FSRS hits its 90% target almost exactly. In this setup SM-2 needs fewer
reviews, mostly because FSRS's default same-day learning steps (1 and 10
minutes) count as reviews. FSRS with `learningSteps: []` and
`relearningSteps: []` needs 20,630, and `desiredRetention: 0.85` brings it to
21,097. Since the simulated learner remembers the way FSRS assumes, read the
numbers as a comparison under the FSRS memory model, not as a verdict on real
learners.

## SM-2 or FSRS?

| | SM-2 | FSRS-6 |
| --- | --- | --- |
| Origin | SuperMemo, 1987 | open-spaced-repetition, 2022 to now |
| Memory model | Ease factor per card | Stability, difficulty and retrievability |
| You choose | Starting ease | Target retention (for example 90%) |
| Late or early reviews | Ignored | Used: recall probability is part of the update |
| Same-day learning steps | No | Yes, configurable |
| Personalization | No | 21 weights that can be fitted to a user's history |
| Recall probability | Not available (`null`) | `scheduler.retrievability(card, now)` |
| Good for | Simple, predictable, well-known intervals | Fewer reviews for the same retention |

## Why this package

The official [`fsrs`](https://pub.dev/packages/fsrs) package is the reference
FSRS port for Dart, and you should use it if FSRS is all you need. This
package is for a different job: putting more than one algorithm behind a
single `Scheduler` interface, so an app can offer SM-2 and FSRS, migrate
between them or A/B test them, and using the `Simulator` to answer
"how many reviews a day will this setting cost?" before your users find out.
The FSRS implementation is checked against py-fsrs 6.3.4 step by step (139
reviews across 17 scenarios, to 1e-9).

## Installation

```sh
dart pub add srs_scheduler
```

or with Flutter:

```sh
flutter pub add srs_scheduler
```

No Flutter or native dependencies; it runs anywhere Dart runs.

## Details

- **Ratings:** `Rating.again`, `hard`, `good`, `easy`.
- **Card states:** `newCard`, `learning`, `review`, `relearning`. SM-2 has
  no same-day steps: a passed card goes to `review`, a failed one to
  `learning` or `relearning` and comes back the next day.
- **Card fields:** `due`, `stability`, `difficulty`, `reps`, `lapses`, `state`,
  `step` and `lastReview`. For SM-2, `difficulty` holds the ease factor,
  `stability` the last interval in days and `step` the repetition count.
- **FSRS options:** `parameters` (21 weights, defaults from FSRS-6),
  `desiredRetention`, `learningSteps`, `relearningSteps`, `maximumInterval`
  and `enableFuzzing`. Fuzz is deterministic per card and review, so the same
  input always gives the same due date.
- **Times** are stored in UTC.

## License

MIT. See [LICENSE](LICENSE).
