import '../models/subtitle_health_report.dart';
import '../models/unified_subtitle_cue.dart';

/// Heuristic evaluation and auto-repair engine for subtitle tracks.
class SubtitleHealthEvaluator {
  static const double maxRecommendedCps = 21.0;
  static const int minReadableDurationMs = 400;

  // Common UTF-8-as-Latin1 mojibake signatures for Arabic/French/Spanish/Russian.
  static final RegExp _mojibakeRegex = RegExp(
    r'(?:\uFFFD|Ø[§¨©ª«¬®¯°±²³´µ¶·¸¹º»¼½¾¿]|Ù[€‚ƒ„…†‡ˆ‰Š‹Œ]|Ã[©¨ª«®¯±²³´µ¶¸¹º¼½¾¿¡¢£¤¥¦§])',
  );

  /// Evaluates subtitle quality and computes an overall health score (0-100).
  static SubtitleHealthReport evaluate(List<UnifiedSubtitleCue> cues) {
    if (cues.isEmpty) {
      return const SubtitleHealthReport(
        overallScore: 100,
        totalCues: 0,
        overlappingCuesCount: 0,
        negativeDurationCount: 0,
        shortFlashCount: 0,
        excessiveSpeedCount: 0,
        brokenEncodingCount: 0,
        issuesSummary: [],
      );
    }

    int overlaps = 0;
    int negativeDurations = 0;
    int shortFlashes = 0;
    int excessiveSpeed = 0;
    int brokenEncodings = 0;
    final issues = <String>[];

    for (int i = 0; i < cues.length; i++) {
      final cue = cues[i];

      if (cue.endMs <= cue.startMs) {
        negativeDurations++;
      } else if (cue.durationMs < minReadableDurationMs) {
        shortFlashes++;
      }

      if (i > 0) {
        final prevCue = cues[i - 1];
        if (cue.startMs < prevCue.endMs) {
          overlaps++;
        }
      }

      if (cue.readingSpeedCps > maxRecommendedCps) {
        excessiveSpeed++;
      }

      // Accurate encoding artifact detection (normal '?' punctuation is NOT an error!)
      if (_mojibakeRegex.hasMatch(cue.text)) {
        brokenEncodings++;
      }
    }

    int penalties = 0;
    if (overlaps > 0) {
      penalties += (overlaps * 3).clamp(5, 25);
      issues.add('تم رصد $overlaps تداخل زمني بين الأسطر');
    }
    if (negativeDurations > 0) {
      penalties += (negativeDurations * 5).clamp(10, 30);
      issues.add('$negativeDurations سطر بتوقيت غير صالح أو مدة سالبة/صفرية');
    }
    if (shortFlashes > 0) {
      penalties += (shortFlashes * 2).clamp(5, 15);
      issues.add('$shortFlashes ومضة سريعة جداً (أقل من 400 مللي ثانية)');
    }
    if (excessiveSpeed > 0) {
      penalties += (excessiveSpeed * 2).clamp(5, 20);
      issues.add('$excessiveSpeed سطر بسرعة قراءة مرتفعة (>21 حرف/ثانية)');
    }
    if (brokenEncodings > 0) {
      penalties += (brokenEncodings * 5).clamp(10, 35);
      issues.add('$brokenEncodings سطر يحتوي على رموز ترميز تالفة (Mojibake)');
    }

    final score = (100 - penalties).clamp(0, 100);

    return SubtitleHealthReport(
      overallScore: score,
      totalCues: cues.length,
      overlappingCuesCount: overlaps,
      negativeDurationCount: negativeDurations,
      shortFlashCount: shortFlashes,
      excessiveSpeedCount: excessiveSpeed,
      brokenEncodingCount: brokenEncodings,
      issuesSummary: issues,
    );
  }

  /// Automatically fixes common subtitle anomalies (overlaps, negative duration, micro flashes, ordering).
  static List<UnifiedSubtitleCue> autoRepair(List<UnifiedSubtitleCue> cues) {
    if (cues.isEmpty) return [];

    final sorted = List<UnifiedSubtitleCue>.from(cues)
      ..sort((a, b) => a.startMs.compareTo(b.startMs));

    final repaired = <UnifiedSubtitleCue>[];

    for (int i = 0; i < sorted.length; i++) {
      var cue = sorted[i];

      if (cue.endMs <= cue.startMs) {
        final calculatedDur = (cue.text.length * 65).clamp(1200, 5000);
        cue = cue.copyWith(endMs: cue.startMs + calculatedDur);
      }

      if (cue.durationMs < minReadableDurationMs) {
        cue = cue.copyWith(endMs: cue.startMs + minReadableDurationMs);
      }

      if (repaired.isNotEmpty) {
        final prevIndex = repaired.length - 1;
        final prev = repaired[prevIndex];
        if (cue.startMs < prev.endMs) {
          final targetEnd = cue.startMs - 25;
          final minEnd = prev.startMs + 100;
          final adjustedPrevEnd = targetEnd >= minEnd ? targetEnd : minEnd;
          repaired[prevIndex] = prev.copyWith(endMs: adjustedPrevEnd);
          if (cue.startMs < adjustedPrevEnd) {
            final dur = cue.durationMs.clamp(minReadableDurationMs, 6000);
            cue = cue.copyWith(
              startMs: adjustedPrevEnd + 25,
              endMs: adjustedPrevEnd + 25 + dur,
            );
          }
        }
      }

      repaired.add(cue.copyWith(index: repaired.length + 1));
    }

    return repaired;
  }
}
