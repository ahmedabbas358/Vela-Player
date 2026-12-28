import 'dart:typed_data';

import 'package:ai/ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vela_player/core/ai/realtime_coloring_provider.dart';
import 'package:vela_player/core/preferences/app_preferences.dart';
import 'package:vela_player/core/subtitles/subtitle_providers.dart';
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
}
