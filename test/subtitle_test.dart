import 'package:flutter_test/flutter_test.dart';
import 'package:subtitle_core/subtitle_core.dart';
import 'package:vela_player/core/subtitles/subtitle_providers.dart';

void main() {
  group('Unified Subtitle Workspace & Style Tests', () {
    test('loads SRT with Arabic & English speakers and auto-assigns colors', () {
      const srtData = '''1
00:00:01,500 --> 00:00:04,000
[مذيع]: مرحباً بكم في نشرة الأخبار.

2
00:00:05,200 --> 00:00:08,750
Alice: <i>Hello</i> from Vela!
''';

      final notifier = SubtitleWorkspaceNotifier();
      notifier.loadContent(srtData, fileName: 'demo.srt');

      expect(notifier.state.cues.length, equals(2));
      expect(notifier.state.cues[0].speakerName, equals('مذيع'));
      expect(notifier.state.cues[0].text, equals('مرحباً بكم في نشرة الأخبار.'));
      expect(notifier.state.cues[1].speakerName, equals('Alice'));
      expect(notifier.state.cues[1].rawFormatting, contains('<i>Hello</i>'));
      expect(notifier.state.style.speakerColors.containsKey('مذيع'), isTrue);
      expect(notifier.state.style.speakerColors.containsKey('Alice'), isTrue);
    });

    test('binary search active cue lookup and offset delay adjustment', () {
      const sample = '''1
00:00:02,000 --> 00:00:05,000
Cue One

2
00:00:06,000 --> 00:00:09,000
Cue Two
''';

      final notifier = SubtitleWorkspaceNotifier();
      notifier.loadContent(sample, fileName: 'test.srt');

      notifier.updatePosition(const Duration(seconds: 1));
      expect(notifier.state.activeCue, isNull);

      notifier.updatePosition(const Duration(seconds: 3));
      expect(notifier.state.activeCue?.text, equals('Cue One'));

      notifier.adjustOffset(const Duration(milliseconds: 1500));
      notifier.updatePosition(const Duration(seconds: 7));
      expect(notifier.state.activeCue, isNull);

      notifier.updatePosition(const Duration(seconds: 8));
      expect(notifier.state.activeCue?.text, equals('Cue Two'));
    });

    test('preset switching, undo/redo, split, and merge work cleanly', () {
      const sample = '''1
00:00:01,000 --> 00:00:05,000
One two three four

2
00:00:06,000 --> 00:00:08,000
Five six
''';

      final notifier = SubtitleWorkspaceNotifier();
      notifier.loadContent(sample, fileName: 'edit.srt');

      notifier.applyPreset(SubtitleStyleConfig.animeGold);
      expect(notifier.state.style.fontFamily, equals('Tajawal'));
      expect(notifier.state.style.textColorArgb, equals(0xFFFFD54F));

      notifier.splitCue(notifier.state.cues.first.id);
      expect(notifier.state.cues.length, equals(3));
      expect(notifier.state.canUndo, isTrue);

      notifier.undo();
      expect(notifier.state.cues.length, equals(2));
      expect(notifier.state.canRedo, isTrue);

      notifier.redo();
      expect(notifier.state.cues.length, equals(3));

      notifier.mergeCueWithNext(notifier.state.cues.first.id);
      expect(notifier.state.cues.length, equals(2));
    });

    test('SubtitleStyleConfig JSON round-trip preserves all styling options', () {
      final orig = SubtitleStyleConfig.sunsetGradient.copyWith(
        fontSize: 29,
        backgroundMode: SubtitleBackgroundMode.glassBlur,
        speakerColors: const {'Eren': 0xFF38BDF8},
        enableKeywordHighlight: true,
        highlightKeywords: const ['Vela', 'Attack'],
      );
      final restored = SubtitleStyleConfig.fromJsonString(orig.toJsonString());
      expect(restored.fontFamily, equals(orig.fontFamily));
      expect(restored.fontSize, equals(29));
      expect(restored.enableGradientText, isTrue);
      expect(restored.backgroundMode, equals(SubtitleBackgroundMode.glassBlur));
      expect(restored.speakerColors['Eren'], equals(0xFF38BDF8));
      expect(restored.highlightKeywords, equals(['Vela', 'Attack']));
    });

    test('SubtitleStyleConfig preserves badge icon/placement/scale/opacity and supports legacy JSON', () {
      final orig = SubtitleStyleConfig.classicCinema.copyWith(
        speakerBadgeIconStyle: SubtitleBadgeIconStyle.sparkle,
        speakerBadgePlacement: SubtitleBadgePlacement.inlineStart,
        speakerBadgeScale: 1.35,
        speakerBadgeOpacity: 0.78,
      );
      final restored = SubtitleStyleConfig.fromJsonString(orig.toJsonString());
      expect(restored.speakerBadgeIconStyle, equals(SubtitleBadgeIconStyle.sparkle));
      expect(restored.speakerBadgePlacement, equals(SubtitleBadgePlacement.inlineStart));
      expect(restored.speakerBadgeScale, closeTo(1.35, 1e-6));
      expect(restored.speakerBadgeOpacity, closeTo(0.78, 1e-6));

      // Legacy JSON missing new badge fields must fall back cleanly
      final legacy = SubtitleStyleConfig.fromJson(const {
        'id': 'legacy',
        'name': 'Legacy',
        'fontFamily': 'Cairo',
        'fontSize': 22,
      });
      expect(legacy.speakerBadgeIconStyle, equals(SubtitleBadgeIconStyle.hairEyeDual));
      expect(legacy.speakerBadgePlacement, equals(SubtitleBadgePlacement.above));
      expect(legacy.speakerBadgeScale, equals(1.0));
      expect(legacy.speakerBadgeOpacity, equals(0.92));
    });
  });
}
