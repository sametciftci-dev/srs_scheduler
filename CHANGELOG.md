## 0.1.0

- First release.
- `FsrsScheduler`: FSRS-6 with configurable weights, desired retention,
  learning and relearning steps, maximum interval and deterministic fuzz.
  Matches py-fsrs 6.3.4.
- `Sm2Scheduler`: classic SM-2 with configurable starting and minimum ease.
- One `Scheduler` interface with `review`, `preview`, `retrievability` and
  JSON settings.
- Immutable, JSON-serializable `Card` and `ReviewLog`.
- `Simulator` with a seeded learner model for comparing daily workload and
  retention, including reviews per remembered card.
