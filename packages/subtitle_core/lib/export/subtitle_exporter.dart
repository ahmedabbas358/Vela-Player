import '../models/subtitle_style_config.dart';
import '../models/unified_subtitle_cue.dart';

/// Exports [UnifiedSubtitleCue] tracks to SRT, WebVTT, styled ASS/SSA, and plain TXT.
class SubtitleExporter {
  /// Converts a list of cues into a standard SubRip (.srt) string.
  static String toSrt(
    List<UnifiedSubtitleCue> cues, {
    bool preserveInlineTags = true,
    bool includeSpeakers = true,
  }) {
    final buffer = StringBuffer();

    for (int i = 0; i < cues.length; i++) {
      final cue = cues[i];
      buffer.writeln(i + 1);
      buffer.writeln(
        '${_formatSrtTimestamp(cue.startMs)} --> ${_formatSrtTimestamp(cue.endMs)}',
      );

      final body = (preserveInlineTags &&
              cue.rawFormatting != null &&
              cue.rawFormatting!.isNotEmpty)
          ? _stripAssTagsForSrt(cue.rawFormatting!)
          : cue.text;

      if (includeSpeakers &&
          cue.speakerName != null &&
          cue.speakerName!.isNotEmpty) {
        buffer.writeln('[${cue.speakerName}]: $body');
      } else {
        buffer.writeln(body);
      }

      buffer.writeln();
    }

    return buffer.toString().trim();
  }

  /// Converts a list of cues into a standard WebVTT (.vtt) string.
  static String toVtt(
    List<UnifiedSubtitleCue> cues, {
    bool includeSpeakers = true,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('WEBVTT\n');

    for (int i = 0; i < cues.length; i++) {
      final cue = cues[i];
      final lineHint = (cue.alignment != null && cue.alignment! >= 7)
          ? ' line:8%'
          : '';
      buffer.writeln(
        '${_formatVttTimestamp(cue.startMs)} --> ${_formatVttTimestamp(cue.endMs)}$lineHint',
      );

      if (includeSpeakers &&
          cue.speakerName != null &&
          cue.speakerName!.isNotEmpty) {
        buffer.writeln('<v ${cue.speakerName}>${cue.text}');
      } else {
        buffer.writeln(cue.text);
      }

      buffer.writeln();
    }

    return buffer.toString().trim();
  }

  /// Exports a styled Advanced SubStation Alpha (.ass) file preserving custom font,
  /// primary color, outline, shadow, background box, and per-speaker colors!
  static String toAss(
    List<UnifiedSubtitleCue> cues, {
    SubtitleStyleConfig style = SubtitleStyleConfig.classicCinema,
    String title = 'Vela Player Export',
    int playResX = 1920,
    int playResY = 1080,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('[Script Info]');
    buffer.writeln('Title: $title');
    buffer.writeln('ScriptType: v4.00+');
    buffer.writeln('WrapStyle: 0');
    buffer.writeln('ScaledBorderAndShadow: yes');
    buffer.writeln('PlayResX: $playResX');
    buffer.writeln('PlayResY: $playResY');
    buffer.writeln();

    buffer.writeln('[V4+ Styles]');
    buffer.writeln(
      'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding',
    );

    final scaledFontSize = (style.fontSize * 2.2).round().clamp(24, 120);
    final boldFlag = style.fontWeight >= 600 ? -1 : 0;
    final italicFlag = style.isItalic ? -1 : 0;
    final borderStyle = style.showBackgroundBox ? 3 : 1;
    final outlinePx = style.showBackgroundBox
        ? (style.boxPaddingVertical * 0.9).toStringAsFixed(1)
        : style.outlineWidth.toStringAsFixed(1);
    final shadowPx = (style.glowRadius / 4.0).clamp(0.0, 5.0).toStringAsFixed(1);
    final marginV = ((1.0 - style.verticalPosition.clamp(0.1, 0.96)) * playResY)
        .round()
        .clamp(24, 400);
    final outlineCol = _argbToAssColor(
      style.showBackgroundBox
          ? style.backgroundColorArgb
          : style.outlineColorArgb,
      opacity: style.showBackgroundBox
          ? style.backgroundOpacity
          : style.outlineOpacity,
    );
    final backCol = _argbToAssColor(style.glowColorArgb, opacity: 0.72);

    // Default style
    buffer.writeln(
      'Style: Default,${style.fontFamily},$scaledFontSize,'
      '${_argbToAssColor(style.textColorArgb, opacity: style.textOpacity)},'
      '${_argbToAssColor(style.gradientEndColorArgb)},'
      '$outlineCol,$backCol,$boldFlag,$italicFlag,0,0,100,100,'
      '${style.letterSpacing.toStringAsFixed(1)},0,$borderStyle,$outlinePx,$shadowPx,2,60,60,$marginV,1',
    );

    // Per-speaker styles
    final speakerStyleNames = <String, String>{};
    final speakers = <String>{};
    for (final cue in cues) {
      if (cue.speakerName != null && cue.speakerName!.trim().isNotEmpty) {
        speakers.add(cue.speakerName!.trim());
      }
    }
    int spIdx = 0;
    for (final sp in speakers) {
      final safeName = 'Speaker_${spIdx + 1}';
      speakerStyleNames[sp] = safeName;
      final color = style.speakerColors[sp] ??
          SubtitleStyleConfig.harmoniousSpeakerPalette[
              spIdx % SubtitleStyleConfig.harmoniousSpeakerPalette.length];
      buffer.writeln(
        'Style: $safeName,${style.fontFamily},$scaledFontSize,'
        '${_argbToAssColor(color, opacity: style.textOpacity)},'
        '${_argbToAssColor(color)},'
        '$outlineCol,$backCol,$boldFlag,$italicFlag,0,0,100,100,'
        '${style.letterSpacing.toStringAsFixed(1)},0,$borderStyle,$outlinePx,$shadowPx,2,60,60,$marginV,1',
      );
      spIdx++;
    }

    buffer.writeln();
    buffer.writeln('[Events]');
    buffer.writeln(
      'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text',
    );

    for (final cue in cues) {
      final styleName = (cue.speakerName != null &&
              style.enableSpeakerAutoColor &&
              speakerStyleNames.containsKey(cue.speakerName!.trim()))
          ? speakerStyleNames[cue.speakerName!.trim()]!
          : 'Default';
      final speaker = cue.speakerName ?? '';
      final alignPrefix = (cue.alignment != null && cue.alignment! != 2)
          ? '{\\an${cue.alignment}}'
          : '';
      final text = cue.text.replaceAll('\n', r'\N');
      buffer.writeln(
        'Dialogue: 0,${_formatAssTimestamp(cue.startMs)},${_formatAssTimestamp(cue.endMs)},'
        '$styleName,$speaker,0,0,0,,$alignPrefix$text',
      );
    }

    return buffer.toString().trim();
  }

  /// Exports plain readable script text (.txt).
  static String toPlainText(
    List<UnifiedSubtitleCue> cues, {
    bool includeTimestamps = false,
    bool includeSpeakers = true,
  }) {
    final buffer = StringBuffer();
    for (final cue in cues) {
      if (includeTimestamps) {
        buffer.write('[${_formatSrtTimestamp(cue.startMs)}] ');
      }
      if (includeSpeakers &&
          cue.speakerName != null &&
          cue.speakerName!.isNotEmpty) {
        buffer.write('${cue.speakerName}: ');
      }
      buffer.writeln(cue.text);
    }
    return buffer.toString().trim();
  }

  static String _stripAssTagsForSrt(String text) {
    return text.replaceAll(RegExp(r'\{\\[^}]*\}'), '').trim();
  }

  static String _argbToAssColor(int argb, {double opacity = 1.0}) {
    final alpha = ((1.0 - opacity.clamp(0.0, 1.0)) * 255)
        .round()
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    final rr = ((argb >> 16) & 0xFF)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    final gg = ((argb >> 8) & 0xFF)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    final bb = (argb & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase();
    return '&H$alpha$bb$gg$rr';
  }

  static String _formatSrtTimestamp(int totalMs) {
    final clamped = totalMs < 0 ? 0 : totalMs;
    final h = (clamped ~/ 3600000).toString().padLeft(2, '0');
    final m = ((clamped % 3600000) ~/ 60000).toString().padLeft(2, '0');
    final s = ((clamped % 60000) ~/ 1000).toString().padLeft(2, '0');
    final ms = (clamped % 1000).toString().padLeft(3, '0');
    return '$h:$m:$s,$ms';
  }

  static String _formatVttTimestamp(int totalMs) {
    final clamped = totalMs < 0 ? 0 : totalMs;
    final h = (clamped ~/ 3600000).toString().padLeft(2, '0');
    final m = ((clamped % 3600000) ~/ 60000).toString().padLeft(2, '0');
    final s = ((clamped % 60000) ~/ 1000).toString().padLeft(2, '0');
    final ms = (clamped % 1000).toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  static String _formatAssTimestamp(int totalMs) {
    final clamped = totalMs < 0 ? 0 : totalMs;
    final h = (clamped ~/ 3600000).toString();
    final m = ((clamped % 3600000) ~/ 60000).toString().padLeft(2, '0');
    final s = ((clamped % 60000) ~/ 1000).toString().padLeft(2, '0');
    final cs = ((clamped % 1000) ~/ 10).toString().padLeft(2, '0');
    return '$h:$m:$s.$cs';
  }
}
