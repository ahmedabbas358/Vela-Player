import '../models/unified_subtitle_cue.dart';
import 'ass_parser.dart';
import 'lrc_parser.dart';
import 'mpl2_parser.dart';
import 'sami_parser.dart';
import 'sbv_parser.dart';
import 'srt_parser.dart';
import 'sub_microdvd_parser.dart';
import 'ttml_parser.dart';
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
    } else if (ext == 'sbv') {
      return SbvParser.parse(content);
    } else if (ext == 'ttml' || ext == 'dfxp' || ext == 'xml') {
      return TtmlParser.parse(content, frameRate: microDvdFps);
    } else if (ext == 'smi' || ext == 'sami') {
      return SamiParser.parse(content);
    } else if (ext == 'lrc') {
      return LrcParser.parse(content);
    } else if (ext == 'mpl' || ext == 'mpl2') {
      return Mpl2Parser.parse(content);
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
    } else if (RegExp(r'<(?:\w+:)?tt\b', caseSensitive: false).hasMatch(trimmed) ||
        RegExp(r'<(?:\w+:)?p\b[^>]*\bbegin\s*=', caseSensitive: false).hasMatch(trimmed)) {
      return TtmlParser.parse(content, frameRate: microDvdFps);
    } else if (RegExp(r'<SYNC\b[^>]*\bStart\s*=', caseSensitive: false).hasMatch(trimmed)) {
      return SamiParser.parse(content);
    } else if (RegExp(r'^\d{1,2}:\d{2}:\d{2}[.,]\d{1,3}\s*,\s*\d{1,2}:\d{2}:\d{2}[.,]\d{1,3}', multiLine: true).hasMatch(trimmed)) {
      return SbvParser.parse(content);
    } else if (RegExp(r'^\[\d+\]\s*\[\d+\]', multiLine: true).hasMatch(trimmed)) {
      return Mpl2Parser.parse(content);
    } else if (RegExp(r'^\{\d+\}\{\d+\}', multiLine: true).hasMatch(trimmed)) {
      return MicroDvdSubParser.parse(content, fps: microDvdFps);
    } else if (RegExp(r'^\[\d{1,3}:\d{2}(?:[.:]\d{1,3})?\]', multiLine: true).hasMatch(trimmed)) {
      return LrcParser.parse(content);
    }

    return SrtParser.parse(content);
  }
}
