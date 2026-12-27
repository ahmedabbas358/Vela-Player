/// Strategy for deriving a character's dynamic subtitle color from visual attributes.
enum CharacterColorStrategy {
  eye('لون العيون'),
  hair('لون الشعر'),
  eyeHairBlend('مزيج العين والشعر'),
  dominant('اللون السائد'),
  custom('لون مخصص'),
  adaptiveContrast('تباين تكيّفي ذكي');

  final String labelAr;
  const CharacterColorStrategy(this.labelAr);
}

/// Subtle transition animation applied when a character starts speaking.
enum CharacterAnimationStyle {
  none('بدون'),
  fade('تلاشي ناعم'),
  pop('نبض خفيف'),
  slide('انزلاق هادئ');

  final String labelAr;
  const CharacterAnimationStyle(this.labelAr);
}

/// Performance preset for real-time AI/frame analysis alongside playback.
enum AiPerformanceProfile {
  batterySaver('توفير البطارية', 'أقل استهلاك للموارد والبطارية'),
  balanced('متوازن', 'توازن مثالي بين الدقة وسلاسة التشغيل'),
  highAccuracy('دقة عالية', 'تحليل أعمق للإطارات والألوان والشخصيات'),
  manual('يدوي', 'تحكم كامل عند الطلب فقط');

  final String labelAr;
  final String descriptionAr;
  const AiPerformanceProfile(this.labelAr, this.descriptionAr);
}

/// Persistent visual & subtitle identity profile for a character/speaker.
/// Works for anime, animated shows, movies, and TV series across sessions and episodes.
class CharacterProfile {
  final String characterId;
  final String name;
  final List<String> aliases;
  final String? mediaKey;
  final String? gender;
  final String? notes;

  // Extracted appearance pigments
  final String? hairColorHex;
  final String? secondaryHairColorHex;
  final String? eyeColorHex;
  final String? secondaryEyeColorHex; // Non-null when heterochromia detected
  final String? clothingColorHex;

  // Dynamic subtitle color derivation
  final CharacterColorStrategy colorStrategy;
  final double eyeBlendWeight; // 0.0 (hair only) .. 1.0 (eye only)
  final String assignedSubtitleColorHex;
  final double confidence;
  final bool isLocked;

  // Character-specific typography & style overrides (null = inherit global style)
  final String? fontFamily;
  final double fontSizeScale; // 0.75 .. 1.40
  final int? fontWeight; // 300 .. 800
  final bool? isItalic;
  final String? outlineColorHex;
  final double? outlineWidth;
  final String? backgroundColorHex;
  final double? backgroundOpacity;
  final double? textOpacity;
  final CharacterAnimationStyle animationStyle;

  // Optional tiny reference avatar snapshot (base64 PNG)
  final String? referenceAvatarBase64;
  final DateTime? updatedAt;

  const CharacterProfile({
    required this.characterId,
    required this.name,
    this.aliases = const [],
    this.mediaKey,
    this.gender,
    this.notes,
    this.hairColorHex,
    this.secondaryHairColorHex,
    this.eyeColorHex,
    this.secondaryEyeColorHex,
    this.clothingColorHex,
    this.colorStrategy = CharacterColorStrategy.eyeHairBlend,
    this.eyeBlendWeight = 0.5,
    required this.assignedSubtitleColorHex,
    this.confidence = 1.0,
    this.isLocked = false,
    this.fontFamily,
    this.fontSizeScale = 1.0,
    this.fontWeight,
    this.isItalic,
    this.outlineColorHex,
    this.outlineWidth,
    this.backgroundColorHex,
    this.backgroundOpacity,
    this.textOpacity,
    this.animationStyle = CharacterAnimationStyle.fade,
    this.referenceAvatarBase64,
    this.updatedAt,
  });

  bool get hasHeterochromia =>
      secondaryEyeColorHex != null &&
      secondaryEyeColorHex!.isNotEmpty &&
      secondaryEyeColorHex!.toUpperCase() != eyeColorHex?.toUpperCase();

  /// Returns true if [speakerTag] matches this character's primary name or any alias.
  bool matchesSpeaker(String speakerTag) {
    final norm = speakerTag.trim().toLowerCase();
    if (norm.isEmpty) return false;
    if (name.trim().toLowerCase() == norm) return true;
    return aliases.any((a) => a.trim().toLowerCase() == norm);
  }

  CharacterProfile copyWith({
    String? characterId,
    String? name,
    List<String>? aliases,
    String? mediaKey,
    String? gender,
    String? notes,
    String? hairColorHex,
    String? secondaryHairColorHex,
    String? eyeColorHex,
    String? secondaryEyeColorHex,
    bool clearSecondaryEye = false,
    String? clothingColorHex,
    CharacterColorStrategy? colorStrategy,
    double? eyeBlendWeight,
    String? assignedSubtitleColorHex,
    double? confidence,
    bool? isLocked,
    String? fontFamily,
    bool clearFontFamily = false,
    double? fontSizeScale,
    int? fontWeight,
    bool? isItalic,
    String? outlineColorHex,
    double? outlineWidth,
    String? backgroundColorHex,
    double? backgroundOpacity,
    double? textOpacity,
    CharacterAnimationStyle? animationStyle,
    String? referenceAvatarBase64,
    DateTime? updatedAt,
  }) {
    return CharacterProfile(
      characterId: characterId ?? this.characterId,
      name: name ?? this.name,
      aliases: aliases ?? this.aliases,
      mediaKey: mediaKey ?? this.mediaKey,
      gender: gender ?? this.gender,
      notes: notes ?? this.notes,
      hairColorHex: hairColorHex ?? this.hairColorHex,
      secondaryHairColorHex:
          secondaryHairColorHex ?? this.secondaryHairColorHex,
      eyeColorHex: eyeColorHex ?? this.eyeColorHex,
      secondaryEyeColorHex: clearSecondaryEye
          ? null
          : (secondaryEyeColorHex ?? this.secondaryEyeColorHex),
      clothingColorHex: clothingColorHex ?? this.clothingColorHex,
      colorStrategy: colorStrategy ?? this.colorStrategy,
      eyeBlendWeight: eyeBlendWeight ?? this.eyeBlendWeight,
      assignedSubtitleColorHex:
          assignedSubtitleColorHex ?? this.assignedSubtitleColorHex,
      confidence: confidence ?? this.confidence,
      isLocked: isLocked ?? this.isLocked,
      fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
      fontSizeScale: fontSizeScale ?? this.fontSizeScale,
      fontWeight: fontWeight ?? this.fontWeight,
      isItalic: isItalic ?? this.isItalic,
      outlineColorHex: outlineColorHex ?? this.outlineColorHex,
      outlineWidth: outlineWidth ?? this.outlineWidth,
      backgroundColorHex: backgroundColorHex ?? this.backgroundColorHex,
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      textOpacity: textOpacity ?? this.textOpacity,
      animationStyle: animationStyle ?? this.animationStyle,
      referenceAvatarBase64:
          referenceAvatarBase64 ?? this.referenceAvatarBase64,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'characterId': characterId,
        'name': name,
        'aliases': aliases,
        'mediaKey': mediaKey,
        'gender': gender,
        'notes': notes,
        'hairColorHex': hairColorHex,
        'secondaryHairColorHex': secondaryHairColorHex,
        'eyeColorHex': eyeColorHex,
        'secondaryEyeColorHex': secondaryEyeColorHex,
        'clothingColorHex': clothingColorHex,
        'colorStrategy': colorStrategy.name,
        'eyeBlendWeight': eyeBlendWeight,
        'assignedSubtitleColorHex': assignedSubtitleColorHex,
        'confidence': confidence,
        'isLocked': isLocked,
        'fontFamily': fontFamily,
        'fontSizeScale': fontSizeScale,
        'fontWeight': fontWeight,
        'isItalic': isItalic,
        'outlineColorHex': outlineColorHex,
        'outlineWidth': outlineWidth,
        'backgroundColorHex': backgroundColorHex,
        'backgroundOpacity': backgroundOpacity,
        'textOpacity': textOpacity,
        'animationStyle': animationStyle.name,
        'referenceAvatarBase64': referenceAvatarBase64,
        'updatedAt': updatedAt?.toIso8601String(),
      };

  factory CharacterProfile.fromJson(Map<String, dynamic> json) =>
      CharacterProfile(
        characterId: json['characterId'] as String? ?? 'char_unknown',
        name: json['name'] as String? ?? 'شخصية',
        aliases: (json['aliases'] is List)
            ? (json['aliases'] as List).whereType<String>().toList()
            : const [],
        mediaKey: json['mediaKey'] as String?,
        gender: json['gender'] as String?,
        notes: json['notes'] as String?,
        hairColorHex: json['hairColorHex'] as String?,
        secondaryHairColorHex: json['secondaryHairColorHex'] as String?,
        eyeColorHex: json['eyeColorHex'] as String?,
        secondaryEyeColorHex: json['secondaryEyeColorHex'] as String?,
        clothingColorHex: json['clothingColorHex'] as String?,
        colorStrategy: CharacterColorStrategy.values.firstWhere(
          (e) => e.name == json['colorStrategy'],
          orElse: () => CharacterColorStrategy.eyeHairBlend,
        ),
        eyeBlendWeight: (json['eyeBlendWeight'] as num?)?.toDouble() ?? 0.5,
        assignedSubtitleColorHex:
            json['assignedSubtitleColorHex'] as String? ?? '#FFFFFF',
        confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
        isLocked: json['isLocked'] as bool? ?? false,
        fontFamily: json['fontFamily'] as String?,
        fontSizeScale: (json['fontSizeScale'] as num?)?.toDouble() ?? 1.0,
        fontWeight: (json['fontWeight'] as num?)?.toInt(),
        isItalic: json['isItalic'] as bool?,
        outlineColorHex: json['outlineColorHex'] as String?,
        outlineWidth: (json['outlineWidth'] as num?)?.toDouble(),
        backgroundColorHex: json['backgroundColorHex'] as String?,
        backgroundOpacity: (json['backgroundOpacity'] as num?)?.toDouble(),
        textOpacity: (json['textOpacity'] as num?)?.toDouble(),
        animationStyle: CharacterAnimationStyle.values.firstWhere(
          (e) => e.name == json['animationStyle'],
          orElse: () => CharacterAnimationStyle.fade,
        ),
        referenceAvatarBase64: json['referenceAvatarBase64'] as String?,
        updatedAt: json['updatedAt'] is String
            ? DateTime.tryParse(json['updatedAt'] as String)
            : null,
      );
}
