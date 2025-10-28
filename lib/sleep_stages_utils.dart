/// Utilities for preprocessing sleep segments before rendering.
///
/// This file contains **pure functions** that:
/// - clip segments to a day window
/// - merge overlapping segments
/// - merge adjacent segments of the same stage
/// - compute per-stage durations and total sleep time
///
/// These utilities are UI-agnostic and have no platform dependencies.

import 'sleep_stages_chart.dart';

/// Returns a new list with segments clipped to [dayStart, dayStart + [length]].
List<SleepSegment> clipSegmentsToDay(
  List<SleepSegment> segments,
  DateTime dayStart, {
  Duration length = const Duration(days: 1),
}) {
  final from = DateTime(dayStart.year, dayStart.month, dayStart.day);
  final to = from.add(length);

  final out = <SleepSegment>[];
  for (final s in segments) {
    final start = s.start.isBefore(from) ? from : s.start;
    final end = s.end.isAfter(to) ? to : s.end;
    if (end.isAfter(start)) {
      out.add(SleepSegment(start: start, end: end, stage: s.stage));
    }
  }
  // Sorted to make downstream merging deterministic.
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

/// Merges overlaps using a line sweep approach:
/// - For each atomic interval between all unique boundaries,
///   pick the covering segment with the **longest original duration**.
/// - Adjacent intervals of the same stage are coalesced into one.
///
/// This mimics the "keep the more specific/longer segment" behavior
/// typically seen in wearable sleep exports.
List<SleepSegment> mergeOverlaps(List<SleepSegment> segments) {
  if (segments.isEmpty) return segments;

  // Collect all boundary timestamps.
  final points = <DateTime>{};
  for (final s in segments) {
    points.add(s.start);
    points.add(s.end);
  }
  final borders = points.toList()..sort();

  final result = <SleepSegment>[];

  for (var i = 0; i < borders.length - 1; i++) {
    final a = borders[i];
    final b = borders[i + 1];
    if (!b.isAfter(a)) continue;

    // Find segments that cover [a, b).
    final candidates = segments.where((s) {
      final cutLeft = s.end.isAtSameMomentAs(a);
      final cutRight = s.start.isAtSameMomentAs(b);
      final intersects = s.start.isBefore(b) && s.end.isAfter(a);
      return !cutLeft && !cutRight && intersects;
    }).toList();

    if (candidates.isEmpty) continue;

    // Choose the candidate with the longest original span.
    candidates.sort((x, y) {
      final dx = x.end.difference(x.start).inMilliseconds;
      final dy = y.end.difference(y.start).inMilliseconds;
      return dy.compareTo(dx);
    });
    final chosenStage = candidates.first.stage;

    // Coalesce with previous if adjacent and same stage.
    if (result.isNotEmpty &&
        result.last.stage == chosenStage &&
        result.last.end.isAtSameMomentAs(a)) {
      result[result.length - 1] =
          SleepSegment(start: result.last.start, end: b, stage: chosenStage);
    } else {
      result.add(SleepSegment(start: a, end: b, stage: chosenStage));
    }
  }

  return result;
}

/// Merges adjacent segments of the same stage when the gap is within [tolerance].
/// Useful if your data source produces tiny gaps between same-stage slices.
List<SleepSegment> mergeAdjacentSameStage(
  List<SleepSegment> segments, {
  Duration tolerance = Duration.zero,
}) {
  if (segments.isEmpty) return segments;
  final sorted = [...segments]..sort((a, b) => a.start.compareTo(b.start));
  final out = <SleepSegment>[];
  var cur = sorted.first;

  for (var i = 1; i < sorted.length; i++) {
    final s = sorted[i];
    final gap = s.start.difference(cur.end);
    final canMerge =
        cur.stage == s.stage && (gap.inMilliseconds <= tolerance.inMilliseconds);
    if (canMerge && !s.start.isBefore(cur.end)) {
      cur = SleepSegment(start: cur.start, end: s.end, stage: cur.stage);
    } else {
      out.add(cur);
      cur = s;
    }
  }
  out.add(cur);
  return out;
}

/// Returns total milliseconds per stage (including Awake).
Map<SleepStage, int> durationsByStage(List<SleepSegment> segments) {
  final map = <SleepStage, int>{};
  for (final s in segments) {
    final ms = s.end.difference(s.start).inMilliseconds;
    map[s.stage] = (map[s.stage] ?? 0) + ms;
  }
  return map;
}

/// Returns total sleep milliseconds **excluding** Awake.
int totalSleepMsExcludingAwake(List<SleepSegment> segments) {
  var total = 0;
  for (final s in segments) {
    if (s.stage == SleepStage.awake) continue;
    total += s.end.difference(s.start).inMilliseconds;
  }
  return total;
}
