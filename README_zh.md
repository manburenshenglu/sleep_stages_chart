# sleep_stages_chart

一个轻量级、可定制的 Flutter 睡眠阶段图表组件。  
**无需依赖任何平台插件**，但可与官方 [`health`](https://pub.dev/packages/health) 插件（Apple Health / Google Fit）完美兼容。

![示例截图](assets/screenshots/preview_zh.png)

---

## 🧠 简介

`sleep_stages_chart` 是一个纯 Dart/Flutter 实现的可视化组件，用于展示睡眠阶段数据。  
它不包含任何平台依赖，可直接渲染来自任意来源（如 HealthKit、Google Fit、自定义 API）的睡眠数据。

---

## ✨ 功能特性

- 支持四种睡眠阶段：深睡、浅睡、REM、清醒  
- **完美兼容 HealthKit / Google Fit 睡眠数据**  
- 完全可自定义的颜色、字体、刻度线、圆角、图例  
- 提供数据预处理工具函数（剪裁、合并、归一化）  
- 无平台依赖，可安全运行在 Web / iOS / Android / Desktop  

---

## 📦 安装

```bash
flutter pub add sleep_stages_chart
```

---

## 💤 与 `health` 插件集成（可选）

> ⚠️ 注意：`sleep_stages_chart` **不依赖** `health` 插件。  
> 下方示例仅展示如何把 `health` 中的睡眠数据映射到组件所需的 `SleepSegment` 格式。

```dart
import 'package:collection/collection.dart';
import 'package:health/health.dart';
import 'package:sleep_stages_chart/sleep_stages_chart.dart';

class SleepRepository {
  final _health = Health();

  /// 请求权限并拉取某天 [date] 的睡眠分段（跨夜会自动处理）
  Future<List<SleepSegment>> fetchDay(DateTime date) async {
    // 申请权限：只读睡眠
    final types = <HealthDataType>[
      HealthDataType.SLEEP_ASLEEP,
      HealthDataType.SLEEP_DEEP,
      HealthDataType.SLEEP_REM,
      HealthDataType.SLEEP_AWAKE,
      HealthDataType.SLEEP_LIGHT, // iOS 17+ 提供
      // HealthDataType.SLEEP_ASLEEP_CORE // 某些机型/版本用 core 表示浅睡
      HealthDataType.NUTRITION,
    ];

    // 取当天 [00:00, 次日 00:00) 的窗口，并额外向前后各扩 6 小时，避免跨夜截断
    final dayStart = DateTime(date.year, date.month, date.day);
    final windowStart = dayStart.subtract(const Duration(hours: 6));
    final windowEnd = dayStart.add(const Duration(days: 1, hours: 6));

    final raw = await _health.getHealthDataFromTypes(
      startTime: windowStart,
      endTime: windowEnd,
      types: types,
    );

    // HealthKit 会给出多种类型的片段，统一映射到 SleepStage
    List<SleepSegment> segments = raw
        .map((d) {
          final stage = _mapToStage(d.type);
          if (stage == null) return null;
          return SleepSegment(start: d.dateFrom, end: d.dateTo, stage: stage);
        })
        .whereNotNull()
        .toList();

    // 剪裁到当天 00:00~24:00 可视区间，排序、合并重叠（保留“更具体/更长”的阶段）
    segments = _clipToDay(segments, dayStart, dayStart.add(const Duration(days: 1)));
    segments.sort((a, b) => a.start.compareTo(b.start));
    segments = _mergeOverlaps(segments);

    return segments;
  }

  /// 统一映射 HealthKit/Google Fit 类型到 SleepStage
  SleepStage? _mapToStage(HealthDataType type) {
    switch (type) {
      case HealthDataType.SLEEP_DEEP:
        return SleepStage.deep;
      case HealthDataType.SLEEP_REM:
        return SleepStage.rem;
      case HealthDataType.SLEEP_AWAKE:
        return SleepStage.awake;
      case HealthDataType.SLEEP_LIGHT:
      case HealthDataType.SLEEP_ASLEEP:
        return SleepStage.light;
      default:
        return null;
    }
  }

  /// 将片段裁剪到指定日期窗口
  List<SleepSegment> _clipToDay(List<SleepSegment> segs, DateTime from, DateTime to) {
    final List<SleepSegment> out = [];
    for (final s in segs) {
      final start = s.start.isBefore(from) ? from : s.start;
      final end = s.end.isAfter(to) ? to : s.end;
      if (end.isAfter(start)) {
        out.add(SleepSegment(start: start, end: end, stage: s.stage));
      }
    }
    return out;
  }

  /// 合并重叠片段：不同阶段重叠时保留时长更长的阶段
  List<SleepSegment> _mergeOverlaps(List<SleepSegment> segs) {
    if (segs.isEmpty) return segs;
    final result = <SleepSegment>[];

    // 取所有边界点
    final points = <DateTime>{};
    for (final s in segs) {
      points.add(s.start);
      points.add(s.end);
    }
    final borders = points.toList()..sort();

    for (var i = 0; i < borders.length - 1; i++) {
      final a = borders[i];
      final b = borders[i + 1];
      if (!b.isAfter(a)) continue;

      final candidates = segs.where((s) => s.start.isBefore(b) && s.end.isAfter(a)).toList();
      if (candidates.isEmpty) continue;

      candidates.sort((x, y) {
        final dx = x.end.difference(x.start).inMilliseconds;
        final dy = y.end.difference(y.start).inMilliseconds;
        return dy.compareTo(dx);
      });
      final top = candidates.first.stage;

      if (result.isNotEmpty &&
          result.last.stage == top &&
          result.last.end.isAtSameMomentAs(a)) {
        result[result.length - 1] =
            SleepSegment(start: result.last.start, end: b, stage: top);
      } else {
        result.add(SleepSegment(start: a, end: b, stage: top));
      }
    }
    return result;
  }
}
```

在应用中，只需将 `SleepSegment` 列表传入组件：

```dart
final segments = await SleepRepository().fetchDay(DateTime.now());

SleepStagesChart(
  day: DateTime.now(),
  segments: segments,
);
```

---

## 🎨 自定义样式 (`SleepStagesStyle`)

```dart
final style = SleepStagesStyle(
  stageColors: const {
    SleepStage.deep: Color(0xFF004D40), // 深睡绿色
    SleepStage.light: Color(0xFF26A69A), // 浅睡青色
    SleepStage.rem: Color(0xFF29B6F6),   // REM 蓝色
    SleepStage.awake: Color(0xFFE57373), // 清醒红色
  },
  barRadius: 10.0,
  barOpacity: 0.9,
  verticalTickCount: 6,
  legendSwatchSize: 14,
);

SleepStagesChart(
  day: DateTime.now(),
  segments: segments,
  style: style,
  timeLabelerAtTick: (t) => '${t.hour}:00',
);
```

---

## ⚙️ 数据处理工具

```dart
final day = DateTime(2025, 1, 1);
final clipped = clipSegmentsToDay(rawSegments, day);
final merged = mergeOverlaps(clipped);
final cleaned = mergeAdjacentSameStage(
  merged,
  tolerance: const Duration(seconds: 30),
);
```

---

## 📘 示例

参见 `/example/lib/main.dart` 可运行的 Demo。

---

## 🪪 开源许可证

MIT © 2025 Your Name  
该组件可免费用于个人与商业项目。
