import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:subtitle_core/subtitle_core.dart';

/// Unified multi-site subtitle search & download repository.
///
/// Direct API providers:
/// - OpenSubtitles Stremio Public v3 (no key required)
/// - Gestdown / Addic7ed TV API (no key required)
/// - OpenSubtitles REST API v1 (optional API key + MovieHash exact matching)
/// - SubDL API v1 (optional API key, ZIP extraction)
/// - SubSource API v1 (optional API key, ZIP extraction)
/// - Wyzie Subs Aggregator (optional API key)
/// - Jimaku.cc Anime API (optional API key)
/// - Custom Stremio Subtitle Addon URL (supports ANY community site)
///
/// Direct Web Portal adapters (zero CAPTCHA bypass — clean browser launch links):
/// - Kitsunekko, YIFY/YTS Subtitles, Podnapisi.net, Subf2m, TVsubtitles.net
class SubtitleOnlineRepository {
  final HttpClient Function()? httpClientFactory;

  SubtitleOnlineRepository({this.httpClientFactory});

  /// Searches all enabled providers in parallel and merges + ranks results.
  Future<MultiProviderSearchResponse> searchAll({
    required SubtitleSearchQuery query,
    required Map<SubtitleProviderId, String> apiKeys,
    String customStremioAddonUrl = '',
    Set<SubtitleProviderId>? enabledProviders,
  }) async {
    final active = enabledProviders ?? SubtitleProviderId.values.toSet();
    final futures = <Future<_ProviderSearchBundle>>[];

    if (active.contains(SubtitleProviderId.openSubtitlesStremio)) {
      futures.add(_runSafely(
        SubtitleProviderId.openSubtitlesStremio,
        () => _searchOpenSubtitlesStremio(query),
      ));
    }

    if (active.contains(SubtitleProviderId.gestdownAddic7ed) &&
        query.query.trim().isNotEmpty) {
      futures.add(_runSafely(
        SubtitleProviderId.gestdownAddic7ed,
        () => _searchGestdown(query),
      ));
    }

    if (active.contains(SubtitleProviderId.openSubtitlesRest)) {
      final key = apiKeys[SubtitleProviderId.openSubtitlesRest] ?? '';
      if (key.isNotEmpty) {
        futures.add(_runSafely(
          SubtitleProviderId.openSubtitlesRest,
          () => _searchOpenSubtitlesRest(query, key),
        ));
      } else {
        futures.add(Future.value(const _ProviderSearchBundle(
          status: SubtitleProviderStatus(
            provider: SubtitleProviderId.openSubtitlesRest,
            success: false,
            count: 0,
            message: 'أضف مفتاح API في الإعدادات لتفعيل البحث المباشر',
          ),
          results: [],
        )));
      }
    }

    if (active.contains(SubtitleProviderId.subDl)) {
      final key = apiKeys[SubtitleProviderId.subDl] ?? '';
      if (key.isNotEmpty) {
        futures.add(_runSafely(
          SubtitleProviderId.subDl,
          () => _searchSubDl(query, key),
        ));
      } else {
        futures.add(Future.value(const _ProviderSearchBundle(
          status: SubtitleProviderStatus(
            provider: SubtitleProviderId.subDl,
            success: false,
            count: 0,
            message: 'أضف مفتاح SubDL المجاني في الإعدادات',
          ),
          results: [],
        )));
      }
    }

    if (active.contains(SubtitleProviderId.subSource)) {
      final key = apiKeys[SubtitleProviderId.subSource] ?? '';
      if (key.isNotEmpty) {
        futures.add(_runSafely(
          SubtitleProviderId.subSource,
          () => _searchSubSource(query, key),
        ));
      } else {
        futures.add(Future.value(const _ProviderSearchBundle(
          status: SubtitleProviderStatus(
            provider: SubtitleProviderId.subSource,
            success: false,
            count: 0,
            message: 'أضف مفتاح SubSource المجاني في الإعدادات',
          ),
          results: [],
        )));
      }
    }

    if (active.contains(SubtitleProviderId.wyzieAggregator)) {
      final key = apiKeys[SubtitleProviderId.wyzieAggregator] ?? '';
      if (key.isNotEmpty && (query.hasImdbId || query.tmdbId != null)) {
        futures.add(_runSafely(
          SubtitleProviderId.wyzieAggregator,
          () => _searchWyzie(query, key),
        ));
      } else if (key.isEmpty) {
        futures.add(Future.value(const _ProviderSearchBundle(
          status: SubtitleProviderStatus(
            provider: SubtitleProviderId.wyzieAggregator,
            success: false,
            count: 0,
            message: 'أضف مفتاح Wyzie المجاني في الإعدادات',
          ),
          results: [],
        )));
      }
    }

    if (active.contains(SubtitleProviderId.jimaku)) {
      final key = apiKeys[SubtitleProviderId.jimaku] ?? '';
      if (key.isNotEmpty) {
        futures.add(_runSafely(
          SubtitleProviderId.jimaku,
          () => _searchJimaku(query, key),
        ));
      } else {
        futures.add(Future.value(const _ProviderSearchBundle(
          status: SubtitleProviderStatus(
            provider: SubtitleProviderId.jimaku,
            success: false,
            count: 0,
            message: 'أضف مفتاح Jimaku للأنمي الياباني',
          ),
          results: [],
        )));
      }
    }

    if (active.contains(SubtitleProviderId.customStremioAddon) &&
        customStremioAddonUrl.trim().isNotEmpty &&
        query.hasImdbId) {
      futures.add(_runSafely(
        SubtitleProviderId.customStremioAddon,
        () => _searchCustomStremioAddon(query, customStremioAddonUrl.trim()),
      ));
    }

    final bundles = await Future.wait(futures);
    final allResults = <SubtitleSearchResult>[];
    final statuses = <SubtitleProviderStatus>[];
    for (final b in bundles) {
      allResults.addAll(b.results);
      statuses.add(b.status);
    }

    // Add direct web portals for sites without open REST APIs (always available!).
    if (query.query.trim().isNotEmpty || query.hasImdbId) {
      final portalResults = buildWebPortalLinks(query, active);
      allResults.addAll(portalResults);
    }

    allResults.sort((a, b) => b.relevanceScore.compareTo(a.relevanceScore));
    return MultiProviderSearchResponse(results: allResults, statuses: statuses);
  }

  /// Generates clean direct-search URLs for subtitle websites without public REST APIs.
  List<SubtitleSearchResult> buildWebPortalLinks(
    SubtitleSearchQuery query,
    Set<SubtitleProviderId> active,
  ) {
    final term = query.query.trim().isNotEmpty
        ? query.query.trim()
        : (query.imdbId ?? '');
    final enc = Uri.encodeQueryComponent(term);
    final lang = query.language;
    final list = <SubtitleSearchResult>[];

    void addPortal(SubtitleProviderId id, String url, String hint) {
      if (!active.contains(id)) return;
      list.add(
        SubtitleSearchResult(
          id: 'portal_${id.name}_$enc',
          provider: id,
          title: '$term — فتح في ${id.displayName}',
          releaseName: hint,
          languageCode: lang,
          format: 'web',
          downloadUrl: url,
          isDirectDownload: false,
          isWebPortalOnly: true,
        ),
      );
    }

    addPortal(
      SubtitleProviderId.subf2m,
      'https://subf2m.co/subtitles/searchbytitle?query=$enc',
      'بحث مباشر على موقع Subf2m وتحميل الملف ثم استيراده',
    );
    addPortal(
      SubtitleProviderId.yifySubtitles,
      query.hasImdbId
          ? 'https://yifysubtitles.ch/movie-imdb/${query.imdbId}'
          : 'https://yifysubtitles.ch/search?q=$enc',
      'إصدارات YIFY / YTS للأفلام بدقة عالية',
    );
    addPortal(
      SubtitleProviderId.podnapisi,
      'https://www.podnapisi.net/subtitles/search/?keywords=$enc&language=$lang',
      'أرشيف Podnapisi العالمي للترجمات',
    );
    addPortal(
      SubtitleProviderId.kitsunekko,
      'https://kitsunekko.net/dirlist.php?dir=subtitles%2F',
      'أرشيف Kitsunekko لترجمات الأنمي اليابانية والإنجليزية',
    );
    addPortal(
      SubtitleProviderId.tvSubtitles,
      'https://www.tvsubtitles.net/search.php?q=$enc',
      'ترجمات المسلسلات والأجزاء على TVsubtitles',
    );

    return list;
  }

  /// Downloads a subtitle result (resolving OpenSubtitles POST /download if needed),
  /// automatically unpacks ZIP/GZIP, and decodes UTF-8 / Windows-1256 (Arabic) safely!
  Future<List<ExtractedSubtitleFile>> downloadAndExtract({
    required SubtitleSearchResult result,
    required Map<SubtitleProviderId, String> apiKeys,
  }) async {
    String url = result.downloadUrl;
    final headers = Map<String, String>.from(result.headers);

    if (result.provider == SubtitleProviderId.openSubtitlesRest &&
        result.fileId != null) {
      final apiKey = apiKeys[SubtitleProviderId.openSubtitlesRest] ?? '';
      final dlJson = await _postJson(
        Uri.parse('https://api.opensubtitles.com/api/v1/download'),
        {'file_id': int.tryParse(result.fileId!) ?? result.fileId},
        headers: {
          'Api-Key': apiKey,
          'User-Agent': 'VelaPlayer v2.0',
        },
      );
      final data = jsonDecode(dlJson) as Map<String, dynamic>;
      final link = data['link'] as String?;
      if (link == null || link.isEmpty) {
        throw StateError('لم يرجع OpenSubtitles رابط تنزيل صالح');
      }
      url = link;
    } else if (result.provider == SubtitleProviderId.subSource) {
      final key = apiKeys[SubtitleProviderId.subSource] ?? '';
      if (key.isNotEmpty) headers['X-API-Key'] = key;
    } else if (result.provider == SubtitleProviderId.jimaku) {
      final key = apiKeys[SubtitleProviderId.jimaku] ?? '';
      if (key.isNotEmpty) headers['Authorization'] = key;
    }

    final bytes = await _getBytes(Uri.parse(url), headers: headers);
    final extracted = SubtitleArchiveExtractor.extractSubtitles(
      bytes,
      fallbackFileName:
          '${result.title.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_')}.${result.format == 'zip' ? 'srt' : result.format}',
    );
    if (extracted.isEmpty) {
      throw const FormatException('الملف المحمّل لا يحتوي على ملف ترجمة مدعوم');
    }
    return extracted;
  }

  // ─── Provider Implementations ───

  Future<List<SubtitleSearchResult>> _searchOpenSubtitlesStremio(
    SubtitleSearchQuery q,
  ) async {
    if (!q.hasImdbId) {
      return const [];
    }
    final type = q.isSeries ? 'series' : 'movie';
    final idPart = q.isSeries
        ? '${q.imdbId}:${q.season}:${q.episode}'
        : q.imdbId!;
    final uri = Uri.parse(
      'https://opensubtitles-v3.strem.io/subtitles/$type/$idPart.json',
    );
    return _parseStremioSubtitlesResponse(
      uri: uri,
      provider: SubtitleProviderId.openSubtitlesStremio,
      targetLang: q.language,
    );
  }

  Future<List<SubtitleSearchResult>> _searchCustomStremioAddon(
    SubtitleSearchQuery q,
    String addonBaseUrl,
  ) async {
    var base = addonBaseUrl.replaceAll(RegExp(r'/manifest\.json$'), '');
    base = base.replaceAll(RegExp(r'/$'), '');
    final type = q.isSeries ? 'series' : 'movie';
    final idPart = q.isSeries
        ? '${q.imdbId}:${q.season}:${q.episode}'
        : q.imdbId!;
    final uri = Uri.parse('$base/subtitles/$type/$idPart.json');
    return _parseStremioSubtitlesResponse(
      uri: uri,
      provider: SubtitleProviderId.customStremioAddon,
      targetLang: q.language,
    );
  }

  Future<List<SubtitleSearchResult>> _parseStremioSubtitlesResponse({
    required Uri uri,
    required SubtitleProviderId provider,
    required String targetLang,
  }) async {
    final body = await _getString(uri);
    final data = jsonDecode(body) as Map<String, dynamic>;
    final subs = data['subtitles'] as List? ?? const [];
    final results = <SubtitleSearchResult>[];

    final lang3 = _toIso6392(targetLang);
    for (final item in subs) {
      if (item is! Map<String, dynamic>) continue;
      final lang = (item['lang'] as String? ?? '').toLowerCase();
      final url = item['url'] as String? ?? '';
      if (url.isEmpty) continue;
      if (targetLang != 'all' &&
          lang != targetLang.toLowerCase() &&
          lang != lang3 &&
          !lang.startsWith(targetLang.toLowerCase())) {
        continue;
      }
      results.add(
        SubtitleSearchResult(
          id: '${provider.name}_${item['id'] ?? url.hashCode}',
          provider: provider,
          title: item['id']?.toString() ?? 'ترجمة $lang',
          releaseName: 'لغة: $lang • تنزيل SRT مباشر',
          languageCode: lang,
          format: 'srt',
          downloadUrl: url,
        ),
      );
    }
    return results;
  }

  Future<List<SubtitleSearchResult>> _searchOpenSubtitlesRest(
    SubtitleSearchQuery q,
    String apiKey,
  ) async {
    final params = <String, String>{
      'languages': q.language.toLowerCase(),
    };
    if (q.hasImdbId) {
      params['imdb_id'] = q.imdbId!.replaceAll('tt', '');
    } else if (q.query.trim().isNotEmpty) {
      params['query'] = q.query.trim();
    }
    if (q.movieHash != null && q.movieHash!.isNotEmpty) {
      params['moviehash'] = q.movieHash!;
    }
    if (q.year != null) params['year'] = '${q.year}';
    if (q.season != null) params['season_number'] = '${q.season}';
    if (q.episode != null) params['episode_number'] = '${q.episode}';

    final uri = Uri.https('api.opensubtitles.com', '/api/v1/subtitles', params);
    final body = await _getString(uri, headers: {
      'Api-Key': apiKey,
      'User-Agent': 'VelaPlayer v2.0',
    });
    final json = jsonDecode(body) as Map<String, dynamic>;
    final list = json['data'] as List? ?? const [];
    final results = <SubtitleSearchResult>[];

    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final attrs = raw['attributes'] as Map<String, dynamic>? ?? const {};
      final files = attrs['files'] as List? ?? const [];
      if (files.isEmpty) continue;
      final firstFile = files.first as Map<String, dynamic>;
      final fileId = firstFile['file_id']?.toString();
      if (fileId == null) continue;

      final feature =
          attrs['feature_details'] as Map<String, dynamic>? ?? const {};
      final uploader = attrs['uploader'] as Map<String, dynamic>? ?? const {};

      results.add(
        SubtitleSearchResult(
          id: 'os_rest_${raw['id']}',
          provider: SubtitleProviderId.openSubtitlesRest,
          title: feature['title'] as String? ??
              attrs['release'] as String? ??
              q.query,
          releaseName: attrs['release'] as String? ?? '',
          languageCode: attrs['language'] as String? ?? q.language,
          format: 'srt',
          downloadUrl: 'https://api.opensubtitles.com/api/v1/download',
          fileId: fileId,
          isHearingImpaired: attrs['hearing_impaired'] as bool? ?? false,
          downloads: (attrs['download_count'] as num?)?.toInt() ?? 0,
          rating: (attrs['ratings'] as num?)?.toDouble(),
          uploader: uploader['name'] as String?,
          hashMatched: attrs['moviehash_match'] as bool? ?? false,
        ),
      );
    }
    return results;
  }

  Future<List<SubtitleSearchResult>> _searchSubDl(
    SubtitleSearchQuery q,
    String apiKey,
  ) async {
    final params = <String, String>{
      'api_key': apiKey,
      'languages': q.language.toUpperCase(),
      'subs_per_page': '25',
    };
    if (q.hasImdbId) {
      params['imdb_id'] = q.imdbId!;
    } else if (q.tmdbId != null) {
      params['tmdb_id'] = '${q.tmdbId}';
    } else {
      params['film_name'] = q.query.trim();
    }
    if (q.year != null) params['year'] = '${q.year}';
    if (q.isSeries) {
      params['type'] = 'tv';
      params['season_number'] = '${q.season}';
      params['episode_number'] = '${q.episode}';
    }

    final uri = Uri.https('api.subdl.com', '/api/v1/subtitles', params);
    final body = await _getString(uri);
    final data = jsonDecode(body) as Map<String, dynamic>;
    final subs = data['subtitles'] as List? ?? const [];
    final results = <SubtitleSearchResult>[];

    for (final raw in subs) {
      if (raw is! Map<String, dynamic>) continue;
      final relUrl = raw['url'] as String? ?? '';
      if (relUrl.isEmpty) continue;
      final fullUrl =
          relUrl.startsWith('http') ? relUrl : 'https://dl.subdl.com$relUrl';
      results.add(
        SubtitleSearchResult(
          id: 'subdl_${raw['sd_id'] ?? relUrl.hashCode}',
          provider: SubtitleProviderId.subDl,
          title: raw['name'] as String? ?? q.query,
          releaseName: raw['release_name'] as String? ??
              (raw['name'] as String? ?? ''),
          languageCode: (raw['lang'] as String? ?? q.language).toLowerCase(),
          format: 'zip',
          downloadUrl: fullUrl,
          isHearingImpaired: raw['hi'] == true,
          uploader: raw['author'] as String?,
        ),
      );
    }
    return results;
  }

  Future<List<SubtitleSearchResult>> _searchSubSource(
    SubtitleSearchQuery q,
    String apiKey,
  ) async {
    final headers = {'X-API-Key': apiKey};
    final searchUri = Uri.https(
      'api.subsource.net',
      '/api/v1/movies/search',
      {
        if (q.hasImdbId) 'imdb': q.imdbId! else 'searchType': 'text',
        if (!q.hasImdbId) 'q': q.query.trim(),
      },
    );
    final movieBody = await _getString(searchUri, headers: headers);
    final movieJson = jsonDecode(movieBody);
    final dataList = (movieJson is Map && movieJson['data'] is List)
        ? movieJson['data'] as List
        : const [];
    if (dataList.isEmpty) return const [];

    final firstMovie = dataList.first as Map<String, dynamic>;
    final movieId = firstMovie['movieId'] ?? firstMovie['id'];
    if (movieId == null) return const [];

    final subsUri = Uri.https(
      'api.subsource.net',
      '/api/v1/subtitles',
      {
        'movieId': '$movieId',
        'language': q.language.toLowerCase(),
        if (q.season != null) 'season': '${q.season}',
        if (q.episode != null) 'episode': '${q.episode}',
      },
    );
    final subsBody = await _getString(subsUri, headers: headers);
    final subsJson = jsonDecode(subsBody);
    final subs = (subsJson is Map && subsJson['data'] is List)
        ? subsJson['data'] as List
        : const [];

    final results = <SubtitleSearchResult>[];
    for (final raw in subs) {
      if (raw is! Map<String, dynamic>) continue;
      final subId = raw['subtitleId'] ?? raw['id'];
      if (subId == null) continue;
      results.add(
        SubtitleSearchResult(
          id: 'subsource_$subId',
          provider: SubtitleProviderId.subSource,
          title: firstMovie['title'] as String? ?? q.query,
          releaseName: raw['releaseInfo']?.toString() ??
              raw['release']?.toString() ??
              '',
          languageCode: raw['language'] as String? ?? q.language,
          format: 'zip',
          downloadUrl:
              'https://api.subsource.net/api/v1/subtitles/$subId/download',
          isHearingImpaired: raw['hearingImpaired'] == true,
          downloads: (raw['downloads'] as num?)?.toInt() ?? 0,
          uploader: raw['author']?.toString(),
        ),
      );
    }
    return results;
  }

  Future<List<SubtitleSearchResult>> _searchGestdown(
    SubtitleSearchQuery q,
  ) async {
    final searchUri = Uri.parse(
      'https://api.gestdown.info/shows/search/${Uri.encodeComponent(q.query.trim())}',
    );
    final body = await _getString(searchUri);
    final decoded = jsonDecode(body);
    final shows = (decoded is Map && decoded['shows'] is List)
        ? decoded['shows'] as List
        : const [];
    if (shows.isEmpty) return const [];

    final show = shows.first as Map<String, dynamic>;
    final showId = show['id']?.toString();
    final showName = show['name']?.toString() ?? q.query;
    if (showId == null) return const [];

    final season = q.season ?? 1;
    final episode = q.episode ?? 1;
    final lang3 = _toIso6392(q.language);
    final subsUri = Uri.parse(
      'https://api.gestdown.info/subtitles/get/$showId/$season/$episode/$lang3',
    );
    final subsBody = await _getString(subsUri);
    final subsDecoded = jsonDecode(subsBody);
    final list = (subsDecoded is Map && subsDecoded['matchingSubtitles'] is List)
        ? subsDecoded['matchingSubtitles'] as List
        : const [];

    final results = <SubtitleSearchResult>[];
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final dl = raw['downloadUri']?.toString() ?? '';
      if (dl.isEmpty) continue;
      final fullUrl =
          dl.startsWith('http') ? dl : 'https://api.gestdown.info$dl';
      results.add(
        SubtitleSearchResult(
          id: 'gestdown_${raw['subtitleId'] ?? dl.hashCode}',
          provider: SubtitleProviderId.gestdownAddic7ed,
          title: '$showName S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}',
          releaseName: raw['version']?.toString() ?? 'Addic7ed',
          languageCode: q.language,
          format: 'srt',
          downloadUrl: fullUrl,
          isHearingImpaired: raw['hearingImpaired'] == true,
          downloads: (raw['downloadCount'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return results;
  }

  Future<List<SubtitleSearchResult>> _searchWyzie(
    SubtitleSearchQuery q,
    String apiKey,
  ) async {
    final params = <String, String>{
      'key': apiKey,
      'id': q.hasImdbId ? q.imdbId! : '${q.tmdbId}',
      'language': q.language,
      'source': 'all',
    };
    if (q.isSeries) {
      params['season'] = '${q.season}';
      params['episode'] = '${q.episode}';
    }
    final uri = Uri.https('sub.wyzie.io', '/search', params);
    final body = await _getString(uri);
    final decoded = jsonDecode(body);
    if (decoded is! List) return const [];

    final results = <SubtitleSearchResult>[];
    for (final raw in decoded) {
      if (raw is! Map<String, dynamic>) continue;
      final url = raw['url'] as String? ?? '';
      if (url.isEmpty) continue;
      results.add(
        SubtitleSearchResult(
          id: 'wyzie_${raw['id'] ?? url.hashCode}',
          provider: SubtitleProviderId.wyzieAggregator,
          title: raw['display'] as String? ?? q.query,
          releaseName: raw['release'] as String? ?? (raw['source']?.toString() ?? 'Wyzie'),
          languageCode: raw['language'] as String? ?? q.language,
          format: (raw['format'] as String? ?? 'srt').toLowerCase(),
          downloadUrl: url,
          isHearingImpaired: raw['isHearingImpaired'] == true,
        ),
      );
    }
    return results;
  }

  Future<List<SubtitleSearchResult>> _searchJimaku(
    SubtitleSearchQuery q,
    String apiKey,
  ) async {
    final headers = {'Authorization': apiKey};
    final params = <String, String>{
      if (q.anilistId != null) 'anilist_id': '${q.anilistId}' else 'query': q.query.trim(),
    };
    final entryUri = Uri.https('jimaku.cc', '/api/entries/search', params);
    final body = await _getString(entryUri, headers: headers);
    final entries = jsonDecode(body);
    if (entries is! List || entries.isEmpty) return const [];

    final firstEntry = entries.first as Map<String, dynamic>;
    final entryId = firstEntry['id'];
    final entryName = firstEntry['name']?.toString() ?? q.query;
    if (entryId == null) return const [];

    final filesParams = <String, String>{
      if (q.episode != null) 'episode': '${q.episode}',
    };
    final filesUri = Uri.https(
      'jimaku.cc',
      '/api/entries/$entryId/files',
      filesParams,
    );
    final filesBody = await _getString(filesUri, headers: headers);
    final files = jsonDecode(filesBody);
    if (files is! List) return const [];

    final results = <SubtitleSearchResult>[];
    for (final raw in files) {
      if (raw is! Map<String, dynamic>) continue;
      final url = raw['url'] as String? ?? '';
      final name = raw['name'] as String? ?? entryName;
      if (url.isEmpty) continue;
      final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'ass';
      results.add(
        SubtitleSearchResult(
          id: 'jimaku_${url.hashCode}',
          provider: SubtitleProviderId.jimaku,
          title: entryName,
          releaseName: name,
          languageCode: 'ja',
          format: ext,
          downloadUrl: url,
          headers: headers,
        ),
      );
    }
    return results;
  }

  Future<_ProviderSearchBundle> _runSafely(
    SubtitleProviderId id,
    Future<List<SubtitleSearchResult>> Function() fn,
  ) async {
    try {
      final results = await fn();
      return _ProviderSearchBundle(
        results: results,
        status: SubtitleProviderStatus(
          provider: id,
          success: true,
          count: results.length,
        ),
      );
    } catch (e) {
      return _ProviderSearchBundle(
        results: const [],
        status: SubtitleProviderStatus(
          provider: id,
          success: false,
          count: 0,
          message: e.toString(),
        ),
      );
    }
  }

  String _toIso6392(String code) {
    const map = {
      'ar': 'ara',
      'en': 'eng',
      'fr': 'fre',
      'es': 'spa',
      'de': 'ger',
      'it': 'ita',
      'ja': 'jpn',
      'ko': 'kor',
      'ru': 'rus',
      'tr': 'tur',
      'pt': 'por',
      'zh': 'chi',
      'fa': 'per',
      'ur': 'urd',
      'hi': 'hin',
      'nl': 'dut',
      'pl': 'pol',
      'sv': 'swe',
    };
    final short = code.toLowerCase().split('-').first;
    return map[short] ?? short;
  }

  Future<String> _getString(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    final bytes = await _getBytes(uri, headers: headers);
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<Uint8List> _getBytes(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    HttpClient? client;
    try {
      client = httpClientFactory?.call() ?? HttpClient();
      client.connectionTimeout = const Duration(seconds: 12);
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'VelaPlayer/2.0 (Subtitle Studio)');
      headers.forEach(req.headers.set);
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('HTTP ${res.statusCode}');
      }
      final chunks = BytesBuilder(copy: false);
      await for (final chunk in res) {
        chunks.add(chunk);
      }
      return chunks.takeBytes();
    } finally {
      client?.close();
    }
  }

  Future<String> _postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
  }) async {
    HttpClient? client;
    try {
      client = httpClientFactory?.call() ?? HttpClient();
      client.connectionTimeout = const Duration(seconds: 12);
      final req = await client.postUrl(uri);
      req.headers.set('Content-Type', 'application/json');
      req.headers.set('Accept', 'application/json');
      headers.forEach(req.headers.set);
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('HTTP ${res.statusCode}');
      }
      return text;
    } finally {
      client?.close();
    }
  }
}

class _ProviderSearchBundle {
  final List<SubtitleSearchResult> results;
  final SubtitleProviderStatus status;

  const _ProviderSearchBundle({
    required this.results,
    required this.status,
  });
}
