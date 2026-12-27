/// Pure-Dart inline rich-text span parsed from SRT/VTT HTML tags (`<i>`, `<b>`, `<u>`, `<font color="...">`)
/// and ASS override tags (`{\i1}`, `{\b1}`, `{\u1}`, `{\c&HBBGGRR&}`).
class SubtitleTextSpan {
  final String text;
  final bool isBold;
  final bool isItalic;
  final bool isUnderline;
  final int? colorArgb;

  const SubtitleTextSpan({
    required this.text,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderline = false,
    this.colorArgb,
  });
}

/// Parses inline formatting markup into clean styled spans without external dependencies.
class RichTextParser {
  static final RegExp _tokenRegex = RegExp(
    r'(</?[biuBIU]>|<font[^>]*>|</font>|\{\\[^}]*\})',
  );
  static final RegExp _fontColorRegex = RegExp(
    r'''color\s*=\s*["']?([#A-Za-z0-9]+)["']?''',
    caseSensitive: false,
  );
  static final RegExp _assColorRegex = RegExp(
    r'\\(?:1?c|primarycolour)&H([0-9A-Fa-f]{2,8})&?',
    caseSensitive: false,
  );

  static const Map<String, int> _namedColors = {
    'white': 0xFFFFFFFF,
    'yellow': 0xFFFFEB3B,
    'gold': 0xFFFFD54F,
    'cyan': 0xFF00E5FF,
    'aqua': 0xFF00E5FF,
    'red': 0xFFEF4444,
    'green': 0xFF22C55E,
    'lime': 0xFF84CC16,
    'blue': 0xFF3B82F6,
    'orange': 0xFFFB923C,
    'pink': 0xFFF472B6,
    'purple': 0xFFA855F7,
    'silver': 0xFFCBD5E1,
    'gray': 0xFF94A3B8,
    'grey': 0xFF94A3B8,
    'black': 0xFF000000,
  };

  /// Parses [raw] formatting text into a list of [SubtitleTextSpan].
  static List<SubtitleTextSpan> parse(String raw) {
    if (raw.isEmpty) return const [];

    final spans = <SubtitleTextSpan>[];
    final normalized = raw.replaceAll(r'\N', '\n').replaceAll(r'\n', '\n').replaceAll(r'\h', ' ');

    bool bold = false;
    bool italic = false;
    bool underline = false;
    final colorStack = <int?>[];

    void emit(String segment) {
      if (segment.isEmpty) return;
      spans.add(
        SubtitleTextSpan(
          text: segment,
          isBold: bold,
          isItalic: italic,
          isUnderline: underline,
          colorArgb: colorStack.isNotEmpty ? colorStack.last : null,
        ),
      );
    }

    int cursor = 0;
    for (final match in _tokenRegex.allMatches(normalized)) {
      if (match.start > cursor) {
        emit(normalized.substring(cursor, match.start));
      }

      final tag = match.group(0)!;
      final lower = tag.toLowerCase();

      if (lower == '<i>') {
        italic = true;
      } else if (lower == '</i>') {
        italic = false;
      } else if (lower == '<b>') {
        bold = true;
      } else if (lower == '</b>') {
        bold = false;
      } else if (lower == '<u>') {
        underline = true;
      } else if (lower == '</u>') {
        underline = false;
      } else if (lower.startsWith('<font')) {
        final cm = _fontColorRegex.firstMatch(tag);
        colorStack.add(cm != null ? parseCssColor(cm.group(1)!) : null);
      } else if (lower == '</font>') {
        if (colorStack.isNotEmpty) colorStack.removeLast();
      } else if (tag.startsWith(r'{\')) {
        if (lower.contains(r'\i1')) italic = true;
        if (lower.contains(r'\i0')) italic = false;
        if (lower.contains(r'\b1') || RegExp(r'\\b[6-9]00').hasMatch(lower)) {
          bold = true;
        }
        if (lower.contains(r'\b0') || RegExp(r'\\b[1-4]00').hasMatch(lower)) {
          bold = false;
        }
        if (lower.contains(r'\u1')) underline = true;
        if (lower.contains(r'\u0')) underline = false;
        if (lower.contains(r'\r')) {
          bold = false;
          italic = false;
          underline = false;
          colorStack.clear();
        }
        final acm = _assColorRegex.firstMatch(tag);
        if (acm != null) {
          final parsed = parseAssColorHex(acm.group(1)!);
          if (parsed != null) colorStack.add(parsed);
        }
      }

      cursor = match.end;
    }

    if (cursor < normalized.length) {
      emit(normalized.substring(cursor));
    }

    return spans;
  }

  /// Strips all HTML and ASS tags, leaving plain readable text.
  static String stripTags(String input) {
    return input
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\h', ' ')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'\{\\[^}]*\}'), '')
        .trim();
  }

  /// Converts CSS color string (`#RRGGBB`, `#RGB`, or named color) to ARGB int.
  static int? parseCssColor(String value) {
    final v = value.trim().toLowerCase();
    if (_namedColors.containsKey(v)) return _namedColors[v];
    final clean = v.replaceAll('#', '');
    if (clean.length == 3) {
      final r = clean[0] * 2;
      final g = clean[1] * 2;
      final b = clean[2] * 2;
      return int.tryParse('FF$r$g$b', radix: 16);
    }
    if (clean.length == 6) {
      return int.tryParse('FF$clean', radix: 16);
    }
    if (clean.length == 8) {
      return int.tryParse(clean, radix: 16);
    }
    return null;
  }

  /// Converts ASS `&HAABBGGRR&` or `BBGGRR` color string to ARGB `0xFFRRGGBB`.
  static int? parseAssColorHex(String hex) {
    final clean = hex.replaceAll('&', '').replaceAll('H', '').replaceAll('h', '').trim();
    if (clean.length == 6) {
      final bb = clean.substring(0, 2);
      final gg = clean.substring(2, 4);
      final rr = clean.substring(4, 6);
      return int.tryParse('FF$rr$gg$bb', radix: 16);
    }
    if (clean.length == 8) {
      final aaInv = int.tryParse(clean.substring(0, 2), radix: 16) ?? 0;
      final alpha = (255 - aaInv).clamp(0, 255);
      final bb = clean.substring(2, 4);
      final gg = clean.substring(4, 6);
      final rr = clean.substring(6, 8);
      final rgb = int.tryParse('$rr$gg$bb', radix: 16);
      if (rgb == null) return null;
      return (alpha << 24) | rgb;
    }
    return null;
  }
}
