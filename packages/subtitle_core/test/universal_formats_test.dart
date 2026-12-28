import 'dart:typed_data';

import 'package:subtitle_core/subtitle_core.dart';
import 'package:test/test.dart';

void main() {
  group('Universal Subtitle Parsers', () {
    test('SbvParser parses YouTube SBV timestamps and multi-line cues', () {
      const sbv = '''0:00:01.200,0:00:04.500
مرحباً بكم في المشغل
السطر الثاني

0:00:06.000,0:00:09.100
تجربة الترجمة
''';
      final cues = SbvParser.parse(sbv);
      expect(cues, hasLength(2));
      expect(cues[0].startMs, equals(1200));
      expect(cues[0].endMs, equals(4500));
      expect(cues[0].text, equals('مرحباً بكم في المشغل\nالسطر الثاني'));
      expect(cues[1].startMs, equals(6000));
      expect(cues[1].endMs, equals(9100));
      expect(cues[1].text, equals('تجربة الترجمة'));
    });

    test('TtmlParser parses XML begin/end, dur, br tags, and entities', () {
      const ttml = '''<?xml version="1.0" encoding="utf-8"?>
<tt xmlns="http://www.w3.org/ns/ttml">
  <body>
    <div>
      <p begin="00:00:02.500" end="00:00:05.000">Hello &amp; Welcome<br/>Line 2</p>
      <p begin="00:00:07.000" dur="3.5s">&lt;Speaker&gt;: Ready</p>
    </div>
  </body>
</tt>
''';
      final cues = TtmlParser.parse(ttml);
      expect(cues, hasLength(2));
      expect(cues[0].startMs, equals(2500));
      expect(cues[0].endMs, equals(5000));
      expect(cues[0].text, contains('Hello & Welcome'));
      expect(cues[0].text, contains('Line 2'));
      expect(cues[1].startMs, equals(7000));
      expect(cues[1].endMs, equals(10500));
    });

    test('SamiParser builds SYNC intervals and clears on &nbsp;', () {
      const smi = '''<SAMI>
<BODY>
<SYNC Start=1000><P Class=ARCC>السطر الأول
<SYNC Start=3500><P Class=ARCC>&nbsp;
<SYNC Start=5000><P Class=ARCC>السطر الثاني
<SYNC Start=8000><P Class=ARCC>&nbsp;
</BODY>
</SAMI>
''';
      final cues = SamiParser.parse(smi);
      expect(cues, hasLength(2));
      expect(cues[0].startMs, equals(1000));
      expect(cues[0].endMs, equals(3500));
      expect(cues[0].text, equals('السطر الأول'));
      expect(cues[1].startMs, equals(5000));
      expect(cues[1].endMs, equals(8000));
      expect(cues[1].text, equals('السطر الثاني'));
    });

    test('LrcParser handles multi-timestamps, offset tag, and inline word timestamps', () {
      const lrc = '''[ar:Vela]
[offset:+500]
[00:10.00][01:20.50]<00:10.10>كلمات <00:10.50>الأغنية
[00:15.00]السطر التالي
''';
      final cues = LrcParser.parse(lrc);
      expect(cues, hasLength(3));
      // Sorted chronologically; offset +500 shifts timestamps earlier by 500ms or later depending on convention
      final first = cues.first;
      expect(first.text, equals('كلمات الأغنية'));
      expect(first.text.contains('<00:10'), isFalse);
      final repeated = cues.last;
      expect(repeated.text, equals('كلمات الأغنية'));
      expect(repeated.startMs, greaterThan(70000));
      expect((first.startMs - 10000).abs(), equals(500));
    });

    test('Mpl2Parser parses deciseconds, pipe line breaks, and slash italics', () {
      const mpl = '''[10][35]/مرحباً بك|السطر الثاني
[50][80]نص عادي
''';
      final cues = Mpl2Parser.parse(mpl);
      expect(cues, hasLength(2));
      expect(cues[0].startMs, equals(1000));
      expect(cues[0].endMs, equals(3500));
      expect(cues[0].text, contains('مرحباً بك'));
      expect(cues[0].text, contains('\n'));
      expect(cues[0].text, contains('السطر الثاني'));
      expect(cues[1].startMs, equals(5000));
      expect(cues[1].endMs, equals(8000));
      expect(cues[1].text, equals('نص عادي'));
    });

    test('SubtitleParserFactory auto-detects all 5 new formats from content without extension', () {
      expect(
        SubtitleParserFactory.parse(
          content: '0:00:01.000,0:00:03.000\nSBV cue',
        ),
        hasLength(1),
      );
      expect(
        SubtitleParserFactory.parse(
          content: '<tt><body><div><p begin="00:00:01.000" end="00:00:03.000">TTML</p></div></body></tt>',
        ),
        hasLength(1),
      );
      expect(
        SubtitleParserFactory.parse(
          content: '<SAMI><BODY><SYNC Start=1000><P>SAMI<SYNC Start=3000><P>&nbsp;</BODY></SAMI>',
        ),
        hasLength(1),
      );
      expect(
        SubtitleParserFactory.parse(
          content: '[00:05.00]LRC line 1\n[00:09.00]LRC line 2',
        ),
        hasLength(2),
      );
      expect(
        SubtitleParserFactory.parse(
          content: '[12][40]MPL2 cue',
        ),
        hasLength(1),
      );
    });
  });

  group('SubtitleEncodingDecoder ISO-8859-6 vs Windows-1256', () {
    test('decodes ISO-8859-6 Arabic accurately', () {
      // "مرحبا هو؟" in ISO-8859-6:
      // م=0xE5 ر=0xD1 ح=0xCD ب=0xC8 ا=0xC7 space ه=0xE7 و=0xE8 ؟=0xBF
      // Plus ي=0xEA ،=0xAC
      final bytes = Uint8List.fromList([
        0xE5, 0xD1, 0xCD, 0xC8, 0xC7, 0x20, 0xE7, 0xE8, 0x20, 0xEA, 0xAC, 0xBF,
      ]);
      expect(
        SubtitleEncodingDecoder.detectEncodingName(bytes),
        equals('ISO-8859-6 (Arabic)'),
      );
      final decoded = SubtitleEncodingDecoder.decodeBytes(bytes);
      expect(decoded, equals('مرحبا هو ي،؟'));
    });

    test('does not misclassify Windows-1256 Arabic containing question mark (0xBF) as ISO-8859-6', () {
      // "كيف حالك؟" in Windows-1256:
      // ك=0xDF ي=0xED ف=0xDD space ح=0xCD ا=0xC7 ل=0xE1 ك=0xDF ؟=0xBF
      final win1256Bytes = Uint8List.fromList([
        0xDF, 0xED, 0xDD, 0x20, 0xCD, 0xC7, 0xE1, 0xDF, 0xBF,
      ]);
      expect(
        SubtitleEncodingDecoder.detectEncodingName(win1256Bytes),
        equals('Windows-1256 (Arabic)'),
      );
      final decoded = SubtitleEncodingDecoder.decodeBytes(win1256Bytes);
      expect(decoded, equals('كيف حالك؟'));
    });
  });
}
