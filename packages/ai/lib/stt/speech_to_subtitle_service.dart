import 'dart:convert';
import 'dart:io';

import 'package:subtitle_core/subtitle_core.dart';

/// Optional Whisper-compatible Speech-to-Text subtitle generator.
/// Supports OpenAI Whisper (`/v1/audio/transcriptions`), Groq Whisper, or any
/// self-hosted local faster-whisper / whisper.cpp HTTP endpoint.
/// Never hardcodes credentials and only transmits audio upon explicit user action.
class SpeechToSubtitleService {
  final HttpClient Function()? httpClientFactory;

  const SpeechToSubtitleService({this.httpClientFactory});

  Future<List<UnifiedSubtitleCue>> transcribeAudioFile({
    required String audioFilePath,
    required String endpointUrl,
    String apiKey = '',
    String model = 'whisper-1',
    String? language,
  }) async {
    final file = File(audioFilePath);
    if (!await file.exists()) {
      throw ArgumentError('الملف الصوتي غير موجود: $audioFilePath');
    }

    final fileBytes = await file.readAsBytes();
    final fileName = audioFilePath.split(RegExp(r'[/\\]')).last;
    final boundary = '----VelaBoundary${DateTime.now().millisecondsSinceEpoch}';

    final bodyBytes = <int>[];
    void addField(String name, String value) {
      bodyBytes.addAll(utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="$name"\r\n\r\n'
        '$value\r\n',
      ));
    }

    addField('model', model);
    addField('response_format', 'srt');
    if (language != null && language.isNotEmpty && language != 'auto') {
      addField('language', language.split('-').first);
    }

    bodyBytes.addAll(utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="file"; filename="$fileName"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    ));
    bodyBytes.addAll(fileBytes);
    bodyBytes.addAll(utf8.encode('\r\n--$boundary--\r\n'));

    HttpClient? client;
    try {
      client = httpClientFactory?.call() ?? HttpClient();
      client.connectionTimeout = const Duration(seconds: 20);
      final req = await client.postUrl(Uri.parse(endpointUrl.trim()));
      req.headers.set('Content-Type', 'multipart/form-data; boundary=$boundary');
      if (apiKey.trim().isNotEmpty) {
        req.headers.set('Authorization', 'Bearer ${apiKey.trim()}');
      }
      req.add(bodyBytes);
      final res = await req.close().timeout(const Duration(minutes: 4));
      final responseBody = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException(
          'HTTP ${res.statusCode}: ${responseBody.length > 160 ? responseBody.substring(0, 160) : responseBody}',
        );
      }

      // If endpoint returns JSON with `text`, fallback cleanly to SRT/single cue.
      final trimmed = responseBody.trim();
      if (trimmed.startsWith('{')) {
        final json = jsonDecode(trimmed) as Map<String, dynamic>;
        final text = json['text']?.toString().trim() ?? '';
        if (text.isEmpty) return const [];
        return [
          UnifiedSubtitleCue(
            id: 'stt_1',
            index: 1,
            startMs: 0,
            endMs: (text.length * 65).clamp(2000, 12000),
            text: text,
          ),
        ];
      }

      return SrtParser.parse(trimmed);
    } finally {
      client?.close();
    }
  }
}
