/// BiDi (RTL/LTR) directionality helpers, smart line balancing, and SFX detection.
class BidiAndLineBalancer {
  static final RegExp _rtlCharRegex = RegExp(
    r'[\u0590-\u05FF\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );
  static final RegExp _latinCharRegex = RegExp(r'[A-Za-z]');
  static final RegExp _sfxLineRegex = RegExp(
    r'^[\s♪♫\-\[\(]*((?:music|applause|laughter|cheering|sighs?|groans?|screams?|cough(?:s|ing)?|footsteps|whisper(?:s|ing)?|door\s+\w+|thunder|bell|gasp(?:s|ing)?|singing|dramatic|tense|instrumental|silence|snorts?|chuckles?|sobs?|crying|panting|grunts?|yells?|shouts?|موسيقى|ضحك|تصفيق|بكاء|صراخ|تنهد|همس|رعد|جرس|صمت|أغنية|غناء)[^\]\)]*|\s*[♪♫]+.*)[♪♫\]\)\s]*$',
    caseSensitive: false,
    dotAll: true,
  );

  /// Returns true when the text's dominant script is RTL (Arabic, Persian, Urdu, Hebrew).
  static bool isRtlDominant(String text) {
    final rtlCount = _rtlCharRegex.allMatches(text).length;
    if (rtlCount == 0) return false;
    final ltrCount = _latinCharRegex.allMatches(text).length;
    // Arabic cues with occasional English terms/brand names should remain RTL.
    return rtlCount >= (ltrCount * 0.45);
  }

  /// Detects if a cue consists solely of sound effects / music notes.
  static bool isSfxOrMusicCue(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final first = trimmed.codeUnitAt(0);
    // Fast-path: SFX cues begin with '[', '(', '-', '♪', or '♫'.
    if (first != 0x5B &&
        first != 0x28 &&
        first != 0x2D &&
        first != 0x266A &&
        first != 0x266B) {
      return false;
    }
    if (first == 0x266A || first == 0x266B) return true;
    return _sfxLineRegex.hasMatch(trimmed);
  }

  /// Balances a single long line into at most two harmonious lines.
  /// Preserves existing explicit line breaks.
  static String balanceLines(String text, {int maxCharsPerLine = 42}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.contains('\n')) return trimmed;
    if (trimmed.length <= maxCharsPerLine) return trimmed;

    final words = trimmed.split(RegExp(r'\s+'));
    if (words.length < 4) return trimmed;

    // Prefer splitting near midpoint, favoring punctuation boundaries.
    final mid = trimmed.length / 2;
    int bestIndex = -1;
    double bestScore = double.infinity;

    int runningLen = 0;
    for (int i = 0; i < words.length - 1; i++) {
      runningLen += words[i].length + (i > 0 ? 1 : 0);
      final distance = (runningLen - mid).abs();
      double penalty = distance;

      // Reward breaking right after punctuation.
      if (RegExp(r'[،,؛;:.!?؟—\-]$').hasMatch(words[i])) {
        penalty -= 10;
      }
      // Avoid stranding tiny single-character words at end of line 1.
      if (words[i].length <= 2) {
        penalty += 6;
      }

      if (penalty < bestScore) {
        bestScore = penalty;
        bestIndex = i;
      }
    }

    if (bestIndex <= 0) return trimmed;
    final line1 = words.sublist(0, bestIndex + 1).join(' ');
    final line2 = words.sublist(bestIndex + 1).join(' ');
    return '$line1\n$line2';
  }

  /// Isolates embedded LTR words/numbers inside Arabic text using Unicode isolates
  /// so punctuation and parentheses display naturally without jumping.
  static String polishArabicPunctuation(String text) {
    var out = text;
    // Remove stray space before Arabic/Western punctuation
    out = out.replaceAll(RegExp(r'\s+([،,؛;.!?؟:])'), r'$1');
    // Normalize repeated spaces (preserve newlines)
    out = out.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    // Ensure a space after Arabic comma/question mark if immediately followed by letter
    out = out.replaceAllMapped(
      RegExp(r'([،؟؛])([^\s\d"\x27»\)\]\}،؟؛.!])'),
      (m) => '${m.group(1)} ${m.group(2)}',
    );
    // Replace ASCII comma/question mark in predominantly Arabic text
    if (isRtlDominant(out)) {
      out = out.replaceAllMapped(
        RegExp(r'([\u0600-\u06FF])([?])'),
        (m) => '${m.group(1)}؟',
      );
      out = out.replaceAllMapped(
        RegExp(r'([\u0600-\u06FF])(,)\s*'),
        (m) => '${m.group(1)}، ',
      );
    }
    return out.trim();
  }
}
