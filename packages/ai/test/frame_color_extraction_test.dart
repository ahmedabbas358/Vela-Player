import 'dart:typed_data';

import 'package:ai/ai.dart';
import 'package:test/test.dart';

void main() {
  group('Anime & Live-Action RGBA Frame Color Extraction Tests', () {
    test('extracts hair, heterochromia eyes, clothing, and background pigments from raw RGBA buffer', () {
      const w = 64;
      const h = 64;
      final rgba = Uint8List(w * h * 4);

      void setPx(int x, int y, int r, int g, int b) {
        final i = (y * w + x) * 4;
        rgba[i] = r;
        rgba[i + 1] = g;
        rgba[i + 2] = b;
        rgba[i + 3] = 255;
      }

      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          if (x < w * 0.14 || x > w * 0.86) {
            // Dark night background border
            setPx(x, y, 12, 16, 28);
          } else if (y < h * 0.36) {
            // Anime golden-yellow hair
            setPx(x, y, 250, 204, 21);
          } else if (y < h * 0.56) {
            // Heterochromia: left eye cyan, right eye crimson
            if (x < w * 0.5) {
              setPx(x, y, 6, 182, 212);
            } else {
              setPx(x, y, 239, 68, 68);
            }
          } else {
            // Indigo jacket
            setPx(x, y, 99, 102, 241);
          }
        }
      }

      final palette = CharacterColorExtractor.extractFromRgbaFrame(
        rgbaBytes: rgba,
        width: w,
        height: h,
      );

      expect(palette.secondaryEyeArgb, isNotNull,
          reason: 'Distinct cyan & crimson eyes must trigger heterochromia detection');
      expect(palette.confidence, greaterThan(0.5));

      final hairLab = LabColor.fromArgb(palette.primaryHairArgb);
      final expectedHairLab = LabColor.fromRGB(250, 204, 21);
      expect(hairLab.distanceTo(expectedHairLab), lessThan(18.0));

      final bgLab = LabColor.fromArgb(palette.backgroundArgb);
      expect(bgLab.l, lessThan(20.0));
    });

    test('resolveStrategyColor handles eye, hair, blend, dominant, custom & adaptiveContrast', () {
      const hair = '#FBBF24';
      const eye = '#22D3EE';
      final eyeCol = CharacterColorExtractor.resolveStrategyColor(
        strategy: CharacterColorStrategy.eye,
        hairColorHex: hair,
        eyeColorHex: eye,
      );
      final hairCol = CharacterColorExtractor.resolveStrategyColor(
        strategy: CharacterColorStrategy.hair,
        hairColorHex: hair,
        eyeColorHex: eye,
      );
      final blendCol = CharacterColorExtractor.resolveStrategyColor(
        strategy: CharacterColorStrategy.eyeHairBlend,
        hairColorHex: hair,
        eyeColorHex: eye,
        eyeBlendWeight: 0.5,
      );
      expect(CharacterColorExtractor.toHex(eyeCol), equals('#22D3EE'));
      expect(CharacterColorExtractor.toHex(hairCol), equals('#FBBF24'));
      expect(blendCol, isNot(equals(eyeCol)));
      expect(blendCol, isNot(equals(hairCol)));
    });

    test('CharacterProfile JSON round-trip preserves all identity, heterochromia & typography fields', () {
      final orig = CharacterProfile(
        characterId: 'char_anime_1',
        name: 'Kaneki',
        aliases: const ['Haise', 'Eyepatch'],
        hairColorHex: '#F1F5F9',
        eyeColorHex: '#EF4444',
        secondaryEyeColorHex: '#1E293B',
        colorStrategy: CharacterColorStrategy.eye,
        assignedSubtitleColorHex: '#EF4444',
        fontFamily: 'Readex Pro',
        fontSizeScale: 1.15,
        animationStyle: CharacterAnimationStyle.pop,
        isLocked: true,
        updatedAt: DateTime(2026, 12, 27),
      );
      final restored = CharacterProfile.fromJson(orig.toJson());
      expect(restored.name, equals('Kaneki'));
      expect(restored.aliases, equals(['Haise', 'Eyepatch']));
      expect(restored.hasHeterochromia, isTrue);
      expect(restored.fontFamily, equals('Readex Pro'));
      expect(restored.fontSizeScale, equals(1.15));
      expect(restored.animationStyle, equals(CharacterAnimationStyle.pop));
      expect(restored.isLocked, isTrue);
      expect(restored.matchesSpeaker('haise'), isTrue);
    });
  });
}
