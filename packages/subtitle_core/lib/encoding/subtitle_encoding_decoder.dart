import 'dart:convert';
import 'dart:typed_data';

/// Smart subtitle file byte decoder with BOM detection and legacy codepage fallbacks.
/// Prevents Arabic/Cyrillic/Japanese/Western mojibake caused by naive Latin-1 decoding.
class SubtitleEncodingDecoder {
  static String decodeBytes(Uint8List bytes) {
    if (bytes.isEmpty) return '';

    // 1. UTF-8 BOM (EF BB BF)
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3), allowMalformed: true);
    }

    // 2. UTF-16 LE BOM (FF FE)
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: true);
    }

    // 3. UTF-16 BE BOM (FE FF)
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: false);
    }

    // 4. Heuristic UTF-16 without BOM (lots of 0x00 bytes on alternating positions)
    if (_looksLikeUtf16Le(bytes)) {
      return _decodeUtf16(bytes, littleEndian: true);
    }
    if (_looksLikeUtf16Be(bytes)) {
      return _decodeUtf16(bytes, littleEndian: false);
    }

    // 5. Try strict UTF-8 first (zero malformed sequences allowed)
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } catch (_) {
      // Not valid UTF-8 — fall through to legacy single-byte detection.
    }

    // 6. Score ISO-8859-6 (Arabic) vs Windows-1256 (Arabic) vs Windows-1251 (Cyrillic)
    final iso6Score = _iso88596Likelihood(bytes);
    final win1256Score = _arabicByteLikelihood(bytes);
    if (iso6Score > 0.08 && iso6Score > win1256Score * 1.15) {
      return decodeIso88596(bytes);
    }
    if (win1256Score > 0.08) {
      return decodeWindows1256(bytes);
    }

    final cyrillicScore = _cyrillicByteLikelihood(bytes);
    if (cyrillicScore > 0.15) {
      return decodeWindows1251(bytes);
    }

    // 7. Default legacy Western Windows-1252
    return decodeWindows1252(bytes);
  }

  /// Detects name of the encoding used (helpful for diagnostics/UI).
  static String detectEncodingName(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return 'UTF-8 BOM';
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return 'UTF-16 LE';
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return 'UTF-16 BE';
    }
    try {
      utf8.decode(bytes, allowMalformed: false);
      return 'UTF-8';
    } catch (_) {}
    final iso6Score = _iso88596Likelihood(bytes);
    final win1256Score = _arabicByteLikelihood(bytes);
    if (iso6Score > 0.08 && iso6Score > win1256Score * 1.15) {
      return 'ISO-8859-6 (Arabic)';
    }
    if (win1256Score > 0.08) return 'Windows-1256 (Arabic)';
    if (_cyrillicByteLikelihood(bytes) > 0.15) {
      return 'Windows-1251 (Cyrillic)';
    }
    return 'Windows-1252 (Western)';
  }

  static bool _looksLikeUtf16Le(Uint8List bytes) {
    if (bytes.length < 10) return false;
    int zeroOdd = 0;
    final sample = bytes.length < 200 ? bytes.length : 200;
    for (int i = 1; i < sample; i += 2) {
      if (bytes[i] == 0) zeroOdd++;
    }
    return zeroOdd > (sample ~/ 2) * 0.6;
  }

  static bool _looksLikeUtf16Be(Uint8List bytes) {
    if (bytes.length < 10) return false;
    int zeroEven = 0;
    final sample = bytes.length < 200 ? bytes.length : 200;
    for (int i = 0; i < sample; i += 2) {
      if (bytes[i] == 0) zeroEven++;
    }
    return zeroEven > (sample ~/ 2) * 0.6;
  }

  static String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
    final codeUnits = <int>[];
    for (int i = 0; i + 1 < bytes.length; i += 2) {
      final unit = littleEndian
          ? (bytes[i] | (bytes[i + 1] << 8))
          : ((bytes[i] << 8) | bytes[i + 1]);
      codeUnits.add(unit);
    }
    return String.fromCharCodes(codeUnits);
  }

  static double _arabicByteLikelihood(Uint8List bytes) {
    int highBytes = 0;
    int arabicCore = 0;
    for (final b in bytes) {
      if (b >= 0x80) {
        highBytes++;
        // Windows-1256 Arabic letters occupy 0xC1..0xDA, 0xDD..0xDF, 0xE1..0xE6, 0xEC..0xF3
        if ((b >= 0xC1 && b <= 0xDA) ||
            (b >= 0xDD && b <= 0xDF) ||
            (b >= 0xE1 && b <= 0xE6) ||
            (b >= 0xEC && b <= 0xF3)) {
          arabicCore++;
        }
      }
    }
    if (highBytes == 0) return 0.0;
    return arabicCore / bytes.length;
  }

  static double _cyrillicByteLikelihood(Uint8List bytes) {
    int cyrillicCore = 0;
    for (final b in bytes) {
      if (b >= 0xC0 && b <= 0xFF) cyrillicCore++;
    }
    // Distinguish from Arabic via frequency of 0xE0..0xEF (common lowercase Russian)
    int typicalRu = 0;
    for (final b in bytes) {
      if (b >= 0xE0 && b <= 0xEF) typicalRu++;
    }
    if (cyrillicCore == 0) return 0.0;
    return typicalRu / bytes.length;
  }

  // Complete Windows-1256 (Arabic) table for bytes 0x80..0xFF.
  static const List<int> _win1256Table = [
    0x20AC, 0x067E, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, // 80-87
    0x02C6, 0x2030, 0x0679, 0x2039, 0x0152, 0x0686, 0x0698, 0x0688, // 88-8F
    0x06AF, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, // 90-97
    0x06A9, 0x2122, 0x0691, 0x203A, 0x0153, 0x200C, 0x200D, 0x06BA, // 98-9F
    0x00A0, 0x060C, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7, // A0-A7
    0x00A8, 0x00A9, 0x06BE, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF, // A8-AF
    0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7, // B0-B7
    0x00B8, 0x00B9, 0x061B, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x061F, // B8-BF
    0x06C1, 0x0621, 0x0622, 0x0623, 0x0624, 0x0625, 0x0626, 0x0627, // C0-C7
    0x0628, 0x0629, 0x062A, 0x062B, 0x062C, 0x062D, 0x062E, 0x062F, // C8-CF
    0x0630, 0x0631, 0x0632, 0x0633, 0x0634, 0x0635, 0x0636, 0x00D7, // D0-D7
    0x0637, 0x0638, 0x0639, 0x063A, 0x0640, 0x0641, 0x0642, 0x0643, // D8-DF
    0x00E0, 0x0644, 0x00E2, 0x0645, 0x0646, 0x0647, 0x0648, 0x00E7, // E0-E7
    0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x0649, 0x064A, 0x00EE, 0x00EF, // E8-EF
    0x064B, 0x064C, 0x064D, 0x064E, 0x00F4, 0x064F, 0x0650, 0x00F7, // F0-F7
    0x0651, 0x00F9, 0x0652, 0x00FB, 0x00FC, 0x200E, 0x200F, 0x06D2, // F8-FF
  ];

  static String decodeWindows1256(Uint8List bytes) {
    final codeUnits = List<int>.generate(bytes.length, (i) {
      final b = bytes[i];
      if (b < 0x80) return b;
      return _win1256Table[b - 0x80];
    });
    return String.fromCharCodes(codeUnits);
  }

  static const List<int> _win1252Extra = [
    0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, // 80-87
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D, 0x017D, 0x008F, // 88-8F
    0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, // 90-97
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178, // 98-9F
  ];

  static String decodeWindows1252(Uint8List bytes) {
    final codeUnits = List<int>.generate(bytes.length, (i) {
      final b = bytes[i];
      if (b >= 0x80 && b <= 0x9F) return _win1252Extra[b - 0x80];
      return b;
    });
    return String.fromCharCodes(codeUnits);
  }

  static String decodeWindows1251(Uint8List bytes) {
    final codeUnits = List<int>.generate(bytes.length, (i) {
      final b = bytes[i];
      if (b >= 0xC0) return 0x0410 + (b - 0xC0);
      if (b == 0xA8) return 0x0401;
      if (b == 0xB8) return 0x0451;
      return b;
    });
    return String.fromCharCodes(codeUnits);
  }

  /// ISO-8859-6 maps Arabic letters straight to Unicode `U+0621..U+063A` (0xC1..0xDA)
  /// and `U+0640..U+0652` (0xE0..0xF2), differing from Windows-1256 in 0xE0..0xF2
  /// (e.g. Lam=0xE4, Meem=0xE5, Noon=0xE6, Haa=0xE7, Waw=0xE8, Yaa=0xEA).
  static double _iso88596Likelihood(Uint8List bytes) {
    int hits = 0;
    int isoOnlyMarkers = 0;
    int win1256OnlyMarkers = 0;
    for (final b in bytes) {
      if ((b >= 0xC1 && b <= 0xDA) || (b >= 0xE0 && b <= 0xF2)) {
        hits++;
        // Bytes E7 (Haa), E8 (Waw), E9 (Alef Maksura), EA (Yaa) are Arabic in ISO-8859-6
        // whereas Windows-1256 puts Latin accents there and Arabic at E5-E6/EC-ED.
        if (b == 0xE7 || b == 0xE8 || b == 0xE9 || b == 0xEA) {
          isoOnlyMarkers++;
        }
      } else if (b == 0xAC || b == 0xBB) {
        // 0xAC (Arabic comma) and 0xBB (Arabic semicolon) are ISO-8859-6 exclusive;
        // 0xBF (Arabic question mark) is shared with Windows-1256 and intentionally excluded.
        isoOnlyMarkers++;
      } else if ((b >= 0xDB && b <= 0xDF) || b == 0xA1 || b == 0xBA) {
        // 0xDB..0xDF are unassigned in ISO-8859-6; 0xA1 and 0xBA are Windows-1256 Arabic punctuation.
        win1256OnlyMarkers++;
      }
    }
    if (bytes.isEmpty || isoOnlyMarkers == 0) return 0.0;
    if (win1256OnlyMarkers > isoOnlyMarkers) return 0.0;
    return (hits + isoOnlyMarkers * 2) / (bytes.length * 1.3);
  }

  static String decodeIso88596(Uint8List bytes) {
    final codeUnits = List<int>.generate(bytes.length, (i) {
      final b = bytes[i];
      if (b < 0x80 || b == 0xA0 || b == 0xA4 || b == 0xAD) return b;
      if (b == 0xAC) return 0x060C; // Arabic comma
      if (b == 0xBB) return 0x061B; // Arabic semicolon
      if (b == 0xBF) return 0x061F; // Arabic question mark
      if (b >= 0xC1 && b <= 0xDA) return 0x0600 + (b - 0xA0); // 0x0621..0x063A
      if (b >= 0xE0 && b <= 0xF2) return 0x0600 + (b - 0xA0); // 0x0640..0x0652
      return b;
    });
    return String.fromCharCodes(codeUnits);
  }
}
