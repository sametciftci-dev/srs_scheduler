import 'package:srs_scheduler/srs_scheduler.dart';

void main() {
  // Pick an algorithm. Switching is one line: Sm2Scheduler() works the same.
  final Scheduler scheduler = FsrsScheduler(desiredRetention: 0.9);

  var card = Card.create(id: 'hola');
  final now = DateTime.now();

  // Show what each answer button would do.
  for (final MapEntry(key: rating, value: next)
      in scheduler.preview(card, now).entries) {
    print(
      '${rating.name.padRight(5)} -> due in ${describe(next.due.difference(now))}',
    );
  }

  // The learner pressed "good".
  final (updated, log) = scheduler.review(card, Rating.good, now);
  card = updated;
  print('Next review: ${card.due} (in ${describe(log.interval)})');

  // Cards and logs are plain JSON for your database.
  print(card.toJson());
}

/// A short description such as "10 minutes" or "6 days".
String describe(Duration d) {
  String unit(num n, String name) => '$n $name${n == 1 ? '' : 's'}';
  if (d.inDays >= 1) return unit(d.inDays, 'day');
  if (d.inHours >= 1) return unit(d.inHours, 'hour');
  final minutes = d.inSeconds / 60;
  return unit(
    minutes == minutes.roundToDouble() ? minutes.round() : minutes,
    'minute',
  );
}
