import 'dart:convert';
import 'dart:io';

import 'package:ai/ai.dart';
import 'package:subtitle_core/subtitle_core.dart';
import 'package:test/test.dart';

void main() {
  group('SubtitleTranslatorService End-to-End Tests', () {
    test('masking, fuzzy recovery, dual originalText, and quality report work cleanly',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        final payload = jsonDecode(body) as Map<String, dynamic>;
        final q = payload['q'] as String;
        // Simulated LibreTranslate response keeping tokens with extra spaces (fuzzy test!)
        final simulated = q
            .replaceAll('Hello', 'مرحباً')
            .replaceAll('world', 'بالعالم')
            .replaceAll('[[G0]]', '[[ G0 ]]')
            .replaceAll('[[T0]]', '[[ T0 ]]')
            .replaceAll('[[T1]]', '[[ T1 ]]');
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'translatedText': simulated}));
        await req.response.close();
      });

      final service = SubtitleTranslatorService();
      const cues = [
        UnifiedSubtitleCue(
          id: 'c1',
          index: 1,
          startMs: 1000,
          endMs: 4000,
          text: 'Hello Naruto, world?',
          rawFormatting: 'Hello <i>Naruto</i>, world?',
          speakerName: 'Alice',
        ),
        UnifiedSubtitleCue(
          id: 'c2',
          index: 2,
          startMs: 4500,
          endMs: 7500,
          text: 'Hello world',
          speakerName: 'Bob',
        ),
      ];

      final res = await service.translateCues(
        sourceCues: cues,
        config: TranslationConfig(
          engine: TranslationEngineType.libreTranslate,
          sourceLanguage: 'en',
          targetLanguage: 'ar',
          customEndpointUrl: 'http://127.0.0.1:${server.port}',
          glossary: const {'Naruto': 'ناروتو'},
          preserveOriginalForDual: true,
          polishArabicPunctuation: true,
          balanceLines: false,
        ),
      );

      expect(res.cues.length, equals(2));
      expect(res.cues[0].startMs, equals(1000));
      expect(res.cues[0].endMs, equals(4000));
      expect(res.cues[0].speakerName, equals('Alice'));
      expect(res.cues[0].text, contains('ناروتو'));
      expect(res.cues[0].text, contains('مرحباً'));
      expect(res.cues[0].text, contains('؟'));
      expect(res.cues[0].rawFormatting, contains('<i>ناروتو</i>'));
      expect(res.cues[0].originalText, equals('Hello Naruto, world?'));
      expect(res.qualityReport.translatedCount, equals(2));
      expect(res.qualityReport.failedCount, equals(0));
      expect(res.qualityReport.score, equals(100));
    });
  });
}
