import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../../app/format.dart';
import '../../../design/glyphs.dart';
import '../../../design/pictograms.dart';
import '../../rewards/rewards.dart' show currentGoal, goalLine;

/// Prefer the family's saved picture, then infer one for older steps.
IconData? stepPicture(ChoreStep step) => Pictograms.chores[step.icon] ?? pictureForWords(step.text);

FlutterTts? _tts;

/// Reads [text] aloud, slowly, for a kid who doesn't read yet. Returns why it couldn't, or null.
Future<String?> speak(String text) async {
  try {
    final tts = _tts ??= FlutterTts();
    await tts.stop();
    await tts.setSpeechRate(0.42);
    await tts.speak(text);
    return null;
  } on Object {
    return "This device can't read aloud right now. Check its text-to-speech settings.";
  }
}

/// A chore read aloud: its title, then each step.
String choreWords(Chore chore, {List<ChoreStep>? steps}) =>
    [chore.title, ...(steps ?? chore.steps).map((s) => s.text)].where((t) => t.trim().isNotEmpty).join('. ');

/// A kid's part of a job. Checking their last step finishes their part even
/// when a sibling still has work. The family's completion stays with the engine.
class KidJob {
  const KidJob(this.day, this.steps, {required this.owned});

  final ChoreDay day;
  final List<ChoreStep> steps;
  final bool owned;

  static KidJob? forKid(ChoreDay day, String kidId) {
    final owned = day.owner == kidId;
    final all = day.chore.steps;
    if (all.isEmpty) return owned ? KidJob(day, const [], owned: true) : null;
    final mine = [for (final s in all) if ((s.owner ?? day.owner) == kidId) s];
    // Never offer a whole-chore toggle when all steps belong to other people.
    return mine.isEmpty ? null : KidJob(day, mine, owned: owned);
  }

  bool stepDone(ChoreStep s) => day.steps[s.id] != null;
  bool get done => steps.isEmpty ? day.done : steps.every(stepDone);
  int get points => steps.fold<int>(owned ? day.chore.points : 0, (sum, s) => sum + s.points);
  int get stepsDone => steps.where(stepDone).length;

  String get readAloud => done
      ? '${day.chore.title}. Done.'
      : choreWords(day.chore, steps: steps.where((s) => !stepDone(s)).toList());
}

/// Keep the chore order so a tile doesn't jump when checked.
List<KidJob> kidJobs(Den den, String date, String kidId) => [
      for (final d in den.choresOn(date)) ?KidJob.forKid(d, kidId),
    ];

/// What picks a job's disc color ([KidColors.forJob]): its title, so "Make bed" is the same
/// color for every kid, on every device and every day, and in every screenshot (chore ids are
/// minted fresh for each family). A job without a title falls back to its id.
String discKey(Chore chore) {
  final title = chore.title.trim().toLowerCase();
  return title.isEmpty ? chore.id : title;
}

/// What a kid's star card counts toward: a goal running now, or the next reward.
class KidTarget {
  const KidTarget({required this.name, required this.have, required this.need, required this.words, this.reward});

  /// "Park trip", "First to 25 stars".
  final String name;

  /// Stars toward it so far, and how many it takes: the pips.
  final int have;
  final int need;

  /// What the card says: "3 more stars for Park trip", "Park trip is ready".
  final String words;

  /// The reward, when the target is one; a kid can ask for it once [ready].
  final Reward? reward;

  /// A reward the kid has enough stars for.
  bool get ready => reward != null && have >= need;
}

/// What a kid's star card counts toward: the goal running now for them, in the same words as
/// Chores; or else the cheapest active reward they haven't asked for yet, which is ready once
/// they have the stars ("Park trip is ready") and gives way to the next one once they ask.
/// Null when there's nothing to aim for.
KidTarget? kidTarget(PointsSummary points, String kidId, String today, Formats f) {
  final goal = currentGoal(points, kidId, today);
  if (goal != null) {
    final (g, s) = goal;
    return KidTarget(
      name: g.goal.title,
      have: s.earned,
      need: g.goal.target < 1 ? 1 : g.goal.target,
      words: goalLine(g, s, today, f),
    );
  }
  final have = points.available(kidId);
  final asked = {
    for (final r in points.pending)
      if (r.member == kidId && r.status == RedemptionStatus.requested) r.reward,
  };
  final next = [for (final r in points.rewards) if (r.active && !asked.contains(r.id)) r]..sort((a, b) => a.cost - b.cost);
  if (next.isEmpty) return null;
  final reward = next.first;
  final left = reward.cost - have;
  return KidTarget(
    name: reward.title,
    have: have,
    need: reward.cost,
    words: left <= 0 ? '${reward.title} is ready' : '$left more ${left == 1 ? 'star' : 'stars'} for ${reward.title}',
    reward: reward,
  );
}
