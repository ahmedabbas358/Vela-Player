import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai/ai.dart';
import 'package:test/test.dart';

void main() {
  group('VelaColorNet Trained ML Model & Numerical Parity', () {
    test('embedded trainedDefault matches Python trainer parity vectors within 1e-4', () {
      final net = VelaColorNet.trainedDefault();
      final parityFile = File('../../ml/dataset/parity_vectors.json');
      expect(parityFile.existsSync(), isTrue,
          reason: 'parity_vectors.json must be exported by ml/train_subtitle_color_model.py');

      final vectors = jsonDecode(parityFile.readAsStringSync()) as List<dynamic>;
      expect(vectors.length, greaterThanOrEqualTo(3));

      for (final item in vectors) {
        final map = item as Map<String, dynamic>;
        final input = (map['input'] as List).map((e) => (e as num).toDouble()).toList();
        final expectedColor =
            (map['color_out'] as List).map((e) => (e as num).toDouble()).toList();
        final expectedStrat =
            (map['strategy_logits'] as List).map((e) => (e as num).toDouble()).toList();

        final out = net.forwardRaw(input);
        for (int i = 0; i < 10; i++) {
          expect(
            (out.colorOutput[i] - expectedColor[i]).abs(),
            lessThan(1e-4),
            reason: 'Color output[$i] diverged between Python and Dart',
          );
        }
        for (int i = 0; i < 4; i++) {
          expect(
            (out.strategyLogits[i] - expectedStrat[i]).abs(),
            lessThan(1e-4),
            reason: 'Strategy logit[$i] diverged between Python and Dart',
          );
        }
      }
    });

    test('JSON asset model matches embedded default weights identically', () {
      final jsonFile = File('../../assets/ml/vela_character_color_model.json');
      expect(jsonFile.existsSync(), isTrue);
      final fromJson = VelaColorNet.fromJsonString(jsonFile.readAsStringSync());
      final embedded = VelaColorNet.trainedDefault();

      expect(fromJson.coloredCorpusCount, greaterThan(500));
      expect(fromJson.trainingSampleCount, greaterThan(10000));

      const sample = VelaColorNetInput(
        hairArgb: 0xFFFACC15,
        eyeArgb: 0xFF22D3EE,
        sceneBgArgb: 0xFF0A0D16,
      );
      final p1 = fromJson.predict(sample);
      final p2 = embedded.predict(sample);
      expect(p1.primaryArgb, equals(p2.primaryArgb));
      expect(p1.outlineArgb, equals(p2.outlineArgb));
    });

    test('runs fast (< 5ms/call) and yields distinct readable hues across character archetypes', () {
      final net = VelaColorNet.trainedDefault();
      final archetypes = <String, (int, int)>{
        'blonde': (0xFFFACC15, 0xFF38BDF8),
        'crimson': (0xFFDC2626, 0xFF2DD4BF),
        'emerald': (0xFF22C55E, 0xFF1F2937),
        'pink': (0xFFF472B6, 0xFF10B981),
        'violet': (0xFF9333EA, 0xFFF59E0B),
        'blue': (0xFF38BDF8, 0xFFEF4444),
      };

      final sw = Stopwatch()..start();
      final predictedPrimaries = <int>{};
      for (final entry in archetypes.entries) {
        final pred = net.predict(
          VelaColorNetInput(
            hairArgb: entry.value.$1,
            eyeArgb: entry.value.$2,
            modeHairWeight: 1.0,
            fidelity: 0.90,
          ),
          enforceStrictExactSource: true,
        );
        expect(pred.contrastRatio, greaterThanOrEqualTo(4.5),
            reason: 'Archetype ${entry.key} must maintain WCAG AA contrast >= 4.5');
        predictedPrimaries.add(pred.primaryArgb);
      }
      sw.stop();

      expect(predictedPrimaries.length, equals(archetypes.length));
      expect(sw.elapsedMilliseconds / archetypes.length, lessThan(5.0));
    });
  });

  group('RealtimeSpeakerVisionAnalyzer & Active-Speaker Engine', () {
    RgbaFrame buildTwoCharacterFrame({
      required bool mouthOpenOnRight,
      int leftHair = 0xFFFACC15,
      int leftEye = 0xFF38BDF8,
      int rightHair = 0xFF22C55E,
      int rightEye = 0xFFEF4444,
    }) {
      const w = 160;
      const h = 90;
      final rgba = Uint8List(w * h * 4);

      void fillRect(int x0, int y0, int x1, int y1, int argb) {
        final r = (argb >> 16) & 0xFF;
        final g = (argb >> 8) & 0xFF;
        final b = argb & 0xFF;
        for (int y = y0.clamp(0, h); y < y1.clamp(0, h); y++) {
          for (int x = x0.clamp(0, w); x < x1.clamp(0, w); x++) {
            final i = (y * w + x) * 4;
            rgba[i] = r;
            rgba[i + 1] = g;
            rgba[i + 2] = b;
            rgba[i + 3] = 255;
          }
        }
      }

      // Dark night backdrop
      fillRect(0, 0, w, h, 0xFF0E1420);

      void drawChar(int cx, int hair, int eye, bool mouthOpen) {
        // Hair crown & side locks
        fillRect(cx - 18, 8, cx + 18, 28, hair);
        fillRect(cx - 20, 22, cx - 12, 48, hair);
        fillRect(cx + 12, 22, cx + 20, 48, hair);
        // Anime warm peach skin face
        fillRect(cx - 13, 22, cx + 13, 52, 0xFFF5CBA7);
        // Eyes (left & right iris)
        fillRect(cx - 9, 30, cx - 3, 37, eye);
        fillRect(cx + 3, 30, cx + 9, 37, eye);
        // Mouth (animated on speaker!)
        if (mouthOpen) {
          fillRect(cx - 6, 42, cx + 6, 49, 0xFF7F1D1D);
        } else {
          fillRect(cx - 4, 44, cx + 4, 45, 0xFFC08060);
        }
      }

      drawChar(40, leftHair, leftEye, false);
      drawChar(120, rightHair, rightEye, mouthOpenOnRight);

      return RgbaFrame(rgbaBytes: rgba, width: w, height: h);
    }

    test('subsampleBgra handles padded stride > width*4 and swaps B<->R correctly', () {
      const w = 10;
      const h = 6;
      const stride = (w * 4) + 16; // 16 padding bytes per row
      final bgra = Uint8List(stride * h);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final i = y * stride + x * 4;
          bgra[i] = 200;     // B
          bgra[i + 1] = 100; // G
          bgra[i + 2] = 40;  // R
          bgra[i + 3] = 255; // A
        }
      }

      final rgba = RealtimeSpeakerVisionAnalyzer.subsampleBgra(
        bgraBytes: bgra,
        srcWidth: w,
        srcHeight: h,
        targetWidth: w,
        targetHeight: h,
      );
      expect(rgba.isValid, isTrue);
      expect(rgba.rgbaBytes[0], equals(40));  // R
      expect(rgba.rgbaBytes[1], equals(100)); // G
      expect(rgba.rgbaBytes[2], equals(200)); // B
    });

    test('selects actively speaking character on right side via mouth motion energy', () {
      final f1 = buildTwoCharacterFrame(mouthOpenOnRight: false);
      final f2 = buildTwoCharacterFrame(mouthOpenOnRight: true);

      final res1 = RealtimeSpeakerVisionAnalyzer.analyzeFrame(frame: f1);
      final res2 = RealtimeSpeakerVisionAnalyzer.analyzeFrame(
        frame: f2,
        previousFrame: f1,
        previousLumaGrid: res1.frameLumaGrid,
        previousSpeakerBox: res1.activeFaceBox,
      );

      expect(res2.candidateCount, greaterThanOrEqualTo(2));
      // Right character's face center should be > 0.55
      final centerX = (res2.activeFaceBox.left + res2.activeFaceBox.right) * 0.5;
      expect(centerX, greaterThan(0.55),
          reason: 'Character on right with mouth motion must win active-speaker selection');

      // Extracted hair should be close to green (0xFF22C55E), NOT left character yellow!
      final hairLab = LabColor.fromArgb(res2.primaryHairArgb);
      final greenLab = LabColor.fromArgb(0xFF22C55E);
      final yellowLab = LabColor.fromArgb(0xFFFACC15);
      expect(hairLab.distanceTo(greenLab), lessThan(hairLab.distanceTo(yellowLab)));
    });

    test('handles jet-black hair + vivid emerald eyes accurately without discarding dark hair', () {
      final frame = buildTwoCharacterFrame(
        mouthOpenOnRight: true,
        leftHair: 0xFF141418,
        leftEye: 0xFF10B981,
        rightHair: 0xFF141418,
        rightEye: 0xFF10B981,
      );
      final res = RealtimeSpeakerVisionAnalyzer.analyzeFrame(frame: frame);
      expect(res.darkHairRatio, greaterThan(0.5));

      final engine = RealtimeCharacterColorEngine();
      final out = engine.processRgbaFrame(
        frame: frame,
        config: const RealtimeColoringConfig(
          enabled: true,
          mode: RealtimeColorMode.autoMl,
        ),
      );
      expect(out.contrastRatio, greaterThanOrEqualTo(4.5));
      expect(out.discoveredProfile, isNotNull);
    });

    test('RealtimeCharacterColorEngine resets smoothing immediately on scene cut & discovers distinct characters', () {
      final engine = RealtimeCharacterColorEngine();
      const cfg = RealtimeColoringConfig(
        enabled: true,
        mode: RealtimeColorMode.exactHair,
        smoothingStrength: 0.80,
      );

      final sceneA = buildTwoCharacterFrame(
        mouthOpenOnRight: false,
        leftHair: 0xFFFACC15, // bright yellow
        rightHair: 0xFFFACC15,
      );
      final rA = engine.processRgbaFrame(frame: sceneA, config: cfg);

      // Completely different brightly lit crimson scene (triggers scene cut)
      const w = 160;
      const h = 90;
      final rgbaB = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final i = (y * w + x) * 4;
          int c = 0xFFE2E8F0;
          if (x >= 55 && x <= 105 && y >= 10 && y <= 55) {
            c = y < 28 ? 0xFFDC2626 : 0xFFF5CBA7; // crimson hair
          }
          rgbaB[i] = (c >> 16) & 0xFF;
          rgbaB[i + 1] = (c >> 8) & 0xFF;
          rgbaB[i + 2] = c & 0xFF;
          rgbaB[i + 3] = 255;
        }
      }
      final rB = engine.processRgbaFrame(
        frame: RgbaFrame(rgbaBytes: rgbaB, width: w, height: h),
        config: cfg,
      );

      expect(rB.isSceneCut, isTrue);
      final d = LabColor.fromArgb(rA.primaryArgb).distanceTo(LabColor.fromArgb(rB.primaryArgb));
      expect(d, greaterThan(15.0));
    });

    test('subsampleBgra defaults to 240x135, subsampleRgba preserves pixels, and computeMeanLuma detects black frames', () {
      const srcW = 320;
      const srcH = 180;
      final bgra = Uint8List(srcW * srcH * 4);
      final rgba = Uint8List(srcW * srcH * 4);
      for (int i = 0; i < srcW * srcH * 4; i += 4) {
        // B=200, G=120, R=40
        bgra[i] = 200;
        bgra[i + 1] = 120;
        bgra[i + 2] = 40;
        bgra[i + 3] = 255;

        rgba[i] = 40;
        rgba[i + 1] = 120;
        rgba[i + 2] = 200;
        rgba[i + 3] = 255;
      }

      final defaultBgra = RealtimeSpeakerVisionAnalyzer.subsampleBgra(
        bgraBytes: bgra,
        srcWidth: srcW,
        srcHeight: srcH,
      );
      expect(defaultBgra.width, equals(240));
      expect(defaultBgra.height, equals(135));
      expect(defaultBgra.rgbaBytes[0], equals(40));
      expect(defaultBgra.rgbaBytes[1], equals(120));
      expect(defaultBgra.rgbaBytes[2], equals(200));

      final compactRgba = RealtimeSpeakerVisionAnalyzer.subsampleRgba(
        rgbaBytes: rgba,
        srcWidth: srcW,
        srcHeight: srcH,
        targetWidth: 240,
        targetHeight: 135,
      );
      expect(compactRgba.width, equals(240));
      expect(compactRgba.height, equals(135));
      expect(compactRgba.rgbaBytes[0], equals(40));
      expect(compactRgba.rgbaBytes[1], equals(120));
      expect(compactRgba.rgbaBytes[2], equals(200));
      expect(RealtimeSpeakerVisionAnalyzer.computeMeanLuma(compactRgba), greaterThan(20.0));

      final black = RgbaFrame(rgbaBytes: Uint8List(240 * 135 * 4), width: 240, height: 135);
      expect(RealtimeSpeakerVisionAnalyzer.computeMeanLuma(black), lessThanOrEqualTo(2.5));
    });

    test('VelaColorNet maintains hue fidelity and WCAG AA contrast across all coloring modes', () {
      final engine = RealtimeCharacterColorEngine();
      final frame = buildTwoCharacterFrame(
        mouthOpenOnRight: true,
        rightHair: 0xFFEC4899, // vivid pink hair
        rightEye: 0xFF06B6D4,  // vivid cyan eye
      );

      final modes = [
        RealtimeColorMode.exactHair,
        RealtimeColorMode.exactEye,
        RealtimeColorMode.autoMl,
        RealtimeColorMode.fansubDual,
      ];

      final results = <RealtimeColorMode, RealtimeColoringResult>{};
      for (final mode in modes) {
        engine.resetSession();
        final res = engine.processRgbaFrame(
          frame: frame,
          config: RealtimeColoringConfig(
            enabled: true,
            mode: mode,
            colorFidelity: 0.92,
          ),
        );
        expect(res.contrastRatio, greaterThanOrEqualTo(4.5),
            reason: 'Mode $mode must preserve WCAG AA contrast >= 4.5');
        results[mode] = res;
      }

      // exactHair vs exactEye should stay clearly separated in Lab space
      final hairLab = LabColor.fromArgb(results[RealtimeColorMode.exactHair]!.primaryArgb);
      final eyeLab = LabColor.fromArgb(results[RealtimeColorMode.exactEye]!.primaryArgb);
      expect(hairLab.distanceTo(eyeLab), greaterThan(25.0));
    });

    test('mediaKey scopes auto speaker cluster IDs per video while preserving null/empty compatibility', () {
      final frame = buildTwoCharacterFrame(
        mouthOpenOnRight: true,
        rightHair: 0xFF38BDF8,
        rightEye: 0xFFF472B6,
      );
      const cfg = RealtimeColoringConfig(
        enabled: true,
        mode: RealtimeColorMode.autoMl,
      );

      final engineA = RealtimeCharacterColorEngine();
      final rA = engineA.processRgbaFrame(
        frame: frame,
        config: cfg,
        mediaKey: '/movies/show_ep1.mkv',
      );
      final engineB = RealtimeCharacterColorEngine();
      final rB = engineB.processRgbaFrame(
        frame: frame,
        config: cfg,
        mediaKey: '/movies/show_ep2.mkv',
      );
      final engineNull = RealtimeCharacterColorEngine();
      final rNull = engineNull.processRgbaFrame(
        frame: frame,
        config: cfg,
      );

      expect(rA.discoveredProfile, isNotNull);
      expect(rB.discoveredProfile, isNotNull);
      expect(rNull.discoveredProfile, isNotNull);
      expect(rA.discoveredProfile!.characterId, startsWith('auto_spk_'));
      expect(rB.discoveredProfile!.characterId, startsWith('auto_spk_'));
      expect(rA.discoveredProfile!.characterId, isNot(equals(rB.discoveredProfile!.characterId)));
      expect(rNull.discoveredProfile!.characterId, equals('auto_spk_1'));
    });
  });
}

