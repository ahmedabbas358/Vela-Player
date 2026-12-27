/// Extracts clean movie/show title, year, season, episode, and release tags
/// from noisy media filenames like `Attack.on.Titan.S04E01.1080p.WEB-DL.x265.mkv`.
class ParsedMediaFilename {
  final String cleanTitle;
  final int? year;
  final int? season;
  final int? episode;
  final String? resolution;
  final String? sourceTag;
  final bool isSeries;

  const ParsedMediaFilename({
    required this.cleanTitle,
    this.year,
    this.season,
    this.episode,
    this.resolution,
    this.sourceTag,
    this.isSeries = false,
  });

  /// Constructs a clean human-readable search query.
  String get searchQuery {
    final parts = <String>[cleanTitle];
    if (!isSeries && year != null) parts.add('$year');
    return parts.join(' ').trim();
  }
}

class MediaFilenameParser {
  static final RegExp _extRegex =
      RegExp(r'\.(mkv|mp4|avi|mov|webm|flv|ts|m4v|wmv|mpg|mpeg|3gp)$', caseSensitive: false);
  static final RegExp _seRegex = RegExp(
    r'(?:^|[\s._\-\[\(])S(\d{1,2})[\s._\-]?E(\d{1,3})(?:$|[\s._\-\]\)])',
    caseSensitive: false,
  );
  static final RegExp _xEpRegex = RegExp(
    r'(?:^|[\s._\-])(\d{1,2})x(\d{1,3})(?:$|[\s._\-])',
    caseSensitive: false,
  );
  static final RegExp _animeEpRegex = RegExp(
    r'[\s._\-]+(\d{2,3})(?:v\d)?(?:[\s._\-\[\(]|$)',
  );
  static final RegExp _yearRegex = RegExp(r'(?:^|[\s._\-\(\[])((?:19|20)\d{2})(?:$|[\s._\-\)\]])');
  static final RegExp _resRegex = RegExp(r'\b(2160p|4K|1080p|720p|480p|360p)\b', caseSensitive: false);
  static final RegExp _srcRegex = RegExp(
    r'\b(BluRay|BDRip|BRRip|WEB-DL|WEBRip|HDTV|DVDRip|REMUX|AMZN|NF|DSNP|CR)\b',
    caseSensitive: false,
  );
  static final RegExp _noiseRegex = RegExp(
    r'\b(2160p|4k|1080p|720p|480p|360p|bluray|bdrip|brrip|web-dl|webrip|hdtv|dvdrip|remux|hdr10\+?|hdr|dv|dolby|atmos|dts(?:-hd)?|truehd|aac|ac3|eac3|x264|x265|h\.?264|h\.?265|hevc|av1|10bit|hi10p|8bit|multi|dual|sub|subs|dub|proper|repack|extended|unrated|directors\.cut|yify|yts|rarbg|amzn|nf|dsnp|hmax|subbed|dubbed)\b.*$',
    caseSensitive: false,
  );

  static ParsedMediaFilename parse(String rawFileName) {
    // Strip path if present
    var name = rawFileName.split(RegExp(r'[/\\]')).last;
    name = name.replaceAll(_extRegex, '');

    // Strip leading fansub brackets like `[SubsPlease]`
    name = name.replaceAll(RegExp(r'^\s*\[[^\]]+\]\s*'), '');

    final resolution = _resRegex.firstMatch(name)?.group(1);
    final sourceTag = _srcRegex.firstMatch(name)?.group(1);

    int? season;
    int? episode;
    bool isSeries = false;
    int cutIndex = name.length;

    final seMatch = _seRegex.firstMatch(name);
    if (seMatch != null) {
      season = int.tryParse(seMatch.group(1)!);
      episode = int.tryParse(seMatch.group(2)!);
      isSeries = true;
      cutIndex = seMatch.start;
    } else {
      final xMatch = _xEpRegex.firstMatch(name);
      if (xMatch != null) {
        season = int.tryParse(xMatch.group(1)!);
        episode = int.tryParse(xMatch.group(2)!);
        isSeries = true;
        cutIndex = xMatch.start;
      } else {
        // Check anime episode pattern (e.g. `Naruto - 045 [1080p]`)
        final animeMatch = _animeEpRegex.firstMatch(name);
        if (animeMatch != null) {
          final numVal = int.tryParse(animeMatch.group(1)!);
          if (numVal != null && (numVal < 1900 || numVal > 2100)) {
            season = 1;
            episode = numVal;
            isSeries = true;
            cutIndex = animeMatch.start;
          }
        }
      }
    }

    int? year;
    final yearMatch = _yearRegex.firstMatch(name);
    if (yearMatch != null) {
      year = int.tryParse(yearMatch.group(1)!);
      if (yearMatch.start < cutIndex && yearMatch.start > 0) {
        cutIndex = yearMatch.start;
      }
    }

    var titlePart = name.substring(0, cutIndex);
    titlePart = titlePart.replaceAll(_noiseRegex, '');
    titlePart = titlePart
        .replaceAll(RegExp(r'[\._]+'), ' ')
        .replaceAll(RegExp(r'\[[^\]]*\]|\([^\)]*\)'), ' ')
        .replaceAll(RegExp(r'[\-]+$'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();

    if (titlePart.isEmpty) {
      titlePart = name.replaceAll(RegExp(r'[\._]+'), ' ').trim();
    }

    return ParsedMediaFilename(
      cleanTitle: titlePart,
      year: year,
      season: season,
      episode: episode,
      resolution: resolution,
      sourceTag: sourceTag,
      isSeries: isSeries,
    );
  }
}
