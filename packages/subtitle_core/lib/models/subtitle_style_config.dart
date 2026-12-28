import 'dart:convert';

/// Background presentation style for rendered subtitle cues.
enum SubtitleBackgroundMode {
  none,
  box,
  pill,
  cinemaBar,
  glassBlur,
}

/// Horizontal text alignment for subtitle cues.
enum SubtitleTextAlignMode {
  center,
  start,
  end,
}

/// Smart scene lighting condition used for preview and contrast adaptation.
enum SceneLightingMode {
  autoDark,
  darkNight,
  brightDay,
  colorfulAnime,
  sunset,
}

/// Visual icon displayed inside the speaker / live AI subtitle badge.
enum SubtitleBadgeIconStyle {
  none,
  colorDot,
  hairEyeDual,
  person,
  sparkle,
  mic,
  avatarLetter,
}

/// Placement of the speaker / live AI subtitle badge relative to the cue text.
enum SubtitleBadgePlacement {
  above,
  inlineStart,
  hidden,
}

/// Complete, pure-Dart, JSON-serializable Subtitle Styling, Coloring, Fonts & Smart Adaptation config.
class SubtitleStyleConfig {
  final String id;
  final String name;
  final bool isCustomPreset;

  // Typography
  final String fontFamily;
  final double fontSize;
  final int fontWeight; // 300..800
  final bool isItalic;
  final bool uppercaseLatin;
  final double letterSpacing;
  final double lineHeight;
  final SubtitleTextAlignMode textAlign;
  final double maxWidthRatio; // 0.55..0.98

  // Primary Color & Gradient
  final int textColorArgb;
  final double textOpacity; // 0.2..1.0
  final bool enableGradientText;
  final int gradientEndColorArgb;
  final double gradientAngleDeg; // 0 = horizontal, 90 = vertical

  // Outline (Stroke)
  final int outlineColorArgb;
  final double outlineWidth; // 0.0..8.0
  final double outlineOpacity; // 0.0..1.0

  // Shadow & Neon Glow
  final int glowColorArgb;
  final double glowRadius; // 0.0..24.0
  final double shadowOffsetX;
  final double shadowOffsetY;

  // Background Box / Glassmorphism
  final SubtitleBackgroundMode backgroundMode;
  final int backgroundColorArgb;
  final double backgroundOpacity; // 0.0..1.0
  final double boxPaddingHorizontal;
  final double boxPaddingVertical;
  final double borderRadius;
  final double glassBlurSigma; // 0..20

  // Positioning
  final double verticalPosition; // 0.08 (top) to 0.94 (bottom)
  final double? customDragXRatio; // 0..1 normalized
  final double? customDragYRatio; // 0..1 normalized

  // Dual Subtitles (Primary + Secondary language)
  final bool showDualSubtitles;
  final int secondaryTextColorArgb;
  final double secondaryScale; // 0.55..1.0 of primary size
  final double dualSpacing;

  // Speaker & Keyword Coloring
  final bool enableSpeakerAutoColor;
  final bool showSpeakerBadge;
  final SubtitleBadgeIconStyle speakerBadgeIconStyle;
  final SubtitleBadgePlacement speakerBadgePlacement;
  final double speakerBadgeScale; // 0.6..1.6
  final double speakerBadgeOpacity; // 0.2..1.0
  final Map<String, int> speakerColors; // speakerName -> ARGB
  final bool dimSfxCues;
  final double sfxScale;
  final int sfxColorArgb;
  final bool enableKeywordHighlight;
  final int keywordHighlightColorArgb;
  final List<String> highlightKeywords;

  // Smart Adaptation (التكيف الذكي)
  final bool enableReadabilityGuard;
  final double targetContrastRatio; // 4.5 (AA) or 7.0 (AAA)
  final bool autoAdaptiveScrim;
  final bool autoBidiDirection;
  final bool autoLineBalance;
  final int maxCharsPerLine;
  final bool adaptiveScreenScale;
  final bool safeAreaHudDodge;
  final bool preserveAssInlineStyles;
  final bool smoothFadeTransition;
  final SceneLightingMode previewSceneMode;

  const SubtitleStyleConfig({
    this.id = 'classic_cinema',
    this.name = 'سينمائي أبيض',
    this.isCustomPreset = false,
    this.fontFamily = 'Cairo',
    this.fontSize = 23.0,
    this.fontWeight = 700,
    this.isItalic = false,
    this.uppercaseLatin = false,
    this.letterSpacing = 0.0,
    this.lineHeight = 1.38,
    this.textAlign = SubtitleTextAlignMode.center,
    this.maxWidthRatio = 0.90,
    this.textColorArgb = 0xFFFFFFFF,
    this.textOpacity = 1.0,
    this.enableGradientText = false,
    this.gradientEndColorArgb = 0xFF38BDF8,
    this.gradientAngleDeg = 90.0,
    this.outlineColorArgb = 0xFF000000,
    this.outlineWidth = 2.6,
    this.outlineOpacity = 0.95,
    this.glowColorArgb = 0xFF000000,
    this.glowRadius = 6.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 1.5,
    this.backgroundMode = SubtitleBackgroundMode.none,
    this.backgroundColorArgb = 0xFF0B0E14,
    this.backgroundOpacity = 0.72,
    this.boxPaddingHorizontal = 16.0,
    this.boxPaddingVertical = 7.0,
    this.borderRadius = 10.0,
    this.glassBlurSigma = 10.0,
    this.verticalPosition = 0.87,
    this.customDragXRatio,
    this.customDragYRatio,
    this.showDualSubtitles = true,
    this.secondaryTextColorArgb = 0xFFD1D5DB,
    this.secondaryScale = 0.76,
    this.dualSpacing = 6.0,
    this.enableSpeakerAutoColor = true,
    this.showSpeakerBadge = true,
    this.speakerBadgeIconStyle = SubtitleBadgeIconStyle.hairEyeDual,
    this.speakerBadgePlacement = SubtitleBadgePlacement.above,
    this.speakerBadgeScale = 1.0,
    this.speakerBadgeOpacity = 0.92,
    this.speakerColors = const {},
    this.dimSfxCues = true,
    this.sfxScale = 0.82,
    this.sfxColorArgb = 0xFFB0BEC5,
    this.enableKeywordHighlight = false,
    this.keywordHighlightColorArgb = 0xFFFDE047,
    this.highlightKeywords = const [],
    this.enableReadabilityGuard = true,
    this.targetContrastRatio = 7.0,
    this.autoAdaptiveScrim = true,
    this.autoBidiDirection = true,
    this.autoLineBalance = true,
    this.maxCharsPerLine = 42,
    this.adaptiveScreenScale = true,
    this.safeAreaHudDodge = true,
    this.preserveAssInlineStyles = true,
    this.smoothFadeTransition = true,
    this.previewSceneMode = SceneLightingMode.darkNight,
  });

  bool get showBackgroundBox => backgroundMode != SubtitleBackgroundMode.none;

  SubtitleStyleConfig copyWith({
    String? id,
    String? name,
    bool? isCustomPreset,
    String? fontFamily,
    double? fontSize,
    int? fontWeight,
    bool? isItalic,
    bool? uppercaseLatin,
    double? letterSpacing,
    double? lineHeight,
    SubtitleTextAlignMode? textAlign,
    double? maxWidthRatio,
    int? textColorArgb,
    double? textOpacity,
    bool? enableGradientText,
    int? gradientEndColorArgb,
    double? gradientAngleDeg,
    int? outlineColorArgb,
    double? outlineWidth,
    double? outlineOpacity,
    int? glowColorArgb,
    double? glowRadius,
    double? shadowOffsetX,
    double? shadowOffsetY,
    SubtitleBackgroundMode? backgroundMode,
    int? backgroundColorArgb,
    double? backgroundOpacity,
    double? boxPaddingHorizontal,
    double? boxPaddingVertical,
    double? borderRadius,
    double? glassBlurSigma,
    double? verticalPosition,
    double? customDragXRatio,
    double? customDragYRatio,
    bool clearCustomDrag = false,
    bool? showDualSubtitles,
    int? secondaryTextColorArgb,
    double? secondaryScale,
    double? dualSpacing,
    bool? enableSpeakerAutoColor,
    bool? showSpeakerBadge,
    SubtitleBadgeIconStyle? speakerBadgeIconStyle,
    SubtitleBadgePlacement? speakerBadgePlacement,
    double? speakerBadgeScale,
    double? speakerBadgeOpacity,
    Map<String, int>? speakerColors,
    bool? dimSfxCues,
    double? sfxScale,
    int? sfxColorArgb,
    bool? enableKeywordHighlight,
    int? keywordHighlightColorArgb,
    List<String>? highlightKeywords,
    bool? enableReadabilityGuard,
    double? targetContrastRatio,
    bool? autoAdaptiveScrim,
    bool? autoBidiDirection,
    bool? autoLineBalance,
    int? maxCharsPerLine,
    bool? adaptiveScreenScale,
    bool? safeAreaHudDodge,
    bool? preserveAssInlineStyles,
    bool? smoothFadeTransition,
    SceneLightingMode? previewSceneMode,
  }) {
    return SubtitleStyleConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      isCustomPreset: isCustomPreset ?? this.isCustomPreset,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      fontWeight: fontWeight ?? this.fontWeight,
      isItalic: isItalic ?? this.isItalic,
      uppercaseLatin: uppercaseLatin ?? this.uppercaseLatin,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      lineHeight: lineHeight ?? this.lineHeight,
      textAlign: textAlign ?? this.textAlign,
      maxWidthRatio: maxWidthRatio ?? this.maxWidthRatio,
      textColorArgb: textColorArgb ?? this.textColorArgb,
      textOpacity: textOpacity ?? this.textOpacity,
      enableGradientText: enableGradientText ?? this.enableGradientText,
      gradientEndColorArgb: gradientEndColorArgb ?? this.gradientEndColorArgb,
      gradientAngleDeg: gradientAngleDeg ?? this.gradientAngleDeg,
      outlineColorArgb: outlineColorArgb ?? this.outlineColorArgb,
      outlineWidth: outlineWidth ?? this.outlineWidth,
      outlineOpacity: outlineOpacity ?? this.outlineOpacity,
      glowColorArgb: glowColorArgb ?? this.glowColorArgb,
      glowRadius: glowRadius ?? this.glowRadius,
      shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
      shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
      backgroundMode: backgroundMode ?? this.backgroundMode,
      backgroundColorArgb: backgroundColorArgb ?? this.backgroundColorArgb,
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      boxPaddingHorizontal: boxPaddingHorizontal ?? this.boxPaddingHorizontal,
      boxPaddingVertical: boxPaddingVertical ?? this.boxPaddingVertical,
      borderRadius: borderRadius ?? this.borderRadius,
      glassBlurSigma: glassBlurSigma ?? this.glassBlurSigma,
      verticalPosition: verticalPosition ?? this.verticalPosition,
      customDragXRatio:
          clearCustomDrag ? null : (customDragXRatio ?? this.customDragXRatio),
      customDragYRatio:
          clearCustomDrag ? null : (customDragYRatio ?? this.customDragYRatio),
      showDualSubtitles: showDualSubtitles ?? this.showDualSubtitles,
      secondaryTextColorArgb:
          secondaryTextColorArgb ?? this.secondaryTextColorArgb,
      secondaryScale: secondaryScale ?? this.secondaryScale,
      dualSpacing: dualSpacing ?? this.dualSpacing,
      enableSpeakerAutoColor:
          enableSpeakerAutoColor ?? this.enableSpeakerAutoColor,
      showSpeakerBadge: showSpeakerBadge ?? this.showSpeakerBadge,
      speakerBadgeIconStyle:
          speakerBadgeIconStyle ?? this.speakerBadgeIconStyle,
      speakerBadgePlacement:
          speakerBadgePlacement ?? this.speakerBadgePlacement,
      speakerBadgeScale:
          (speakerBadgeScale ?? this.speakerBadgeScale).clamp(0.6, 1.6),
      speakerBadgeOpacity:
          (speakerBadgeOpacity ?? this.speakerBadgeOpacity).clamp(0.2, 1.0),
      speakerColors: speakerColors ?? this.speakerColors,
      dimSfxCues: dimSfxCues ?? this.dimSfxCues,
      sfxScale: sfxScale ?? this.sfxScale,
      sfxColorArgb: sfxColorArgb ?? this.sfxColorArgb,
      enableKeywordHighlight:
          enableKeywordHighlight ?? this.enableKeywordHighlight,
      keywordHighlightColorArgb:
          keywordHighlightColorArgb ?? this.keywordHighlightColorArgb,
      highlightKeywords: highlightKeywords ?? this.highlightKeywords,
      enableReadabilityGuard:
          enableReadabilityGuard ?? this.enableReadabilityGuard,
      targetContrastRatio: targetContrastRatio ?? this.targetContrastRatio,
      autoAdaptiveScrim: autoAdaptiveScrim ?? this.autoAdaptiveScrim,
      autoBidiDirection: autoBidiDirection ?? this.autoBidiDirection,
      autoLineBalance: autoLineBalance ?? this.autoLineBalance,
      maxCharsPerLine: maxCharsPerLine ?? this.maxCharsPerLine,
      adaptiveScreenScale: adaptiveScreenScale ?? this.adaptiveScreenScale,
      safeAreaHudDodge: safeAreaHudDodge ?? this.safeAreaHudDodge,
      preserveAssInlineStyles:
          preserveAssInlineStyles ?? this.preserveAssInlineStyles,
      smoothFadeTransition: smoothFadeTransition ?? this.smoothFadeTransition,
      previewSceneMode: previewSceneMode ?? this.previewSceneMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isCustomPreset': isCustomPreset,
        'fontFamily': fontFamily,
        'fontSize': fontSize,
        'fontWeight': fontWeight,
        'isItalic': isItalic,
        'uppercaseLatin': uppercaseLatin,
        'letterSpacing': letterSpacing,
        'lineHeight': lineHeight,
        'textAlign': textAlign.name,
        'maxWidthRatio': maxWidthRatio,
        'textColorArgb': textColorArgb,
        'textOpacity': textOpacity,
        'enableGradientText': enableGradientText,
        'gradientEndColorArgb': gradientEndColorArgb,
        'gradientAngleDeg': gradientAngleDeg,
        'outlineColorArgb': outlineColorArgb,
        'outlineWidth': outlineWidth,
        'outlineOpacity': outlineOpacity,
        'glowColorArgb': glowColorArgb,
        'glowRadius': glowRadius,
        'shadowOffsetX': shadowOffsetX,
        'shadowOffsetY': shadowOffsetY,
        'backgroundMode': backgroundMode.name,
        'backgroundColorArgb': backgroundColorArgb,
        'backgroundOpacity': backgroundOpacity,
        'boxPaddingHorizontal': boxPaddingHorizontal,
        'boxPaddingVertical': boxPaddingVertical,
        'borderRadius': borderRadius,
        'glassBlurSigma': glassBlurSigma,
        'verticalPosition': verticalPosition,
        'customDragXRatio': customDragXRatio,
        'customDragYRatio': customDragYRatio,
        'showDualSubtitles': showDualSubtitles,
        'secondaryTextColorArgb': secondaryTextColorArgb,
        'secondaryScale': secondaryScale,
        'dualSpacing': dualSpacing,
        'enableSpeakerAutoColor': enableSpeakerAutoColor,
        'showSpeakerBadge': showSpeakerBadge,
        'speakerBadgeIconStyle': speakerBadgeIconStyle.name,
        'speakerBadgePlacement': speakerBadgePlacement.name,
        'speakerBadgeScale': speakerBadgeScale,
        'speakerBadgeOpacity': speakerBadgeOpacity,
        'speakerColors': speakerColors,
        'dimSfxCues': dimSfxCues,
        'sfxScale': sfxScale,
        'sfxColorArgb': sfxColorArgb,
        'enableKeywordHighlight': enableKeywordHighlight,
        'keywordHighlightColorArgb': keywordHighlightColorArgb,
        'highlightKeywords': highlightKeywords,
        'enableReadabilityGuard': enableReadabilityGuard,
        'targetContrastRatio': targetContrastRatio,
        'autoAdaptiveScrim': autoAdaptiveScrim,
        'autoBidiDirection': autoBidiDirection,
        'autoLineBalance': autoLineBalance,
        'maxCharsPerLine': maxCharsPerLine,
        'adaptiveScreenScale': adaptiveScreenScale,
        'safeAreaHudDodge': safeAreaHudDodge,
        'preserveAssInlineStyles': preserveAssInlineStyles,
        'smoothFadeTransition': smoothFadeTransition,
        'previewSceneMode': previewSceneMode.name,
      };

  String toJsonString() => jsonEncode(toJson());

  factory SubtitleStyleConfig.fromJson(Map<String, dynamic> json) {
    final rawSpeakerColors = json['speakerColors'];
    final speakerColors = <String, int>{};
    if (rawSpeakerColors is Map) {
      rawSpeakerColors.forEach((k, v) {
        if (k is String && v is num) {
          speakerColors[k] = v.toInt();
        }
      });
    }

    final rawKeywords = json['highlightKeywords'];
    final keywords = rawKeywords is List
        ? rawKeywords.whereType<String>().toList()
        : const <String>[];

    return SubtitleStyleConfig(
      id: json['id'] as String? ?? 'classic_cinema',
      name: json['name'] as String? ?? 'سينمائي أبيض',
      isCustomPreset: json['isCustomPreset'] as bool? ?? false,
      fontFamily: json['fontFamily'] as String? ?? 'Cairo',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 23.0,
      fontWeight: (json['fontWeight'] as num?)?.toInt() ?? 700,
      isItalic: json['isItalic'] as bool? ?? false,
      uppercaseLatin: json['uppercaseLatin'] as bool? ?? false,
      letterSpacing: (json['letterSpacing'] as num?)?.toDouble() ?? 0.0,
      lineHeight: (json['lineHeight'] as num?)?.toDouble() ?? 1.38,
      textAlign: SubtitleTextAlignMode.values.firstWhere(
        (e) => e.name == json['textAlign'],
        orElse: () => SubtitleTextAlignMode.center,
      ),
      maxWidthRatio: (json['maxWidthRatio'] as num?)?.toDouble() ?? 0.90,
      textColorArgb: (json['textColorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF,
      textOpacity: (json['textOpacity'] as num?)?.toDouble() ?? 1.0,
      enableGradientText: json['enableGradientText'] as bool? ?? false,
      gradientEndColorArgb:
          (json['gradientEndColorArgb'] as num?)?.toInt() ?? 0xFF38BDF8,
      gradientAngleDeg: (json['gradientAngleDeg'] as num?)?.toDouble() ?? 90.0,
      outlineColorArgb:
          (json['outlineColorArgb'] as num?)?.toInt() ?? 0xFF000000,
      outlineWidth: (json['outlineWidth'] as num?)?.toDouble() ?? 2.6,
      outlineOpacity: (json['outlineOpacity'] as num?)?.toDouble() ?? 0.95,
      glowColorArgb: (json['glowColorArgb'] as num?)?.toInt() ?? 0xFF000000,
      glowRadius: (json['glowRadius'] as num?)?.toDouble() ?? 6.0,
      shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 0.0,
      shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 1.5,
      backgroundMode: SubtitleBackgroundMode.values.firstWhere(
        (e) => e.name == json['backgroundMode'],
        orElse: () => SubtitleBackgroundMode.none,
      ),
      backgroundColorArgb:
          (json['backgroundColorArgb'] as num?)?.toInt() ?? 0xFF0B0E14,
      backgroundOpacity: (json['backgroundOpacity'] as num?)?.toDouble() ?? 0.72,
      boxPaddingHorizontal:
          (json['boxPaddingHorizontal'] as num?)?.toDouble() ?? 16.0,
      boxPaddingVertical:
          (json['boxPaddingVertical'] as num?)?.toDouble() ?? 7.0,
      borderRadius: (json['borderRadius'] as num?)?.toDouble() ?? 10.0,
      glassBlurSigma: (json['glassBlurSigma'] as num?)?.toDouble() ?? 10.0,
      verticalPosition: (json['verticalPosition'] as num?)?.toDouble() ?? 0.87,
      customDragXRatio: (json['customDragXRatio'] as num?)?.toDouble(),
      customDragYRatio: (json['customDragYRatio'] as num?)?.toDouble(),
      showDualSubtitles: json['showDualSubtitles'] as bool? ?? true,
      secondaryTextColorArgb:
          (json['secondaryTextColorArgb'] as num?)?.toInt() ?? 0xFFD1D5DB,
      secondaryScale: (json['secondaryScale'] as num?)?.toDouble() ?? 0.76,
      dualSpacing: (json['dualSpacing'] as num?)?.toDouble() ?? 6.0,
      enableSpeakerAutoColor: json['enableSpeakerAutoColor'] as bool? ?? true,
      showSpeakerBadge: json['showSpeakerBadge'] as bool? ?? true,
      speakerBadgeIconStyle: SubtitleBadgeIconStyle.values.firstWhere(
        (e) => e.name == json['speakerBadgeIconStyle'],
        orElse: () => SubtitleBadgeIconStyle.hairEyeDual,
      ),
      speakerBadgePlacement: SubtitleBadgePlacement.values.firstWhere(
        (e) => e.name == json['speakerBadgePlacement'],
        orElse: () => SubtitleBadgePlacement.above,
      ),
      speakerBadgeScale:
          ((json['speakerBadgeScale'] as num?)?.toDouble() ?? 1.0)
              .clamp(0.6, 1.6),
      speakerBadgeOpacity:
          ((json['speakerBadgeOpacity'] as num?)?.toDouble() ?? 0.92)
              .clamp(0.2, 1.0),
      speakerColors: speakerColors,
      dimSfxCues: json['dimSfxCues'] as bool? ?? true,
      sfxScale: (json['sfxScale'] as num?)?.toDouble() ?? 0.82,
      sfxColorArgb: (json['sfxColorArgb'] as num?)?.toInt() ?? 0xFFB0BEC5,
      enableKeywordHighlight: json['enableKeywordHighlight'] as bool? ?? false,
      keywordHighlightColorArgb:
          (json['keywordHighlightColorArgb'] as num?)?.toInt() ?? 0xFFFDE047,
      highlightKeywords: keywords,
      enableReadabilityGuard: json['enableReadabilityGuard'] as bool? ?? true,
      targetContrastRatio:
          (json['targetContrastRatio'] as num?)?.toDouble() ?? 7.0,
      autoAdaptiveScrim: json['autoAdaptiveScrim'] as bool? ?? true,
      autoBidiDirection: json['autoBidiDirection'] as bool? ?? true,
      autoLineBalance: json['autoLineBalance'] as bool? ?? true,
      maxCharsPerLine: (json['maxCharsPerLine'] as num?)?.toInt() ?? 42,
      adaptiveScreenScale: json['adaptiveScreenScale'] as bool? ?? true,
      safeAreaHudDodge: json['safeAreaHudDodge'] as bool? ?? true,
      preserveAssInlineStyles: json['preserveAssInlineStyles'] as bool? ?? true,
      smoothFadeTransition: json['smoothFadeTransition'] as bool? ?? true,
      previewSceneMode: SceneLightingMode.values.firstWhere(
        (e) => e.name == json['previewSceneMode'],
        orElse: () => SceneLightingMode.darkNight,
      ),
    );
  }

  factory SubtitleStyleConfig.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return SubtitleStyleConfig.fromJson(decoded);
      }
    } catch (_) {}
    return classicCinema;
  }

  // ─── Curated Built-in Studio Presets (100% Free & Unlocked) ───

  static const SubtitleStyleConfig classicCinema = SubtitleStyleConfig(
    id: 'classic_cinema',
    name: 'سينمائي أبيض',
    fontFamily: 'Cairo',
    fontSize: 23.0,
    fontWeight: 700,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    outlineWidth: 2.8,
    glowColorArgb: 0xFF000000,
    glowRadius: 6.0,
    backgroundMode: SubtitleBackgroundMode.none,
  );

  static const SubtitleStyleConfig animeGold = SubtitleStyleConfig(
    id: 'anime_gold',
    name: 'أنمي ذهبي',
    fontFamily: 'Tajawal',
    fontSize: 24.0,
    fontWeight: 800,
    textColorArgb: 0xFFFFD54F,
    outlineColorArgb: 0xFF1A1000,
    outlineWidth: 3.4,
    glowColorArgb: 0xFFFFA000,
    glowRadius: 8.0,
    backgroundMode: SubtitleBackgroundMode.none,
  );

  static const SubtitleStyleConfig sunsetGradient = SubtitleStyleConfig(
    id: 'sunset_gradient',
    name: 'تدرج الغروب',
    fontFamily: 'Readex Pro',
    fontSize: 24.0,
    fontWeight: 700,
    textColorArgb: 0xFFFFF3B0,
    enableGradientText: true,
    gradientEndColorArgb: 0xFFFF7B54,
    gradientAngleDeg: 90.0,
    outlineColorArgb: 0xFF180A05,
    outlineWidth: 3.2,
    glowColorArgb: 0xFFFB923C,
    glowRadius: 7.0,
  );

  static const SubtitleStyleConfig auroraCyan = SubtitleStyleConfig(
    id: 'aurora_cyan',
    name: 'أورورا سماوي',
    fontFamily: 'Alexandria',
    fontSize: 23.0,
    fontWeight: 700,
    textColorArgb: 0xFF67E8F9,
    enableGradientText: true,
    gradientEndColorArgb: 0xFFA78BFA,
    gradientAngleDeg: 0.0,
    outlineColorArgb: 0xFF082F49,
    outlineWidth: 3.0,
    glowColorArgb: 0xFF06B6D4,
    glowRadius: 11.0,
  );

  static const SubtitleStyleConfig netflixGlass = SubtitleStyleConfig(
    id: 'netflix_glass',
    name: 'زجاجي فاخر',
    fontFamily: 'IBM Plex Sans Arabic',
    fontSize: 21.0,
    fontWeight: 600,
    textColorArgb: 0xFFF8FAFC,
    outlineWidth: 0.0,
    glowRadius: 2.0,
    backgroundMode: SubtitleBackgroundMode.glassBlur,
    backgroundColorArgb: 0xFF090D16,
    backgroundOpacity: 0.62,
    boxPaddingHorizontal: 18.0,
    boxPaddingVertical: 8.0,
    borderRadius: 14.0,
    glassBlurSigma: 12.0,
  );

  static const SubtitleStyleConfig streamingBox = SubtitleStyleConfig(
    id: 'streaming_box',
    name: 'نتفلكس كلاسيك',
    fontFamily: 'Noto Sans Arabic',
    fontSize: 21.0,
    fontWeight: 600,
    textColorArgb: 0xFFFFFFFF,
    outlineWidth: 0.0,
    glowRadius: 0.0,
    backgroundMode: SubtitleBackgroundMode.box,
    backgroundColorArgb: 0xFF0B0B0F,
    backgroundOpacity: 0.80,
    boxPaddingHorizontal: 14.0,
    boxPaddingVertical: 6.0,
    borderRadius: 6.0,
  );

  static const SubtitleStyleConfig cinemaPill = SubtitleStyleConfig(
    id: 'cinema_pill',
    name: 'كبسولة ناعمة',
    fontFamily: 'Almarai',
    fontSize: 21.0,
    fontWeight: 700,
    textColorArgb: 0xFFFFFFFF,
    outlineWidth: 0.0,
    glowRadius: 0.0,
    backgroundMode: SubtitleBackgroundMode.pill,
    backgroundColorArgb: 0xFF111827,
    backgroundOpacity: 0.84,
    boxPaddingHorizontal: 22.0,
    boxPaddingVertical: 8.0,
    borderRadius: 999.0,
  );

  static const SubtitleStyleConfig sakuraRose = SubtitleStyleConfig(
    id: 'sakura_rose',
    name: 'ساكورا وردي',
    fontFamily: 'Changa',
    fontSize: 23.0,
    fontWeight: 700,
    textColorArgb: 0xFFFCE7F3,
    enableGradientText: true,
    gradientEndColorArgb: 0xFFF472B6,
    outlineColorArgb: 0xFF3B0764,
    outlineWidth: 3.0,
    glowColorArgb: 0xFFEC4899,
    glowRadius: 8.0,
  );

  static const SubtitleStyleConfig emeraldNight = SubtitleStyleConfig(
    id: 'emerald_night',
    name: 'زمردي هادئ',
    fontFamily: 'Rubik',
    fontSize: 22.0,
    fontWeight: 700,
    textColorArgb: 0xFF6EE7B7,
    outlineColorArgb: 0xFF022C22,
    outlineWidth: 2.8,
    glowColorArgb: 0xFF10B981,
    glowRadius: 9.0,
  );

  static const SubtitleStyleConfig documentaryAmiri = SubtitleStyleConfig(
    id: 'documentary_amiri',
    name: 'وثائقي أدبي',
    fontFamily: 'Amiri',
    fontSize: 26.0,
    fontWeight: 700,
    lineHeight: 1.5,
    textColorArgb: 0xFFFEF3C7,
    outlineColorArgb: 0xFF000000,
    outlineWidth: 2.2,
    glowRadius: 4.0,
    backgroundMode: SubtitleBackgroundMode.cinemaBar,
    backgroundColorArgb: 0xFF050507,
    backgroundOpacity: 0.58,
  );

  static const SubtitleStyleConfig highContrastYellow = SubtitleStyleConfig(
    id: 'high_contrast_yellow',
    name: 'وضوح فائق (AAA)',
    fontFamily: 'Readex Pro',
    fontSize: 24.0,
    fontWeight: 800,
    textColorArgb: 0xFFFDE047,
    outlineColorArgb: 0xFF000000,
    outlineWidth: 3.8,
    backgroundMode: SubtitleBackgroundMode.box,
    backgroundColorArgb: 0xFF000000,
    backgroundOpacity: 0.85,
    boxPaddingHorizontal: 16.0,
    boxPaddingVertical: 7.0,
    borderRadius: 8.0,
    targetContrastRatio: 7.0,
    autoAdaptiveScrim: true,
  );

  static const List<SubtitleStyleConfig> builtInPresets = [
    classicCinema,
    animeGold,
    sunsetGradient,
    auroraCyan,
    netflixGlass,
    streamingBox,
    cinemaPill,
    sakuraRose,
    emeraldNight,
    documentaryAmiri,
    highContrastYellow,
  ];

  /// Curated harmonious WCAG-friendly speaker palette for automatic multi-speaker coloring.
  static const List<int> harmoniousSpeakerPalette = [
    0xFF38BDF8, // Sky Cyan
    0xFFFBBF24, // Anime Gold
    0xFF4ADE80, // Mint Emerald
    0xFFF472B6, // Sakura Pink
    0xFFA78BFA, // Soft Violet
    0xFFFB923C, // Warm Amber
    0xFF2DD4BF, // Teal
    0xFFF87171, // Coral Red
    0xFFE2E8F0, // Ice Silver
    0xFFBEF264, // Lime
  ];

  /// Curated fonts supported via Google Fonts with strong Arabic + Latin coverage.
  static const List<String> arabicFonts = [
    'Cairo',
    'Tajawal',
    'Readex Pro',
    'IBM Plex Sans Arabic',
    'Noto Sans Arabic',
    'Almarai',
    'Alexandria',
    'Changa',
    'El Messiri',
    'Amiri',
    'Rubik',
  ];

  static const List<String> latinFonts = [
    'Inter',
    'Outfit',
    'Roboto',
    'Montserrat',
    'Poppins',
    'Noto Sans',
    'Open Sans',
    'Lato',
  ];

  static const List<String> allFonts = [
    ...arabicFonts,
    ...latinFonts,
  ];
}
