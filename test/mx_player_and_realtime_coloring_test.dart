import 'dart:typed_data';

import 'package:ai/ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subtitle_core/subtitle_core.dart';
import 'package:vela_player/core/ai/realtime_coloring_provider.dart';
import 'package:vela_player/core/backup/backup_service.dart';
import 'package:vela_player/core/library/library_repository.dart';
import 'package:vela_player/core/library/local_media_scanner.dart';
import 'package:vela_player/core/library/playlist_repository.dart';
import 'package:vela_player/core/preferences/app_preferences.dart';
import 'package:vela_player/core/subtitles/subtitle_providers.dart';
import 'package:vela_player/features/library/domain/models/media_item.dart';
import 'package:vela_player/features/library/presentation/screens/mx_folders_screen.dart';
import 'package:vela_player/features/player/presentation/widgets/realtime_ai_coloring_sheet.dart';
import 'package:vela_player/features/settings/presentation/settings_screen.dart';
import 'package:vela_player/features/subtitles/presentation/subtitle_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> freshPrefs() async {
    SharedPreferences.setMockInitialValues({});
    return SharedPreferences.getInstance();
  }

  test('AppPreferences persists RealtimeColoringConfig and MX Player settings cleanly', () async {
    final sp = await freshPrefs();
    final prefs = AppPreferences(sp);

    // Defaults to auto-enabled real-time coloring with zero manual setup
    final defCfg = prefs.loadRealtimeColoringConfig();
    expect(defCfg.enabled, isTrue);
    expect(defCfg.mode, equals(RealtimeColorMode.autoMl));

    await prefs.saveRealtimeColoringConfig(
      const RealtimeColoringConfig(
        enabled: true,
        mode: RealtimeColorMode.exactEye,
        colorFidelity: 0.94,
        vibrancy: 0.80,
        sampleIntervalMs: 250,
      ),
    );
    final reloaded = prefs.loadRealtimeColoringConfig();
    expect(reloaded.mode, equals(RealtimeColorMode.exactEye));
    expect(reloaded.colorFidelity, equals(0.94));
    expect(reloaded.sampleIntervalMs, equals(250));

    await prefs.setThemeVariant('amoled');
    await prefs.setMxViewMode('allFiles');
    await prefs.setMxLayoutMode('grid');
    await prefs.setDoubleTapSeekSeconds(15);

    expect(prefs.themeVariant, equals('amoled'));
    expect(prefs.mxViewMode, equals('allFiles'));
    expect(prefs.mxLayoutMode, equals('grid'));
    expect(prefs.doubleTapSeekSeconds, equals(15));
  });

  testWidgets('MxFoldersScreen renders MX Player folders UI, Resume FAB, and Live AI strip', (tester) async {
    final sp = await freshPrefs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MxFoldersScreen(),
          ),
        ),
      ),
    );
    // Use bounded pumps because LocalMediaScannerNotifier runs real async dart:io
    // folder checks which keep the indeterminate refresh indicator animating in FakeAsync.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Vela Player'), findsOneWidget);
    expect(find.text('المجلدات'), findsOneWidget);
    expect(find.text('متابعة المشاهدة'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.textContaining('VelaColorNet'), findsOneWidget);
  });

  testWidgets('RealtimeAiColoringControls displays zero-upload toggle, mode chips, and model stats', (tester) async {
    final sp = await freshPrefs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
        child: const MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: RealtimeAiColoringControls(scrollable: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تلوين لحظي تلقائي حسب الشخصية المتحدثة'), findsOneWidget);
    expect(find.text('لون الشعر بالضبط'), findsOneWidget);
    expect(find.text('لون العين بالضبط'), findsOneWidget);

    await tester.tap(find.text('لون العين بالضبط'));
    await tester.pumpAndSettle();
    expect(AppPreferences(sp).loadRealtimeColoringConfig().mode,
        equals(RealtimeColorMode.exactEye));
  });

  testWidgets('SettingsScreen displays all 6 MX Player categorized sections', (tester) async {
    final sp = await freshPrefs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1. القائمة والمجلدات (List)'), findsOneWidget);
    expect(find.text('2. المشغّل والتحكم والإيماءات (Player)'), findsOneWidget);
    expect(find.text('3. وحدة فك التشفير (Decoder)'), findsOneWidget);
    expect(find.text('4. الصوت (Audio)'), findsOneWidget);
    expect(find.text('5. الترجمة والتلوين اللحظي الذكي (Subtitle & AI)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('6. عام والمظهر (General)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('6. عام والمظهر (General)'), findsOneWidget);
  });

  testWidgets('SubtitleOverlay automatically applies live ML prediction without manual image upload', (tester) async {
    final sp = await freshPrefs();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
    );
    addTearDown(container.dispose);

    container.read(subtitleWorkspaceProvider.notifier).loadContent('''1
00:00:00,000 --> 00:00:10,000
مرحباً بالعالم!
''');
    container
        .read(subtitleWorkspaceProvider.notifier)
        .updatePosition(const Duration(seconds: 2));

    // Push a synthetic live emerald-hair character frame directly through realtimeColoringProvider
    final w = 160;
    final h = 90;
    final bgra = List<int>.filled(w * h * 4, 0);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        int r = 12, g = 18, b = 30;
        if (x >= 55 && x <= 105 && y >= 8 && y <= 55) {
          if (y < 26) {
            r = 34; g = 197; b = 94; // Emerald hair
          } else {
            r = 245; g = 203; b = 167; // Skin
          }
        }
        bgra[i] = b;
        bgra[i + 1] = g;
        bgra[i + 2] = r;
        bgra[i + 3] = 255;
      }
    }

    await container.read(realtimeColoringProvider.notifier).processRawBgraFrame(
          bgraBytes: Uint8List.fromList(bgra),
          width: w,
          height: h,
        );

    final rtState = container.read(realtimeColoringProvider);
    expect(rtState.hasLivePrediction, isTrue);
    expect(rtState.framesAnalyzed, equals(1));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SubtitleOverlay(enableDrag: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // SubtitleOverlay stacks a colored stroke layer and a colored fill layer (nested TextSpan).
    final textWidgets = tester.widgetList<Text>(find.textContaining('مرحباً')).toList();
    expect(textWidgets.length, equals(2));
    final fillColors = <Color>[];
    void collectColors(InlineSpan? span) {
      if (span is TextSpan) {
        if (span.style?.color != null) fillColors.add(span.style!.color!);
        if (span.children != null) {
          for (final child in span.children!) {
            collectColors(child);
          }
        }
      }
    }
    for (final w in textWidgets) {
      if (w.style?.color != null) fillColors.add(w.style!.color!);
      collectColors(w.textSpan);
    }
    expect(fillColors, isNotEmpty);
    expect(fillColors.first, isNot(equals(Colors.white)));
    expect(rtState.livePrimaryArgb, isNot(equals(0xFFFFFFFF)));
    expect(fillColors.first.toARGB32(), isNot(equals(0xFFFFFFFF)));
  });

  testWidgets('SubtitleOverlay routes live embedded MKV subtitles with speaker extraction and rejects black frames', (tester) async {
    final sp = await freshPrefs();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
    );
    addTearDown(container.dispose);

    // Pure-black BGRA frame must be rejected (returns null) so MediaCodec black reads trigger fallback
    final blackBgra = Uint8List(240 * 135 * 4);
    final blackRes = await container
        .read(realtimeColoringProvider.notifier)
        .processRawBgraFrame(bgraBytes: blackBgra, width: 240, height: 135);
    expect(blackRes, isNull);
    expect(container.read(realtimeColoringProvider).framesAnalyzed, equals(0));

    // Activate live embedded subtitle mode with NO external subtitle file loaded
    final changed = container
        .read(subtitleWorkspaceProvider.notifier)
        .updateEmbeddedLiveSubtitle('أحمد: مرحباً من ترجمة MKV المدمجة!', '');
    expect(changed, isTrue);
    final subState = container.read(subtitleWorkspaceProvider);
    expect(subState.usingEmbeddedLiveTrack, isTrue);
    expect(subState.activeCue?.speakerName, equals('أحمد'));
    expect(subState.activeCue?.text, equals('مرحباً من ترجمة MKV المدمجة!'));

    // Push a synthetic RGBA frame (Tier 1 GPU Surface path)
    const w = 240;
    const h = 135;
    final rgba = Uint8List(w * h * 4);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        int r = 14, g = 20, b = 34;
        if (x >= 80 && x <= 160 && y >= 10 && y <= 82) {
          if (y < 38) {
            r = 56; g = 189; b = 248; // Cyan hair
          } else {
            r = 245; g = 203; b = 167; // Skin
          }
        }
        rgba[i] = r;
        rgba[i + 1] = g;
        rgba[i + 2] = b;
        rgba[i + 3] = 255;
      }
    }

    final liveRes = await container
        .read(realtimeColoringProvider.notifier)
        .processRgbaFrame(
          frame: RgbaFrame(rgbaBytes: rgba, width: w, height: h),
          source: FrameCaptureSource.gpuSurface,
        );
    expect(liveRes, isNotNull);
    expect(
      container.read(realtimeColoringProvider).captureSource,
      equals(FrameCaptureSource.gpuSurface),
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SubtitleOverlay(enableDrag: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final textWidgets = tester
        .widgetList<Text>(find.textContaining('مرحباً من ترجمة MKV المدمجة!'))
        .toList();
    expect(textWidgets.length, equals(2));

    final fillColors = <Color>[];
    void collectColors(InlineSpan? span) {
      if (span is TextSpan) {
        if (span.style?.color != null) fillColors.add(span.style!.color!);
        if (span.children != null) {
          for (final child in span.children!) {
            collectColors(child);
          }
        }
      }
    }
    for (final w in textWidgets) {
      if (w.style?.color != null) fillColors.add(w.style!.color!);
      collectColors(w.textSpan);
    }
    expect(fillColors, isNotEmpty);
    expect(fillColors.first.toARGB32(), isNot(equals(0xFFFFFFFF)));
  });

  test('LocalMediaScannerNotifier supports universal audio and extended video extensions', () {
    expect(
      LocalMediaScannerNotifier.audioExtensions,
      containsAll(['flac', 'mp3', 'opus', 'aac', 'wav']),
    );
    expect(
      LocalMediaScannerNotifier.videoExtensions,
      containsAll(['mkv', 'm2ts', 'vob', 'ogv', 'webm']),
    );
    expect(LocalMediaScannerNotifier.isAudioPath('/music/track.flac'), isTrue);
    expect(LocalMediaScannerNotifier.isAudioPath('/movies/film.mkv'), isFalse);
  });

  testWidgets('SubtitleOverlay renders configurable badge icons, inlineStart placement, and hides badge cleanly', (tester) async {
    final sp = await freshPrefs();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
    );
    addTearDown(container.dispose);

    final wsNotifier = container.read(subtitleWorkspaceProvider.notifier);
    wsNotifier.updateEmbeddedLiveSubtitle('ليلى: تجربة أيقونة الشارة', '');

    // 1. Sparkle icon style
    wsNotifier.updateStyle(
      container.read(subtitleWorkspaceProvider).style.copyWith(
            showSpeakerBadge: true,
            speakerBadgeIconStyle: SubtitleBadgeIconStyle.sparkle,
            speakerBadgePlacement: SubtitleBadgePlacement.above,
            speakerBadgeScale: 1.25,
          ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: SubtitleOverlay(enableDrag: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);
    expect(find.text('ليلى'), findsOneWidget);

    // 2. Person icon style + inlineStart placement
    wsNotifier.updateStyle(
      container.read(subtitleWorkspaceProvider).style.copyWith(
            speakerBadgeIconStyle: SubtitleBadgeIconStyle.person,
            speakerBadgePlacement: SubtitleBadgePlacement.inlineStart,
          ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.text('ليلى'), findsOneWidget);

    // 3. Hidden placement hides badge completely while keeping cue text
    wsNotifier.updateStyle(
      container.read(subtitleWorkspaceProvider).style.copyWith(
            speakerBadgePlacement: SubtitleBadgePlacement.hidden,
          ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.person_rounded), findsNothing);
    expect(find.text('ليلى'), findsNothing);
    expect(find.textContaining('تجربة أيقونة الشارة'), findsWidgets);
  });

  test('RealtimeColoringNotifier recomputes cached pigments immediately when paused and supports AI presets', () async {
    final sp = await freshPrefs();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(realtimeColoringProvider.notifier);

    // Synthetic character with vivid pink hair and bright cyan eyes
    const w = 240;
    const h = 135;
    final rgba = Uint8List(w * h * 4);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        int r = 12, g = 18, b = 30;
        if (x >= 80 && x <= 160 && y >= 10 && y <= 88) {
          if (y < 36) {
            r = 236; g = 72; b = 153; // Vivid pink hair
          } else if (y >= 46 && y <= 58 && ((x >= 96 && x <= 112) || (x >= 128 && x <= 144))) {
            r = 6; g = 182; b = 212; // Vivid cyan eyes
          } else {
            r = 245; g = 203; b = 167; // Skin
          }
        }
        rgba[i] = r;
        rgba[i + 1] = g;
        rgba[i + 2] = b;
        rgba[i + 3] = 255;
      }
    }

    notifier.applyPreset(RealtimeColoringConfig.animeExactHair);
    final res = await notifier.processRgbaFrame(
      frame: RgbaFrame(rgbaBytes: rgba, width: w, height: h),
    );
    expect(res, isNotNull);
    final hairPrimary = container.read(realtimeColoringProvider).livePrimaryArgb;

    // Switch to exactEye WITHOUT feeding a new frame (paused recompute!)
    notifier.applyPreset(RealtimeColoringConfig.animeExactEye);
    final afterState = container.read(realtimeColoringProvider);
    expect(afterState.framesAnalyzed, equals(1));
    expect(afterState.config.mode, equals(RealtimeColorMode.exactEye));
    expect(afterState.livePrimaryArgb, isNot(equals(hairPrimary)));
    expect(afterState.contrastRatio, greaterThanOrEqualTo(4.5));

    // Verify remaining curated presets apply cleanly
    notifier.applyPreset(RealtimeColoringConfig.fansubCinema);
    expect(container.read(realtimeColoringProvider).config.mode, equals(RealtimeColorMode.fansubDual));
    notifier.applyPreset(RealtimeColoringConfig.batterySaver);
    expect(container.read(realtimeColoringProvider).config.sampleIntervalMs, equals(900));
  });

  test('SubtitleWorkspaceNotifier addCue creates document, clearActiveTrack resets embedded mode, and built-in applyPreset keeps badge settings', () async {
    final sp = await freshPrefs();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
    );
    addTearDown(container.dispose);

    final ws = container.read(subtitleWorkspaceProvider.notifier);
    expect(container.read(subtitleWorkspaceProvider).document, isNull);

    // 1. addCue works from scratch when document == null
    ws.addCue(startMs: 1000, endMs: 4000, text: 'سطر مضاف يدوياً', speakerName: 'سارة');
    final afterAdd = container.read(subtitleWorkspaceProvider);
    expect(afterAdd.document, isNotNull);
    expect(afterAdd.cues.length, equals(1));
    expect(afterAdd.cues.first.text, equals('سطر مضاف يدوياً'));
    expect(afterAdd.cues.first.speakerName, equals('سارة'));

    // 2. applyPreset preserves badge preferences for built-in presets
    ws.updateStyle(
      afterAdd.style.copyWith(
        showSpeakerBadge: true,
        speakerBadgeIconStyle: SubtitleBadgeIconStyle.sparkle,
        speakerBadgePlacement: SubtitleBadgePlacement.inlineStart,
        speakerBadgeScale: 1.35,
        speakerBadgeOpacity: 0.72,
      ),
    );
    ws.applyPreset(SubtitleStyleConfig.auroraCyan);
    final styled = container.read(subtitleWorkspaceProvider).style;
    expect(styled.showSpeakerBadge, isTrue);
    expect(styled.speakerBadgeIconStyle, equals(SubtitleBadgeIconStyle.sparkle));
    expect(styled.speakerBadgePlacement, equals(SubtitleBadgePlacement.inlineStart));
    expect(styled.speakerBadgeScale, closeTo(1.35, 1e-6));
    expect(styled.speakerBadgeOpacity, closeTo(0.72, 1e-6));

    // 3. clearActiveTrack clears manual cues, allowing live embedded subtitle mode, then clears embedded mode cleanly
    ws.clearActiveTrack();
    expect(container.read(subtitleWorkspaceProvider).document, isNull);
    expect(container.read(subtitleWorkspaceProvider).cues, isEmpty);
    expect(container.read(subtitleWorkspaceProvider).activeCue, isNull);

    ws.activateEmbeddedSubtitleMode(trackLabel: 'عربي');
    ws.updateEmbeddedLiveSubtitle('علي: نص مدمج', '');
    final embedded = container.read(subtitleWorkspaceProvider);
    expect(embedded.usingEmbeddedLiveTrack, isTrue);
    expect(embedded.activeCue?.text, equals('نص مدمج'));

    ws.clearActiveTrack();
    final cleared = container.read(subtitleWorkspaceProvider);
    expect(cleared.document, isNull);
    expect(cleared.cues, isEmpty);
    expect(cleared.usingEmbeddedLiveTrack, isFalse);
    expect(cleared.activeCue, isNull);
  });

  test('LibraryNotifier.toggleFavoriteItem favorites an unscanned item by path and toggles back cleanly', () async {
    final sp = await freshPrefs();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
    );
    addTearDown(container.dispose);

    final lib = container.read(libraryProvider.notifier);
    final local = MediaItem(
      id: 'local_unscanned_1',
      title: 'Episode 01',
      filePathOrUrl: '/storage/emulated/0/Movies/ep01.mkv',
      type: MediaType.anime,
      durationMs: 1440000,
      addedAt: DateTime(2026, 12, 1),
    );

    lib.toggleFavoriteItem(local);
    var found = container.read(libraryProvider).firstWhere(
          (m) => m.filePathOrUrl == local.filePathOrUrl,
        );
    expect(found.isFavorite, isTrue);

    lib.toggleFavoriteItem(local);
    found = container.read(libraryProvider).firstWhere(
          (m) => m.filePathOrUrl == local.filePathOrUrl,
        );
    expect(found.isFavorite, isFalse);
  });

  test('VelaBackupService v2 round-trip preserves styles, presets, characters, playlists, realtimeColoring, and MX settings', () async {
    final sp = await freshPrefs();
    final prefs = AppPreferences(sp);

    await prefs.saveRealtimeColoringConfig(
      const RealtimeColoringConfig(
        enabled: true,
        mode: RealtimeColorMode.exactEye,
        colorFidelity: 0.91,
        vibrancy: 0.77,
        sampleIntervalMs: 320,
      ),
    );
    await prefs.setThemeVariant('light');
    await prefs.setMxViewMode('allFiles');
    await prefs.setMxLayoutMode('grid');
    await prefs.setDoubleTapSeekSeconds(15);
    await prefs.setPinchZoomEnabled(false);

    const activeStyle = SubtitleStyleConfig(
      id: 'custom_1',
      name: 'My Cinema Style',
      fontSize: 30,
      isCustomPreset: true,
      showSpeakerBadge: true,
      speakerBadgeIconStyle: SubtitleBadgeIconStyle.mic,
      speakerBadgePlacement: SubtitleBadgePlacement.inlineStart,
      speakerBadgeScale: 1.2,
    );
    final characters = [
      const CharacterProfile(
        characterId: 'char_hana',
        name: 'Hana',
        hairColorHex: '#38BDF8',
        eyeColorHex: '#F472B6',
        assignedSubtitleColorHex: '#38BDF8',
      ),
    ];
    final playlists = [
      MediaPlaylist(
        id: 'pl_1',
        name: 'Favorites',
        mediaPaths: const ['/movies/a.mkv'],
        createdAt: DateTime(2026, 12, 2),
      ),
    ];

    final json = VelaBackupService.createBackupJson(
      activeStyle: activeStyle,
      customPresets: const [activeStyle],
      characters: characters,
      playlists: playlists,
      prefs: prefs,
    );
    final parsed = VelaBackupService.parseBackupJson(json);

    expect(parsed.schemaVersion, equals(2));
    expect(parsed.activeStyle?.speakerBadgeIconStyle, equals(SubtitleBadgeIconStyle.mic));
    expect(parsed.activeStyle?.speakerBadgePlacement, equals(SubtitleBadgePlacement.inlineStart));
    expect(parsed.activeStyle?.speakerBadgeScale, closeTo(1.2, 1e-6));
    expect(parsed.customPresets.length, equals(1));
    expect(parsed.characters.single.name, equals('Hana'));
    expect(parsed.playlists.single.name, equals('Favorites'));
    expect(parsed.realtimeColoring?.mode, equals(RealtimeColorMode.exactEye));
    expect(parsed.realtimeColoring?.colorFidelity, closeTo(0.91, 1e-6));
    expect(parsed.settings['themeVariant'], equals('light'));
    expect(parsed.settings['mxViewMode'], equals('allFiles'));
    expect(parsed.settings['mxLayoutMode'], equals('grid'));
    expect(parsed.settings['doubleTapSeekSeconds'], equals(15));
    expect(parsed.settings['pinchZoomEnabled'], isFalse);
  });

  testWidgets('RealtimeAiColoringControls fits narrow 360x780 screen with zero overflow and previews sample ML output without live frame', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sp = await freshPrefs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
        child: const MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: RealtimeAiColoringControls(scrollable: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('لون الشعر بالضبط'), findsOneWidget);
    await tester.ensureVisible(find.text('لون العين بالضبط'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('لون العين بالضبط'));
    await tester.pumpAndSettle();
    expect(
      AppPreferences(sp).loadRealtimeColoringConfig().mode,
      equals(RealtimeColorMode.exactEye),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsScreen fits narrow 360x780 screen with zero overflow and shows backup restore & update check tiles', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sp = await freshPrefs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('6. عام والمظهر (General)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('6. عام والمظهر (General)'));
    await tester.pumpAndSettle();

    expect(find.text('استعادة نسخة احتياطية (JSON)'), findsOneWidget);
    expect(find.text('التحقق من التحديثات (GitHub Releases)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
