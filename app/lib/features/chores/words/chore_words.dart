import 'package:den_core/den_core.dart';
import 'package:intl/intl.dart';

import '../../../app/format.dart';
import '../../../app/words.dart';

/// How a chore repeats, as the editor offers it. Reads and writes the subset of RFC 5545
/// RRULEs the editor produces; anything else is kept as is and described as "Repeats".
enum Repeat { daily, weekdays, days, everyWeeks, monthly, once }

const _codes = {1: 'MO', 2: 'TU', 3: 'WE', 4: 'TH', 5: 'FR', 6: 'SA', 7: 'SU'};
const _dayNames = {1: 'Monday', 2: 'Tuesday', 3: 'Wednesday', 4: 'Thursday', 5: 'Friday', 6: 'Saturday', 7: 'Sunday'};
const _dayShort = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'};

class ScheduleSpec {
  ScheduleSpec({
    required this.repeat,
    required this.start,
    Set<int>? days,
    this.interval = 1,
    this.monthDay = 1,
    String? once,
    this.raw,
  }) : days = days ?? <int>{},
       once = once ?? start;

  Repeat repeat;

  /// Local date the schedule starts.
  String start;

  /// `DateTime.weekday` values for [Repeat.days] and [Repeat.everyWeeks].
  Set<int> days;

  /// Weeks between occurrences for [Repeat.everyWeeks], days for a daily rule.
  int interval;
  int monthDay;
  String once;

  /// An RRULE this editor can't express, kept untouched unless the person changes the schedule.
  String? raw;

  static ScheduleSpec fromSchedule(ChoreSchedule s, {required String today}) {
    if (s.once != null) return ScheduleSpec(repeat: Repeat.once, start: s.once!, once: s.once);
    final start = s.start ?? today;
    final rule = RecurrenceRule.parse(s.rrule ?? 'FREQ=DAILY');
    // The editor supports a subset of engine rules. A name or owner change
    // must never silently widen a custom recurrence.
    ScheduleSpec custom() => ScheduleSpec(repeat: Repeat.daily, start: start, raw: s.rrule);
    if (rule.count != null ||
        rule.until != null ||
        rule.byMonth.isNotEmpty ||
        rule.bySetPos.isNotEmpty ||
        rule.weekStart != DateTime.monday ||
        rule.byDay.any((day) => day.ordinal != 0) ||
        (rule.byDay.isNotEmpty && rule.frequency != Frequency.weekly) ||
        (rule.byMonthDay.isNotEmpty && rule.frequency != Frequency.monthly)) {
      return custom();
    }
    switch (rule.frequency) {
      case Frequency.daily:
        return ScheduleSpec(repeat: Repeat.daily, start: start, interval: rule.interval);
      case Frequency.weekly:
        final days = rule.byDay.isEmpty ? {_weekdayOf(start)} : {for (final d in rule.byDay) d.weekday};
        if (rule.interval > 12) return custom();
        if (rule.interval > 1) {
          return ScheduleSpec(repeat: Repeat.everyWeeks, start: start, days: days, interval: rule.interval);
        }
        if (days.length == 7) return ScheduleSpec(repeat: Repeat.daily, start: start);
        final weekdays = days.length == 5 && days.containsAll([1, 2, 3, 4, 5]);
        return ScheduleSpec(repeat: weekdays ? Repeat.weekdays : Repeat.days, start: start, days: days);
      case Frequency.monthly:
        final monthDay = rule.byMonthDay.firstOrNull ?? int.parse(start.substring(8));
        if (rule.interval > 1 || rule.byMonthDay.length > 1 || monthDay < 1) return custom();
        return ScheduleSpec(repeat: Repeat.monthly, start: start, monthDay: monthDay);
      case Frequency.yearly:
        return custom();
    }
  }

  ChoreSchedule toSchedule() {
    if (repeat == Repeat.once) return ChoreSchedule.once(once);
    if (raw != null) return ChoreSchedule.repeating(raw!, start);
    final sorted = (days.toList()..sort()).map((d) => _codes[d]).join(',');
    final rule = switch (repeat) {
      Repeat.daily => interval > 1 ? 'FREQ=DAILY;INTERVAL=$interval' : 'FREQ=DAILY',
      Repeat.weekdays => 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR',
      Repeat.days => 'FREQ=WEEKLY;BYDAY=$sorted',
      Repeat.everyWeeks => 'FREQ=WEEKLY;INTERVAL=$interval;BYDAY=$sorted',
      Repeat.monthly => 'FREQ=MONTHLY;BYMONTHDAY=$monthDay',
      Repeat.once => '',
    };
    return ChoreSchedule.repeating(rule, start);
  }

  /// The actual upcoming due dates, using the same wall-clock rules as the
  /// engine. A weekday schedule can start on Saturday but first run on Monday.
  Iterable<String> occurrences(String from) sync* {
    if (repeat == Repeat.once) {
      if (once.compareTo(from) >= 0) yield once;
      return;
    }
    if (raw == null && (repeat == Repeat.days || repeat == Repeat.everyWeeks) && days.isEmpty) return;
    final rule = RecurrenceRule.parse(toSchedule().rrule!);
    final first = DateTime.parse('${start}T00:00:00Z');
    final cutoff = DateTime.parse('${from}T00:00:00Z');
    for (final date in rule.expand(first, from: cutoff)) {
      if (!date.isBefore(cutoff)) yield DateFormat('yyyy-MM-dd').format(date);
    }
  }

  /// "Every day", "Weekdays", "Every Mon, Thu", "Every 2 weeks on Saturday",
  /// "Monthly on the 15th", "Once, on Sat, Oct 24".
  String words(Formats f) {
    if (raw != null) return 'Repeats on a custom schedule';
    return switch (repeat) {
      Repeat.daily => interval > 1 ? 'Every $interval days' : 'Every day',
      Repeat.weekdays => 'Weekdays',
      Repeat.days => _daysWords(days, single: 'Every'),
      Repeat.everyWeeks => 'Every $interval weeks on ${_daysList(days)}',
      Repeat.monthly => 'Monthly on the ${ordinal(monthDay)}',
      Repeat.once => 'Once, on ${f.short(once)}',
    };
  }

  static String _daysWords(Set<int> days, {required String single}) {
    if (days.length == 7) return 'Every day';
    if (days.length == 2 && days.containsAll([6, 7])) return 'Weekends';
    if (days.length == 5 && days.containsAll([1, 2, 3, 4, 5])) return 'Weekdays';
    return '$single ${_daysList(days)}';
  }

  static String _daysList(Set<int> days) {
    final sorted = days.toList()..sort();
    if (sorted.isEmpty) return 'no days';
    if (sorted.length == 1) return _dayNames[sorted.first]!;
    return sorted.map((d) => _dayShort[d]).join(', ');
  }

  static int _weekdayOf(String date) {
    final p = date.split('-').map(int.parse).toList();
    return DateTime.utc(p[0], p[1], p[2]).weekday;
  }
}

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// Whole days from [a] to [b], both local dates.
int daysBetween(String a, String b) {
  DateTime d(String s) {
    final p = s.split('-').map(int.parse).toList();
    return DateTime.utc(p[0], p[1], p[2]);
  }

  return d(b).difference(d(a)).inDays;
}

/// The local date the week holding [date] starts, given the family's week start (0 Sunday).
String weekStartOf(String date, int weekStart) {
  final p = date.split('-').map(int.parse).toList();
  final d = DateTime.utc(p[0], p[1], p[2]);
  final back = (d.weekday % 7 - weekStart + 7) % 7;
  final s = d.subtract(Duration(days: back));
  return '${s.year.toString().padLeft(4, '0')}-${s.month.toString().padLeft(2, '0')}-${s.day.toString().padLeft(2, '0')}';
}

/// Who a rotation gives the chore to on [date]: the index into [OwnerRotation.ids]. Matches the
/// engine: days since the anchor, or weeks between the weeks holding the anchor and the date.
int rotationIndex(OwnerRotation r, String date, int weekStart) {
  if (r.ids.isEmpty) return 0;
  final periods = r.every == 'day'
      ? daysBetween(r.anchor, date)
      : daysBetween(weekStartOf(r.anchor, weekStart), weekStartOf(date, weekStart)) ~/ 7;
  return periods % r.ids.length;
}

/// "Rotates weekly: Mia this week, Leo next", "Rotates daily: Mia today, Leo tomorrow, then Ava".
String rotationWords(
  OwnerRotation r,
  String date,
  String today,
  Formats f,
  String Function(String id) name, {
  int weekStart = 0,
}) {
  if (r.ids.isEmpty) return 'Takes turns';
  final i = rotationIndex(r, date, weekStart);
  final order = [for (var k = 0; k < r.ids.length; k++) r.ids[(i + k) % r.ids.length]];
  final weekly = r.every != 'day';
  final String now;
  final String next;
  if (weekly) {
    final week = weekStartOf(date, weekStart);
    final samePeriod = week == weekStartOf(today, weekStart);
    now = samePeriod ? 'this week' : 'the week of ${DateFormat('MMM d').format(f.dateTime(week))}';
    next = samePeriod ? 'next' : 'the week after';
  } else {
    now = date == today ? 'today' : 'on ${f.short(date)}';
    next = date == today ? 'tomorrow' : 'the day after';
  }
  final parts = <String>['${name(order[0])} $now'];
  if (order.length > 1) parts.add('${name(order[1])} $next');
  if (order.length > 2) parts.add('then ${order.skip(2).map(name).join(', ')}');
  return 'Rotates ${weekly ? 'weekly' : 'daily'}: ${parts.join(', ')}';
}

/// A chore row's second line (Chores.dc.html): when it's due, its stars, how far through its
/// steps it is, and whether it's late or carried over: "By 7:30 PM, 2 stars", "Any time, 1 of
/// 4 steps", "Late, from Wed, Oct 14". [stars] is null while points are off.
String choreMeta(ChoreDay d, {required String date, required String today, required Formats f, required int? stars}) {
  final due = d.chore.dueTime;
  return [
    if (d.late && !d.done) 'Late',
    if (d.date != date) 'from ${f.relative(d.date, today)}'
    else if (!(d.late && !d.done)) due == null ? 'Any time' : 'By ${clockWords(due)}',
    if (d.stepsDone > 0 && !d.done) '${d.stepsDone} of ${d.stepCount} steps',
    if (stars != null && stars > 0) '$stars ${stars == 1 ? 'star' : 'stars'}',
  ].join(', ');
}

/// Reminder offsets offered for a chore, in minutes before its due time. Their words are
/// `reminderWords(m, due: true)` (app/words.dart), the way events say them.
const List<int> choreReminders = [0, 15, 30, 60, 120];
