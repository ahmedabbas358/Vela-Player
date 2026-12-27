import 'dart:io';
import 'dart:typed_data';

/// Computes the exact 64-bit OpenSubtitles movie hash (file size + sum of first & last 64KB as uint64 LE).
/// Matches the official OpenSubtitles spec for frame-accurate subtitle discovery.
class OpenSubtitlesHash {
  static const int _chunkSize = 65536; // 64 KB
  static final BigInt _mask64 = (BigInt.one << 64) - BigInt.one;

  static Future<String?> computeForFile(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length < _chunkSize * 2) return null;

      final raf = await file.open();
      try {
        final head = await raf.read(_chunkSize);
        await raf.setPosition(length - _chunkSize);
        final tail = await raf.read(_chunkSize);
        return computeFromChunks(
          fileSize: length,
          head64k: head,
          tail64k: tail,
        );
      } finally {
        await raf.close();
      }
    } catch (_) {
      return null;
    }
  }

  static String computeFromChunks({
    required int fileSize,
    required Uint8List head64k,
    required Uint8List tail64k,
  }) {
    var hash = BigInt.from(fileSize);

    hash = (hash + _sumUint64Le(head64k)) & _mask64;
    hash = (hash + _sumUint64Le(tail64k)) & _mask64;

    return hash.toRadixString(16).padLeft(16, '0');
  }

  static BigInt _sumUint64Le(Uint8List bytes) {
    final limit = bytes.length - (bytes.length % 8);
    var sum = BigInt.zero;
    for (int i = 0; i < limit; i += 8) {
      // Combine 8 bytes in little-endian order using BigInt for zero overflow loss.
      var word = BigInt.zero;
      for (int b = 7; b >= 0; b--) {
        word = (word << 8) | BigInt.from(bytes[i + b]);
      }
      sum = (sum + word) & _mask64;
    }
    return sum;
  }
}
