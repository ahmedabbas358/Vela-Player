import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/constants/app_colors.dart';
import 'core/preferences/app_preferences.dart';
import 'core/preferences/settings_provider.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/home/presentation/onboarding_sheet.dart';
import 'features/library/presentation/screens/netflix_style_library_screen.dart';
import 'features/player/presentation/player_hub_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/subtitles/presentation/subtitle_studio_screen.dart';

/// Shared navigation tab index (0: Home, 1: Library, 2: Player, 3: Studio, 4: Settings).
final mainShellTabProvider = StateProvider<int>((ref) => 0);

/// Optional initial sub-tab when jumping directly into Subtitle Studio.
final studioInitialTabProvider = StateProvider<int>((ref) => 0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const VelaPlayerApp(),
    ),
  );
}

class VelaPlayerApp extends ConsumerWidget {
  const VelaPlayerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final baseDark = ThemeData.dark(useMaterial3: true);
    TextTheme textTheme;
    try {
      textTheme = GoogleFonts.cairoTextTheme(baseDark.textTheme);
    } catch (_) {
      textTheme = baseDark.textTheme;
    }

    return MaterialApp(
      title: 'Vela Player — مشغل الوسائط واستوديو الترجمة الذكي',
      debugShowCheckedModeBanner: false,
      themeMode: settings.darkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: const ColorScheme.light(
          primary: AppColors.primary,
          secondary: Color(0xFF0891B2),
          surface: Color(0xFFFFFFFF),
          error: AppColors.error,
        ),
        textTheme: GoogleFonts.cairoTextTheme(ThemeData.light().textTheme),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFFFFFF),
          foregroundColor: Color(0xFF0F172A),
          elevation: 0,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.primary,
          secondary: AppColors.accent,
          surface: AppColors.surface,
          error: AppColors.error,
          onPrimary: Colors.white,
          onSecondary: Colors.black,
          onSurface: AppColors.textPrimary,
        ),
        textTheme: textTheme.apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: AppColors.surfaceVariant,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.hairline),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: AppColors.surfaceElevated,
          contentTextStyle: const TextStyle(color: AppColors.textPrimary),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.glassBorder),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.glassBorder),
          ),
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: AppColors.accent,
          inactiveTrackColor: Colors.white12,
          thumbColor: AppColors.accent,
          overlayColor: AppColors.accent.withValues(alpha: 0.2),
          trackHeight: 3.5,
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected)
                ? Colors.white
                : Colors.white60;
          }),
          trackColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected)
                ? AppColors.primary
                : Colors.white12;
          }),
        ),
        dividerTheme: const DividerThemeData(
          color: AppColors.hairline,
          thickness: 1,
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection:
              settings.isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const MainShell(),
    );
  }
}

/// Main 5-destination navigation shell: Home | Library | Player | Studio | Settings
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  static const List<Widget> _screens = [
    HomeScreen(),
    NetflixStyleLibraryScreen(),
    PlayerHubScreen(),
    SubtitleStudioScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) OnboardingSheet.showIfNeeded(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(mainShellTabProvider);

    return Scaffold(
      body: IndexedStack(index: currentIndex, children: _screens),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.hairline, width: 1)),
        ),
        child: NavigationBar(
          height: 68,
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.primary.withValues(alpha: 0.24),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: currentIndex,
          onDestinationSelected: (index) {
            ref.read(mainShellTabProvider.notifier).state = index;
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined, color: AppColors.textSecondary),
              selectedIcon:
                  Icon(Icons.home_rounded, color: AppColors.accent),
              label: 'الرئيسية',
            ),
            NavigationDestination(
              icon: Icon(
                Icons.video_library_outlined,
                color: AppColors.textSecondary,
              ),
              selectedIcon: Icon(
                Icons.video_library_rounded,
                color: AppColors.accent,
              ),
              label: 'المكتبة',
            ),
            NavigationDestination(
              icon: Icon(
                Icons.play_circle_outline_rounded,
                color: AppColors.textSecondary,
              ),
              selectedIcon: Icon(
                Icons.play_circle_filled_rounded,
                color: AppColors.accent,
              ),
              label: 'المشغل',
            ),
            NavigationDestination(
              icon: Icon(
                Icons.subtitles_outlined,
                color: AppColors.textSecondary,
              ),
              selectedIcon: Icon(
                Icons.subtitles_rounded,
                color: AppColors.accent,
              ),
              label: 'الاستوديو',
            ),
            NavigationDestination(
              icon: Icon(
                Icons.settings_outlined,
                color: AppColors.textSecondary,
              ),
              selectedIcon: Icon(
                Icons.settings_rounded,
                color: AppColors.accent,
              ),
              label: 'الإعدادات',
            ),
          ],
        ),
      ),
    );
  }
}
