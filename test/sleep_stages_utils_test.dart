import 'package:flutter_test/flutter_test.dart';
import 'package:sleep_stages_chart/sleep_stages_chart.dart';
import 'package:sleep_stages_chart/sleep_stages_utils.dart';

void main() {
  group('Sleep utils', () {
    final day = DateTime(2025, 1, 1);

    SleepSegment seg(
      int sh, int sm,
      int eh, int em,
      SleepStage st,
    ) {
      final s = DateTime(day.year, day.month, day.day, sh, sm);
      final e = DateTime(day.year, day.month, day.day, eh, em);
      return SleepSegment(start: s, end: e, stage: st);
    }

    test('clipSegmentsToDay clips and sorts', () {
      final segs = [
        // Starts before day
        SleepSegment(
          start: day.subtract(const Duration(hours: 2)),
          end: day.add(const Duration(hours: 1)),
          stage: SleepStage.deep,
        ),
        // Ends after day
        SleepSegment(
          start: day.add(const Duration(hours: 23)),
          end: day.add(const Duration(days: 1, hours: 2)),
          stage: SleepStage.awake,
        ),
      ];

      final clipped = clipSegmentsToDay(segs, day);
      expect(clipped.length, 2);
      expect(clipped.first.start, day);
      expect(clipped.last.end, day.add(const Duration(days: 1)));
    });

    test('mergeOverlaps prefers longer segment and coalesces', () {
      final segs = [
        seg(0, 0, 4, 0, SleepStage.light), // 4h
        seg(1, 0, 2, 0, SleepStage.rem),   // inside (1h)
        seg(2, 0, 3, 30, SleepStage.deep), // inside (1.5h)
        seg(4, 0, 5, 0, SleepStage.light), // adjacent continuation
      ];

      final merged = mergeOverlaps(segs);

      // Expected: [00:00-04:00 light] remains because it's longest in overlaps,
      // then [04:00-05:00 light] should merge with previous into one 00:00-05:00.
      expect(merged.length, 1);
      expect(merged.first.stage, SleepStage.light);
      expect(merged.first.start, DateTime(2025, 1, 1, 0, 0));
      expect(merged.first.end, DateTime(2025, 1, 1, 5, 0));
    });

    test('mergeAdjacentSameStage merges with tolerance', () {
      final s1 = seg(0, 0, 1, 0, SleepStage.deep);
      final s2 = SleepSegment(
        start: DateTime(2025, 1, 1, 1, 0, 30), // 30s gap
        end: DateTime(2025, 1, 1, 2, 0),
        stage: SleepStage.deep,
      );

      final merged = mergeAdjacentSameStage([s1, s2],
          tolerance: const Duration(seconds: 30));

      expect(merged.length, 1);
      expect(merged.first.start, s1.start);
      expect(merged.first.end, s2.end);
    });

    test('durations and total sleep exclude Awake', () {
      final segs = [
        seg(0, 0, 1, 0, SleepStage.awake),
        seg(1, 0, 2, 0, SleepStage.rem),
        seg(2, 0, 4, 0, SleepStage.deep),
      ];

      final byStage = durationsByStage(segs);
      expect(byStage[SleepStage.awake], 60 * 60 * 1000);
      expect(byStage[SleepStage.rem], 60 * 60 * 1000);
      expect(byStage[SleepStage.deep], 2 * 60 * 60 * 1000);

      final total = totalSleepMsExcludingAwake(segs);
      expect(total, 3 * 60 * 60 * 1000);
    });

    test('pipeline: clip -> mergeOverlaps -> mergeAdjacentSameStage', () {
      final raw = [
        // Cross midnight (should be clipped)
        SleepSegment(
          start: day.subtract(const Duration(hours: 1)),
          end: day.add(const Duration(hours: 1)),
          stage: SleepStage.light,
        ),
        // Overlaps inside
        seg(0, 30, 1, 0, SleepStage.rem),
        // A later same-stage slice with tiny gap
        SleepSegment(
          start: DateTime(2025, 1, 1, 3, 0, 10),
          end: DateTime(2025, 1, 1, 4, 0),
          stage: SleepStage.light,
        ),
        seg(4, 0, 5, 0, SleepStage.deep),
      ];

      final clipped = clipSegmentsToDay(raw, day);
      final mergedOverlaps = mergeOverlaps(clipped);
      final mergedAdjacent = mergeAdjacentSameStage(
        mergedOverlaps,
        tolerance: const Duration(seconds: 15),
      );

      // Should produce: [00:00-01:00 light], [03:00:10-04:00 light], [04:00-05:00 deep]
      expect(mergedAdjacent.first.stage, SleepStage.light);
      expect(mergedAdjacent.first.start, DateTime(2025, 1, 1, 0, 0));
      expect(mergedAdjacent[1].stage, SleepStage.light);
      expect(mergedAdjacent[2].stage, SleepStage.deep);
    });
  });
}
