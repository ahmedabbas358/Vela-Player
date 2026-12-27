import 'package:subtitle_core/subtitle_core.dart';

/// Supported languages for subtitle translation (with Arabic labels & RTL hints).
class SubtitleLanguage {
  final String code;
  final String nameAr;
  final String nativeName;
  final bool isRtl;

  const SubtitleLanguage({
    required this.code,
    required this.nameAr,
    required this.nativeName,
    this.isRtl = false,
  });

  static const SubtitleLanguage auto = SubtitleLanguage(
    code: 'auto',
    nameAr: 'كشف تلقائي',
    nativeName: 'Auto-Detect',
  );

  static const List<SubtitleLanguage> all = [
    SubtitleLanguage(code: 'ar', nameAr: 'العربية', nativeName: 'العربية', isRtl: true),
    SubtitleLanguage(code: 'en', nameAr: 'الإنجليزية', nativeName: 'English'),
    SubtitleLanguage(code: 'ja', nameAr: 'اليابانية', nativeName: '日本語'),
    SubtitleLanguage(code: 'ko', nameAr: 'الكورية', nativeName: '한국어'),
    SubtitleLanguage(code: 'zh-CN', nameAr: 'الصينية (مبسطة)', nativeName: '简体中文'),
    SubtitleLanguage(code: 'zh-TW', nameAr: 'الصينية (تقليدية)', nativeName: '繁體中文'),
    SubtitleLanguage(code: 'tr', nameAr: 'التركية', nativeName: 'Türkçe'),
    SubtitleLanguage(code: 'fr', nameAr: 'الفرنسية', nativeName: 'Français'),
    SubtitleLanguage(code: 'es', nameAr: 'الإسبانية', nativeName: 'Español'),
    SubtitleLanguage(code: 'de', nameAr: 'الألمانية', nativeName: 'Deutsch'),
    SubtitleLanguage(code: 'it', nameAr: 'الإيطالية', nativeName: 'Italiano'),
    SubtitleLanguage(code: 'ru', nameAr: 'الروسية', nativeName: 'Русский'),
    SubtitleLanguage(code: 'pt', nameAr: 'البرتغالية', nativeName: 'Português'),
    SubtitleLanguage(code: 'fa', nameAr: 'الفارسية', nativeName: 'فارسی', isRtl: true),
    SubtitleLanguage(code: 'ur', nameAr: 'الأردية', nativeName: 'اردو', isRtl: true),
    SubtitleLanguage(code: 'he', nameAr: 'العبرية', nativeName: 'עברית', isRtl: true),
    SubtitleLanguage(code: 'hi', nameAr: 'الهندية', nativeName: 'हिन्दी'),
    SubtitleLanguage(code: 'id', nameAr: 'الإندونيسية', nativeName: 'Bahasa Indonesia'),
    SubtitleLanguage(code: 'ms', nameAr: 'الماليزية', nativeName: 'Bahasa Melayu'),
    SubtitleLanguage(code: 'nl', nameAr: 'الهولندية', nativeName: 'Nederlands'),
    SubtitleLanguage(code: 'pl', nameAr: 'البولندية', nativeName: 'Polski'),
    SubtitleLanguage(code: 'sv', nameAr: 'السويدية', nativeName: 'Svenska'),
    SubtitleLanguage(code: 'no', nameAr: 'النرويجية', nativeName: 'Norsk'),
    SubtitleLanguage(code: 'da', nameAr: 'الدنماركية', nativeName: 'Dansk'),
    SubtitleLanguage(code: 'fi', nameAr: 'الفنلندية', nativeName: 'Suomi'),
    SubtitleLanguage(code: 'el', nameAr: 'اليونانية', nativeName: 'Ελληνικά'),
    SubtitleLanguage(code: 'cs', nameAr: 'التشيكية', nativeName: 'Čeština'),
    SubtitleLanguage(code: 'ro', nameAr: 'الرومانية', nativeName: 'Română'),
    SubtitleLanguage(code: 'uk', nameAr: 'الأوكرانية', nativeName: 'Українська'),
    SubtitleLanguage(code: 'hu', nameAr: 'المجرية', nativeName: 'Magyar'),
    SubtitleLanguage(code: 'th', nameAr: 'التايلاندية', nativeName: 'ไทย'),
    SubtitleLanguage(code: 'vi', nameAr: 'الفيتنامية', nativeName: 'Tiếng Việt'),
    SubtitleLanguage(code: 'tl', nameAr: 'الفلبينية', nativeName: 'Filipino'),
    SubtitleLanguage(code: 'bn', nameAr: 'البنغالية', nativeName: 'বাংলা'),
    SubtitleLanguage(code: 'sw', nameAr: 'السواحيلية', nativeName: 'Kiswahili'),
  ];

  static SubtitleLanguage byCode(String code) {
    if (code == 'auto') return auto;
    final lower = code.toLowerCase();
    for (final lang in all) {
      if (lang.code.toLowerCase() == lower ||
          lang.code.split('-').first.toLowerCase() == lower) {
        return lang;
      }
    }
    return SubtitleLanguage(code: code, nameAr: code.toUpperCase(), nativeName: code);
  }
}

/// Available translation engines (free built-in + optional user BYO API keys).
enum TranslationEngineType {
  autoBest(
    'تلقائي ذكي (الأعلى دقة)',
    'يختار أفضل محرك متاح تلقائياً مع بديل فوري عند التعطل',
    requiresKey: false,
  ),
  googleGtx(
    'Google Neural (مجاني)',
    'سريع ودقيق جداً دون الحاجة لمفتاح API',
    requiresKey: false,
  ),
  myMemory(
    'MyMemory TM (مجاني رسمي)',
    'ذاكرة ترجمة بشرية وآلية موثوقة (حد يومي أكبر بإضافة بريدك)',
    requiresKey: false,
  ),
  libreTranslate(
    'LibreTranslate (مفتوح المصدر)',
    'يعمل مع الخادم العام أو خادمك المحلي للخصوصية التامة',
    requiresKey: false,
  ),
  lingva(
    'Lingva Translate',
    'وسيط خصوصية مفتوح المصدر لترجمة جوجل',
    requiresKey: false,
  ),
  gemini(
    'Gemini AI (سياقي سينمائي)',
    'أعلى دقة للأفلام والأنمي مع مراعاة الجنس والسياق والمسرد (مفتاحك الخاص)',
    requiresKey: true,
  ),
  openAiCompatible(
    'OpenAI / Ollama / Groq',
    'متوافق مع أي مزود LLM أو نموذج محلي (Ollama)',
    requiresKey: true,
  ),
  deepL(
    'DeepL API',
    'ترجمة احترافية عالية السلاسة للغات الأوروبية واليابانية والعربية',
    requiresKey: true,
  );

  final String displayName;
  final String descriptionAr;
  final bool requiresKey;

  const TranslationEngineType(
    this.displayName,
    this.descriptionAr, {
    required this.requiresKey,
  });
}

/// Configuration for running a subtitle translation job.
class TranslationConfig {
  final TranslationEngineType engine;
  final String sourceLanguage;
  final String targetLanguage;
  final int batchSize;
  final bool polishArabicPunctuation;
  final bool balanceLines;
  final int maxCharsPerLine;
  final bool preserveOriginalForDual;
  final Map<String, String> glossary;
  final String? customEndpointUrl;
  final String? apiKey;
  final String? modelName;
  final String? myMemoryEmail;

  const TranslationConfig({
    this.engine = TranslationEngineType.autoBest,
    this.sourceLanguage = 'auto',
    this.targetLanguage = 'ar',
    this.batchSize = 12,
    this.polishArabicPunctuation = true,
    this.balanceLines = true,
    this.maxCharsPerLine = 42,
    this.preserveOriginalForDual = true,
    this.glossary = const {},
    this.customEndpointUrl,
    this.apiKey,
    this.modelName,
    this.myMemoryEmail,
  });

  TranslationConfig copyWith({
    TranslationEngineType? engine,
    String? sourceLanguage,
    String? targetLanguage,
    int? batchSize,
    bool? polishArabicPunctuation,
    bool? balanceLines,
    int? maxCharsPerLine,
    bool? preserveOriginalForDual,
    Map<String, String>? glossary,
    String? customEndpointUrl,
    String? apiKey,
    String? modelName,
    String? myMemoryEmail,
  }) {
    return TranslationConfig(
      engine: engine ?? this.engine,
      sourceLanguage: sourceLanguage ?? this.sourceLanguage,
      targetLanguage: targetLanguage ?? this.targetLanguage,
      batchSize: batchSize ?? this.batchSize,
      polishArabicPunctuation:
          polishArabicPunctuation ?? this.polishArabicPunctuation,
      balanceLines: balanceLines ?? this.balanceLines,
      maxCharsPerLine: maxCharsPerLine ?? this.maxCharsPerLine,
      preserveOriginalForDual:
          preserveOriginalForDual ?? this.preserveOriginalForDual,
      glossary: glossary ?? this.glossary,
      customEndpointUrl: customEndpointUrl ?? this.customEndpointUrl,
      apiKey: apiKey ?? this.apiKey,
      modelName: modelName ?? this.modelName,
      myMemoryEmail: myMemoryEmail ?? this.myMemoryEmail,
    );
  }
}

class TranslationProgress {
  final int completed;
  final int total;
  final int failed;
  final int cachedHits;
  final String activeEngineName;
  final String statusMessage;

  const TranslationProgress({
    required this.completed,
    required this.total,
    this.failed = 0,
    this.cachedHits = 0,
    required this.activeEngineName,
    this.statusMessage = '',
  });

  double get fraction => total <= 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
  int get percent => (fraction * 100).round();
}

class TranslationQualityReport {
  final int score; // 0..100
  final int totalCues;
  final int translatedCount;
  final int failedCount;
  final int unchangedCount;
  final int preservedTagsCount;
  final int preservedGlossaryCount;
  final int highCpsWarnings;
  final List<String> warnings;

  const TranslationQualityReport({
    required this.score,
    required this.totalCues,
    required this.translatedCount,
    required this.failedCount,
    required this.unchangedCount,
    required this.preservedTagsCount,
    required this.preservedGlossaryCount,
    required this.highCpsWarnings,
    required this.warnings,
  });
}

class TranslationRunResult {
  final List<UnifiedSubtitleCue> cues;
  final TranslationQualityReport qualityReport;
  final String enginesUsedSummary;
  final bool wasCancelled;
  final List<String> errors;

  const TranslationRunResult({
    required this.cues,
    required this.qualityReport,
    required this.enginesUsedSummary,
    this.wasCancelled = false,
    this.errors = const [],
  });
}
