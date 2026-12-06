/// Spaced repetition scheduling for flashcard apps.
///
/// [FsrsScheduler] and [Sm2Scheduler] implement one [Scheduler] interface,
/// so an app can switch algorithms in one line. [Simulator] estimates the
/// daily workload and recall rate an algorithm produces for a collection.
library;

export 'src/card.dart';
export 'src/card_state.dart';
export 'src/fsrs.dart';
export 'src/rating.dart';
export 'src/review_log.dart';
export 'src/scheduler.dart';
export 'src/simulator.dart';
export 'src/sm2.dart';
