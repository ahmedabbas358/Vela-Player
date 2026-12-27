/// All supported subtitle websites, APIs, and web search portals.
enum SubtitleProviderId {
  openSubtitlesStremio(
    'OpenSubtitles (مجاني مباشر)',
    'لا يحتاج مفتاح API • بحث بالمعرّف IMDb',
    requiresKey: false,
    isDirectApi: true,
  ),
  openSubtitlesRest(
    'OpenSubtitles REST v1',
    'أضخم قاعدة بيانات + مطابقة MovieHash',
    requiresKey: true,
    isDirectApi: true,
  ),
  subDl(
    'SubDL',
    'بديل Subscene الأقوى للأفلام والمسلسلات والأنمي',
    requiresKey: true,
    isDirectApi: true,
  ),
  subSource(
    'SubSource',
    'مكتبة مجتمعية ضخمة متعددة اللغات',
    requiresKey: true,
    isDirectApi: true,
  ),
  gestdownAddic7ed(
    'Gestdown / Addic7ed',
    'لا يحتاج مفتاح API • ممتاز للمسلسلات',
    requiresKey: false,
    isDirectApi: true,
  ),
  wyzieAggregator(
    'Wyzie Subs (مجمّع)',
    'يجمع عدة مواقع ترجمة في بحث واحد',
    requiresKey: true,
    isDirectApi: true,
  ),
  jimaku(
    'Jimaku.cc (أنمي ياباني)',
    'الأفضل لترجمات الأنمي اليابانية (مفتاح اختياري)',
    requiresKey: true,
    isDirectApi: true,
  ),
  customStremioAddon(
    'إضافة Stremio مخصصة',
    'أضف أي رابط Stremio Subtitle Addon ليدعم أي موقع',
    requiresKey: false,
    isDirectApi: true,
  ),
  // Direct Web Portals (for sites without public API or behind browser checks)
  kitsunekko(
    'Kitsunekko (أنمي)',
    'بوابة بحث مباشرة لترجمات الأنمي',
    requiresKey: false,
    isDirectApi: false,
  ),
  yifySubtitles(
    'YIFY / YTS Subtitles',
    'بوابة بحث مباشرة لإصدارات الأفلام',
    requiresKey: false,
    isDirectApi: false,
  ),
  podnapisi(
    'Podnapisi.net',
    'بوابة بحث مباشرة لأرشيف أوروبي وعالمي ضخم',
    requiresKey: false,
    isDirectApi: false,
  ),
  subf2m(
    'Subf2m',
    'بوابة بحث مباشرة بديل Subscene',
    requiresKey: false,
    isDirectApi: false,
  ),
  tvSubtitles(
    'TVsubtitles.net',
    'بوابة بحث مباشرة لحلقات المسلسلات',
    requiresKey: false,
    isDirectApi: false,
  );

  final String displayName;
  final String descriptionAr;
  final bool requiresKey;
  final bool isDirectApi;

  const SubtitleProviderId(
    this.displayName,
    this.descriptionAr, {
    required this.requiresKey,
    required this.isDirectApi,
  });
}

/// Unified search request across all subtitle providers.
class SubtitleSearchQuery {
  final String query;
  final String language; // ISO 639-1 e.g. 'ar', 'en', 'ja', 'fr'
  final String? imdbId; // e.g. 'tt0903747'
  final int? tmdbId;
  final int? anilistId;
  final int? year;
  final int? season;
  final int? episode;
  final String? movieHash;
  final bool includeHearingImpaired;

  const SubtitleSearchQuery({
    required this.query,
    this.language = 'ar',
    this.imdbId,
    this.tmdbId,
    this.anilistId,
    this.year,
    this.season,
    this.episode,
    this.movieHash,
    this.includeHearingImpaired = true,
  });

  bool get isSeries => season != null && episode != null;

  bool get hasImdbId =>
      imdbId != null && RegExp(r'^tt\d+$').hasMatch(imdbId!.trim());
}

/// Unified subtitle search result normalized from any provider.
class SubtitleSearchResult {
  final String id;
  final SubtitleProviderId provider;
  final String title;
  final String releaseName;
  final String languageCode;
  final String format; // srt, ass, vtt, zip
  final String downloadUrl;
  final bool isDirectDownload;
  final bool isWebPortalOnly;
  final bool isHearingImpaired;
  final int downloads;
  final double? rating;
  final String? uploader;
  final String? fileId; // Used by OpenSubtitles POST /download
  final Map<String, String> headers;
  final bool hashMatched;

  const SubtitleSearchResult({
    required this.id,
    required this.provider,
    required this.title,
    required this.releaseName,
    required this.languageCode,
    this.format = 'srt',
    required this.downloadUrl,
    this.isDirectDownload = true,
    this.isWebPortalOnly = false,
    this.isHearingImpaired = false,
    this.downloads = 0,
    this.rating,
    this.uploader,
    this.fileId,
    this.headers = const {},
    this.hashMatched = false,
  });

  /// Ranking score combining hash match, hearing-impaired preference, downloads & rating.
  double get relevanceScore {
    double score = 0;
    if (hashMatched) score += 1000;
    if (format == 'srt' || format == 'ass') score += 30;
    if (!isHearingImpaired) score += 10;
    if (downloads > 0) score += (downloads.clamp(0, 50000) / 1000.0);
    if (rating != null) score += rating! * 5;
    if (!isWebPortalOnly) score += 50;
    return score;
  }
}

/// Status summary returned per provider during parallel multi-site searches.
class SubtitleProviderStatus {
  final SubtitleProviderId provider;
  final bool success;
  final int count;
  final String? message;

  const SubtitleProviderStatus({
    required this.provider,
    required this.success,
    required this.count,
    this.message,
  });
}

class MultiProviderSearchResponse {
  final List<SubtitleSearchResult> results;
  final List<SubtitleProviderStatus> statuses;

  const MultiProviderSearchResponse({
    required this.results,
    required this.statuses,
  });
}
