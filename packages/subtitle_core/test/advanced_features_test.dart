import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:subtitle_core/subtitle_core.dart';
import 'package:test/test.dart';

void main() {
  group('Encoding, Formatting, Search & Export Engine Tests', () {
    test('SubtitleEncodingDecoder decodes Windows-1256 Arabic without mojibake', () {
      // "مرحبا" in Windows-1256 bytes: E3 D1 CD C8 C7
      final bytes = Uint8List.fromList([0xE3, 0xD1, 0xCD, 0xC8, 0xC7]);
      final decoded = SubtitleEncodingDecoder.decodeBytes(bytes);
      expect(decoded, equals('مرحبا'));
    });

    test('SubtitleEncodingDecoder decodes UTF-8 BOM and UTF-16 LE BOM', () {
      final utf8Bom = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('مرحباً')]);
      expect(SubtitleEncodingDecoder.decodeBytes(utf8Bom), equals('مرحباً'));

      // "Hi" in UTF-16 LE BOM
      final utf16Le = Uint8List.fromList([0xFF, 0xFE, 0x48, 0x00, 0x69, 0x00]);
      expect(SubtitleEncodingDecoder.decodeBytes(utf16Le), equals('Hi'));
    });

    test('BidiAndLineBalancer detects RTL, SFX, balances lines and polishes Arabic', () {
      expect(BidiAndLineBalancer.isRtlDominant('مرحباً بك في Vela Player'), isTrue);
      expect(BidiAndLineBalancer.isRtlDominant('Hello world from Flutter'), isFalse);
      expect(BidiAndLineBalancer.isSfxOrMusicCue('♪ Dramatic music playing ♪'), isTrue);
      expect(BidiAndLineBalancer.isSfxOrMusicCue('We must leave right now.'), isFalse);

      final balanced = BidiAndLineBalancer.balanceLines(
        'This is a deliberately very long movie subtitle line that should wrap nicely into two lines',
        maxCharsPerLine: 40,
      );
      expect(balanced.contains('\n'), isTrue);

      final polished = BidiAndLineBalancer.polishArabicPunctuation('مرحبا, كيف حالك?');
      expect(polished, contains('،'));
      expect(polished, contains('؟'));
    });

    test('RichTextParser extracts HTML & ASS inline styles accurately', () {
      final spans = RichTextParser.parse(
        r'Normal <i>Italic</i> <font color="#FFD54F">Gold</font> {\b1}Bold',
      );
      expect(spans.any((s) => s.text == 'Italic' && s.isItalic), isTrue);
      expect(spans.any((s) => s.text == 'Gold' && s.colorArgb == 0xFFFFD54F), isTrue);
      expect(spans.any((s) => s.text == 'Bold' && s.isBold), isTrue);
      expect(RichTextParser.parseAssColorHex('00FFFF'), equals(0xFFFFFF00));
    });

    test('SubtitleExporter exports valid styled ASS with per-speaker styles', () {
      const cues = [
        UnifiedSubtitleCue(
          id: '1',
          index: 1,
          startMs: 1000,
          endMs: 4000,
          text: 'Hello there',
          speakerName: 'Alice',
        ),
        UnifiedSubtitleCue(
          id: '2',
          index: 2,
          startMs: 4500,
          endMs: 7000,
          text: 'General Kenobi',
          speakerName: 'Bob',
        ),
      ];
      final ass = SubtitleExporter.toAss(
        cues,
        style: SubtitleStyleConfig.animeGold,
      );
      expect(ass, contains('[V4+ Styles]'));
      expect(ass, contains('Style: Default,Tajawal'));
      expect(ass, contains('Style: Speaker_1'));
      expect(ass, contains('Style: Speaker_2'));
      expect(ass, contains('Dialogue: 0,0:00:01.00,0:00:04.00,Speaker_1,Alice'));
    });

    test('SubtitleHealthEvaluator does not flag normal question marks as broken encoding', () {
      const cues = [
        UnifiedSubtitleCue(
          id: '1',
          index: 1,
          startMs: 1000,
          endMs: 4000,
          text: 'Are you coming tomorrow?',
        ),
      ];
      final report = SubtitleHealthEvaluator.evaluate(cues);
      expect(report.brokenEncodingCount, equals(0));
      expect(report.overallScore, equals(100));
    });

    test('MediaFilenameParser extracts title, year, season, and episode cleanly', () {
      final show = MediaFilenameParser.parse(
        '[SubsPlease] Attack.on.Titan.S04E01.1080p.WEB-DL.x265.mkv',
      );
      expect(show.cleanTitle, equals('Attack on Titan'));
      expect(show.isSeries, isTrue);
      expect(show.season, equals(4));
      expect(show.episode, equals(1));
      expect(show.resolution, equals('1080p'));

      final movie = MediaFilenameParser.parse(
        'Interstellar.2014.2160p.BluRay.HDR10.mkv',
      );
      expect(movie.cleanTitle, equals('Interstellar'));
      expect(movie.year, equals(2014));
      expect(movie.isSeries, isFalse);
    });

    test('SubtitleArchiveExtractor unpacks GZIP and stored ZIP subtitle archives', () {
      const srtText = '1\n00:00:01,000 --> 00:00:03,000\nمرحباً\n';
      final gzBytes = Uint8List.fromList(GZipCodec().encode(utf8.encode(srtText)));
      final extractedGz = SubtitleArchiveExtractor.extractSubtitles(
        gzBytes,
        fallbackFileName: 'test.srt.gz',
      );
      expect(extractedGz.length, equals(1));
      expect(extractedGz.first.content, equals(srtText));

      // Build minimal valid stored ZIP containing `sub.srt`
      final fileBytes = Uint8List.fromList(utf8.encode(srtText));
      final nameBytes = Uint8List.fromList(utf8.encode('sub.srt'));
      final zip = BytesBuilder();

      // Local File Header (30 + nameLen)
      final lfh = ByteData(30);
      lfh.setUint32(0, 0x04034B50, Endian.little);
      lfh.setUint16(4, 20, Endian.little);
      lfh.setUint16(8, 0, Endian.little); // stored
      lfh.setUint32(18, fileBytes.length, Endian.little);
      lfh.setUint32(22, fileBytes.length, Endian.little);
      lfh.setUint16(26, nameBytes.length, Endian.little);
      zip.add(lfh.buffer.asUint8List());
      zip.add(nameBytes);
      zip.add(fileBytes);
      final cdOffset = zip.length;

      // Central Directory Header (46 + nameLen)
      final cdh = ByteData(46);
      cdh.setUint32(0, 0x02014B50, Endian.little);
      cdh.setUint16(4, 20, Endian.little);
      cdh.setUint16(6, 20, Endian.little);
      cdh.setUint16(10, 0, Endian.little);
      cdh.setUint32(20, fileBytes.length, Endian.little);
      cdh.setUint32(24, fileBytes.length, Endian.little);
      cdh.setUint16(28, nameBytes.length, Endian.little);
      cdh.setUint32(42, 0, Endian.little);
      zip.add(cdh.buffer.asUint8List());
      zip.add(nameBytes);
      final cdSize = zip.length - cdOffset;

      // EOCD (22)
      final eocd = ByteData(22);
      eocd.setUint32(0, 0x06054B50, Endian.little);
      eocd.setUint16(8, 1, Endian.little);
      eocd.setUint16(10, 1, Endian.little);
      eocd.setUint32(12, cdSize, Endian.little);
      eocd.setUint32(16, cdOffset, Endian.little);
      zip.add(eocd.buffer.asUint8List());

      final extractedZip = SubtitleArchiveExtractor.extractSubtitles(
        zip.toBytes(),
        fallbackFileName: 'pack.zip',
      );
      expect(extractedZip.length, equals(1));
      expect(extractedZip.first.fileName, equals('sub.srt'));
      expect(extractedZip.first.content, equals(srtText));
    });

    test('MicroDvdSubParser converts frame-based .sub files accurately', () {
      const sub = '{1}{1}25.000\n{25}{75}Line one|Line two\n';
      final cues = MicroDvdSubParser.parse(sub);
      expect(cues.length, equals(1));
      expect(cues.first.startMs, equals(1000));
      expect(cues.first.endMs, equals(3000));
      expect(cues.first.text, equals('Line one\nLine two'));
    });

    test('AssParser extracts style primary color and inline alignment', () {
      const ass = '''
[Script Info]
Title: Styled

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Hero,Cairo,48,&H0000D5FF,&H00FFFFFF,&H00000000,&H80000000,-1,0,0,0,100,100,0,0,1,3,1,2,20,20,20,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:02.00,0:00:05.00,Hero,Naruto,0,0,0,,{\\an8}Believe it!
''';
      final cues = AssParser.parse(ass);
      expect(cues.length, equals(1));
      expect(cues.first.speakerName, equals('Naruto'));
      expect(cues.first.styleColorHex, equals('#FFD500'));
      expect(cues.first.alignment, equals(8));
    });
  });
}
