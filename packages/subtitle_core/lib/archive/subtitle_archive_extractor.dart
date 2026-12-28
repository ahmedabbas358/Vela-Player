import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../encoding/subtitle_encoding_decoder.dart';

/// Represents an extracted subtitle file from a ZIP or GZIP archive.
class ExtractedSubtitleFile {
  final String fileName;
  final String extension;
  final String content;
  final String encodingName;

  const ExtractedSubtitleFile({
    required this.fileName,
    required this.extension,
    required this.content,
    required this.encodingName,
  });
}

/// Zero-dependency pure-Dart ZIP (Stored + Deflate) & GZIP subtitle extractor.
/// Handles archives returned by SubDL, SubSource, OpenSubtitles, Podnapisi, YIFY, etc.
class SubtitleArchiveExtractor {
  static const List<String> subtitleExtensions = [
    'srt',
    'ass',
    'ssa',
    'vtt',
    'webvtt',
    'sub',
    'sbv',
    'ttml',
    'dfxp',
    'xml',
    'smi',
    'sami',
    'lrc',
    'mpl',
  ];

  /// Automatically detects ZIP / GZIP / raw subtitle text and extracts subtitle files.
  static List<ExtractedSubtitleFile> extractSubtitles(
    Uint8List bytes, {
    String fallbackFileName = 'subtitle.srt',
  }) {
    if (bytes.isEmpty) return const [];

    // 1. GZIP magic header (1F 8B)
    if (bytes.length >= 2 && bytes[0] == 0x1F && bytes[1] == 0x8B) {
      final inflated = Uint8List.fromList(GZipCodec().decode(bytes));
      final cleanName = fallbackFileName.toLowerCase().endsWith('.gz')
          ? fallbackFileName.substring(0, fallbackFileName.length - 3)
          : fallbackFileName;
      return [
        ExtractedSubtitleFile(
          fileName: cleanName,
          extension: _extensionOf(cleanName),
          content: SubtitleEncodingDecoder.decodeBytes(inflated),
          encodingName: SubtitleEncodingDecoder.detectEncodingName(inflated),
        ),
      ];
    }

    // 2. ZIP local file header magic (50 4B 03 04)
    if (bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        bytes[2] == 0x03 &&
        bytes[3] == 0x04) {
      final entries = _parseZipEntries(bytes);
      final extracted = <ExtractedSubtitleFile>[];
      for (final entry in entries) {
        final ext = _extensionOf(entry.fileName);
        if (!subtitleExtensions.contains(ext)) continue;
        extracted.add(
          ExtractedSubtitleFile(
            fileName: entry.fileName.split(RegExp(r'[/\\]')).last,
            extension: ext,
            content: SubtitleEncodingDecoder.decodeBytes(entry.bytes),
            encodingName:
                SubtitleEncodingDecoder.detectEncodingName(entry.bytes),
          ),
        );
      }
      // Prefer SRT/ASS/VTT over MicroDVD SUB.
      extracted.sort((a, b) {
        int rank(String ext) {
          switch (ext) {
            case 'srt':
              return 0;
            case 'ass':
              return 1;
            case 'vtt':
              return 2;
            case 'ssa':
              return 3;
            default:
              return 4;
          }
        }

        return rank(a.extension).compareTo(rank(b.extension));
      });
      return extracted;
    }

    // 3. Plain subtitle bytes
    return [
      ExtractedSubtitleFile(
        fileName: fallbackFileName,
        extension: _extensionOf(fallbackFileName),
        content: SubtitleEncodingDecoder.decodeBytes(bytes),
        encodingName: SubtitleEncodingDecoder.detectEncodingName(bytes),
      ),
    ];
  }

  static List<_ZipEntry> _parseZipEntries(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final entries = <_ZipEntry>[];

    // Prefer Central Directory parsing (reliable even when local header uses data descriptors!)
    final eocdOffset = _findEndOfCentralDirectory(bytes);
    if (eocdOffset != -1 && eocdOffset + 20 <= bytes.length) {
      final totalEntries = data.getUint16(eocdOffset + 10, Endian.little);
      int cdOffset = data.getUint32(eocdOffset + 16, Endian.little);

      for (int i = 0; i < totalEntries; i++) {
        if (cdOffset + 46 > bytes.length) break;
        final sig = data.getUint32(cdOffset, Endian.little);
        if (sig != 0x02014B50) break;

        final method = data.getUint16(cdOffset + 10, Endian.little);
        final compressedSize = data.getUint32(cdOffset + 20, Endian.little);
        final nameLen = data.getUint16(cdOffset + 28, Endian.little);
        final extraLen = data.getUint16(cdOffset + 30, Endian.little);
        final commentLen = data.getUint16(cdOffset + 32, Endian.little);
        final localHeaderOffset = data.getUint32(cdOffset + 42, Endian.little);

        final nameStart = cdOffset + 46;
        if (nameStart + nameLen > bytes.length) break;
        final fileName =
            utf8.decode(bytes.sublist(nameStart, nameStart + nameLen),
                allowMalformed: true);

        cdOffset = nameStart + nameLen + extraLen + commentLen;

        if (fileName.endsWith('/') || compressedSize == 0) continue;
        if (localHeaderOffset + 30 > bytes.length) continue;
        final localSig = data.getUint32(localHeaderOffset, Endian.little);
        if (localSig != 0x04034B50) continue;

        final localNameLen =
            data.getUint16(localHeaderOffset + 26, Endian.little);
        final localExtraLen =
            data.getUint16(localHeaderOffset + 28, Endian.little);
        final payloadStart = localHeaderOffset + 30 + localNameLen + localExtraLen;
        final payloadEnd = payloadStart + compressedSize;
        if (payloadEnd > bytes.length) continue;

        final compressedBytes = bytes.sublist(payloadStart, payloadEnd);
        final decoded = _inflateEntry(compressedBytes, method);
        if (decoded != null) {
          entries.add(_ZipEntry(fileName: fileName, bytes: decoded));
        }
      }

      if (entries.isNotEmpty) return entries;
    }

    // Fallback: sequential Local File Header walk.
    int offset = 0;
    while (offset + 30 <= bytes.length) {
      final sig = data.getUint32(offset, Endian.little);
      if (sig != 0x04034B50) break;

      final method = data.getUint16(offset + 8, Endian.little);
      final compressedSize = data.getUint32(offset + 18, Endian.little);
      final nameLen = data.getUint16(offset + 26, Endian.little);
      final extraLen = data.getUint16(offset + 28, Endian.little);

      final nameStart = offset + 30;
      if (nameStart + nameLen > bytes.length) break;
      final fileName = utf8.decode(
        bytes.sublist(nameStart, nameStart + nameLen),
        allowMalformed: true,
      );

      final payloadStart = nameStart + nameLen + extraLen;
      final payloadEnd = payloadStart + compressedSize;
      if (compressedSize == 0 || payloadEnd > bytes.length) break;

      if (!fileName.endsWith('/')) {
        final decoded = _inflateEntry(
          bytes.sublist(payloadStart, payloadEnd),
          method,
        );
        if (decoded != null) {
          entries.add(_ZipEntry(fileName: fileName, bytes: decoded));
        }
      }
      offset = payloadEnd;
    }

    return entries;
  }

  static Uint8List? _inflateEntry(Uint8List compressed, int method) {
    try {
      if (method == 0) {
        return compressed;
      }
      if (method == 8) {
        // ZIP uses raw deflate (no zlib wrapper header -> raw: true).
        final decoder = ZLibDecoder(raw: true);
        return Uint8List.fromList(decoder.convert(compressed));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static int _findEndOfCentralDirectory(Uint8List bytes) {
    final minOffset = bytes.length > 65557 ? bytes.length - 65557 : 0;
    for (int i = bytes.length - 22; i >= minOffset; i--) {
      if (bytes[i] == 0x50 &&
          bytes[i + 1] == 0x4B &&
          bytes[i + 2] == 0x05 &&
          bytes[i + 3] == 0x06) {
        return i;
      }
    }
    return -1;
  }

  static String _extensionOf(String name) {
    final idx = name.lastIndexOf('.');
    if (idx == -1 || idx == name.length - 1) return '';
    return name.substring(idx + 1).toLowerCase();
  }
}

class _ZipEntry {
  final String fileName;
  final Uint8List bytes;

  const _ZipEntry({required this.fileName, required this.bytes});
}
