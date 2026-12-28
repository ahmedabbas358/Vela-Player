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
import 'features/home/presentation/onboarding_sheet.dart';
import 'features/library/presentation/screens/mx_folders_screen.dart';
import 'features/network/presentation/screens/network_hub_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/subtitles/presentation/subtitle_studio_screen.dart';

/// Shared navigation tab index (0: Folders, 1: Network, 2: Studio, 3: Settings).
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
    final isAmoled = settings.themeVariant == 'amoled';
    final isLight = settings.themeVariant == 'light';

    final darkBg = isAmoled ? const Color(0xFF000000) : AppColors.background;
    final darkSurface = isAmoled ? const Color(0xFF050608) : AppColors.surface;
    final darkCard = isAmoled ? const Color(0xFF0C0E13) : AppColors.surfaceVariant;

    final baseDark = ThemeData.dark(useMaterial3: true);
    TextTheme textTheme;
    try {
      textTheme = GoogleFonts.cairoTextTheme(baseDark.textTheme);
    } catch (_) {
      textTheme = baseDark.textTheme;
    }

    TextTheme lightTextTheme;
    try {
      lightTextTheme = GoogleFonts.cairoTextTheme(ThemeData.light().textTheme);
    } catch (_) {
      lightTextTheme = ThemeData.light().textTheme;
    }

    return MaterialApp(
      title: 'Vela Player — MX Engine & AI ColorNet',
      debugShowCheckedModeBanner: false,
      themeMode: isLight ? ThemeMode.light : ThemeMode.dark,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: const ColorScheme.light(
          primary: AppColors.primary,
          secondary: Color(0xFF0891B2),
          surface: Color(0xFFFFFFFF),
          error: AppColors.error,
        ),
        textTheme: lightTextTheme,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFFFFFF),
          foregroundColor: Color(0xFF0F172A),
          elevation: 0,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: darkBg,
        colorScheme: ColorScheme.dark(
          primary: AppColors.primary,
          secondary: AppColors.accent,
          surface: darkSurface,
          error: AppColors.error,
          onPrimary: Colors.white,
          onSecondary: Colors.black,
          onSurface: AppColors.textPrimary,
        ),
        textTheme: textTheme.apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: darkSurface,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: darkCard,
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
          backgroundColor: darkSurface,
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

/// Main 4-destination MX Player navigation shell: Folders | Network | Studio | Settings
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  static const List<Widget> _screens = [
    MxFoldersScreen(),
    NetworkHubScreen(),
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
    final currentIndex = ref.watch(mainShellTabProvider).clamp(0, _screens.length - 1);
    final themeVariant = ref.watch(appSettingsProvider).themeVariant;
    final isAmoled = themeVariant == 'amoled';
    final isLight = themeVariant == 'light';
    final barSurface = isLight
        ? const Color(0xFFF8FAFC)
        : (isAmoled ? const Color(0xFF000000) : AppColors.surface);
    final barBorder = isLight ? const Color(0xFFE2E8F0) : AppColors.hairline;

    return Scaffold(
      body: IndexedStack(index: currentIndex, children: _screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: barSurface,
          border: Border(top: BorderSide(color: barBorder, width: 1)),
        ),
        child: NavigationBar(
          height: 64,
          backgroundColor: barSurface,
          indicatorColor: AppColors.primary.withValues(alpha: 0.24),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: currentIndex,
          onDestinationSelected: (index) {
            ref.read(mainShellTabProvider.notifier).state = index;
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.folder_outlined, color: AppColors.textSecondary),
              selectedIcon: Icon(Icons.folder_rounded, color: AppColors.accent),
              label: 'المجلدات',
            ),
            NavigationDestination(
              icon: Icon(Icons.hub_outlined, color: AppColors.textSecondary),
              selectedIcon: Icon(Icons.hub_rounded, color: AppColors.accent),
              label: 'الشبكة',
            ),
            NavigationDestination(
              icon: Icon(Icons.subtitles_outlined, color: AppColors.textSecondary),
              selectedIcon: Icon(Icons.subtitles_rounded, color: AppColors.accent),
              label: 'الاستوديو',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined, color: AppColors.textSecondary),
              selectedIcon: Icon(Icons.settings_rounded, color: AppColors.accent),
              label: 'الإعدادات',
            ),
          ],
        ),
      ),
    );
  }
}
