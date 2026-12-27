import '../models/unified_subtitle_cue.dart';
import 'ass_parser.dart';
import 'srt_parser.dart';
import 'sub_microdvd_parser.dart';
import 'vtt_parser.dart';

/// Auto-detects subtitle format from file extension or content and returns parsed cues.
class SubtitleParserFactory {
  static List<UnifiedSubtitleCue> parse({
    required String content,
    String? fileExtension,
    double microDvdFps = 23.976,
  }) {
    if (content.trim().isEmpty) return [];

    final ext = fileExtension?.toLowerCase().replaceAll('.', '');

    if (ext == 'srt') {
      return SrtParser.parse(content);
    } else if (ext == 'vtt' || ext == 'webvtt') {
      return VttParser.parse(content);
    } else if (ext == 'ass' || ext == 'ssa') {
      return AssParser.parse(content);
    } else if (ext == 'sub') {
      return MicroDvdSubParser.parse(content, fps: microDvdFps);
    }

    // Content inspection fallback
    final trimmed = content.replaceFirst('\uFEFF', '').trim();
    if (trimmed.startsWith('WEBVTT') ||
        (trimmed.contains('-->') && trimmed.contains('<v '))) {
      return VttParser.parse(content);
    } else if (trimmed.contains('[Script Info]') ||
        trimmed.contains('[Events]') ||
        trimmed.contains('Dialogue:')) {
      return AssParser.parse(content);
    } else if (RegExp(r'^\{\d+\}\{\d+\}').hasMatch(trimmed)) {
      return MicroDvdSubParser.parse(content, fps: microDvdFps);
    }

    return SrtParser.parse(content);
  }
}
