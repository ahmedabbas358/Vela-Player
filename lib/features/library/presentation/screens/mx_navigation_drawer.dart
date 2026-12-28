import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ai/realtime_coloring_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/library/local_media_scanner.dart';
import '../../../../core/preferences/settings_provider.dart';
import '../../../../main.dart';
import '../../../player/presentation/widgets/realtime_ai_coloring_sheet.dart';
import '../../../subtitles/presentation/subtitle_studio_sheet.dart';

/// Authentic MX Player-style slide-out navigation drawer with branded header,
/// theme variant switcher (Dark / Pure AMOLED / Light), decoder & VelaColorNet status,
/// and direct shortcuts to every major capability.
class MxNavigationDrawer extends ConsumerWidget {
  const MxNavigationDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final rt = ref.watch(realtimeColoringProvider);

    return Drawer(
      backgroundColor: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Branded Header
            Container(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
              decoration: const BoxDecoration(
                gradient: AppColors.heroGradient,
                border: Border(bottom: BorderSide(color: AppColors.hairline)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/branding/vela_logo.png',
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: AppColors.brandGradient,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Vela Player',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              'MX Engine • AI ColorNet • مجاني 100%',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AppColors.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _chip(
                        settings.hardwareDecoding ? 'HW' : 'SW',
                        Icons.memory_rounded,
                        AppColors.primaryLight,
                      ),
                      _chip(
                        rt.config.enabled
                            ? 'AI ColorNet نشط'
                            : 'AI ColorNet متوقف',
                        Icons.auto_awesome_rounded,
                        rt.config.enabled
                            ? AppColors.accentNeon
                            : AppColors.textMuted,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),
            _navTile(
              context,
              icon: Icons.folder_rounded,
              title: 'المجلدات المحلية',
              onTap: () {
                Navigator.pop(context);
                ref.read(mainShellTabProvider.notifier).state = 0;
              },
            ),
            _navTile(
              context,
              icon: Icons.wifi_tethering_rounded,
              title: 'فتح رابط بث مباشر (Network)',
              onTap: () {
                Navigator.pop(context);
                ref.read(mainShellTabProvider.notifier).state = 1;
              },
            ),
            _navTile(
              context,
              icon: Icons.subtitles_rounded,
              title: 'استوديو الترجمة الذكي',
              onTap: () {
                Navigator.pop(context);
                ref.read(mainShellTabProvider.notifier).state = 2;
              },
            ),
            _navTile(
              context,
              icon: Icons.auto_awesome_rounded,
              title: 'التحكم بالتلوين اللحظي AI',
              iconColor: AppColors.accent,
              onTap: () {
                Navigator.pop(context);
                RealtimeAiColoringSheet.show(context);
              },
            ),
            _navTile(
              context,
              icon: Icons.text_fields_rounded,
              title: 'تخصيص حجم وأيقونة وخطوط الترجمة',
              iconColor: AppColors.primaryLight,
              onTap: () {
                Navigator.pop(context);
                SubtitleStudioSheet.show(context);
              },
            ),
            _navTile(
              context,
              icon: Icons.create_new_folder_outlined,
              title: 'إضافة مجلد للفحص',
              onTap: () async {
                Navigator.pop(context);
                final picked = await FilePicker.getDirectoryPath();
                if (picked != null && picked.isNotEmpty) {
                  ref
                      .read(appSettingsProvider.notifier)
                      .addCustomScanFolder(picked);
                  ref.read(localMediaFoldersProvider.notifier).scan();
                }
              },
            ),
            const Divider(height: 20),

            // Quick Theme Switcher (Dark / AMOLED / Light)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'مظهر التطبيق',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 'dark',
                    label: Text('داكن', style: TextStyle(fontSize: 11)),
                  ),
                  ButtonSegment(
                    value: 'amoled',
                    label: Text('AMOLED', style: TextStyle(fontSize: 11)),
                  ),
                  ButtonSegment(
                    value: 'light',
                    label: Text('فاتح', style: TextStyle(fontSize: 11)),
                  ),
                ],
                selected: {settings.themeVariant},
                onSelectionChanged: (sel) => ref
                    .read(appSettingsProvider.notifier)
                    .setThemeVariant(sel.first),
              ),
            ),
            const Divider(height: 20),
            _navTile(
              context,
              icon: Icons.settings_rounded,
              title: 'الإعدادات',
              onTap: () {
                Navigator.pop(context);
                ref.read(mainShellTabProvider.notifier).state = 3;
              },
            ),
            _navTile(
              context,
              icon: Icons.info_outline_rounded,
              title: 'حول التطبيق وتقرير نموذج الذكاء',
              onTap: () {
                Navigator.pop(context);
                _showModelAndAboutDialog(context, rt);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _navTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor ?? AppColors.textSecondary, size: 22),
      title: Text(
        title,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      onTap: onTap,
    );
  }

  void _showModelAndAboutDialog(
    BuildContext context,
    RealtimeColoringState rt,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vela Player — تقرير VelaColorNet'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Vela Player v2026.3.1 — مشغّل وسائط متكامل مستوحى من هندسة MX Player، مجاني 100% بدون إعلانات أو اشتراكات.',
              style: TextStyle(fontSize: 12.5),
            ),
            const Divider(height: 18),
            Text(
              'نموذج التلوين: VelaColorNet v${rt.modelVersion}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.accent,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '• عينات الترجمات الملونة الحقيقية: ${rt.corpusCount} نمط\n'
              '• إجمالي أمثلة التدريب: ${rt.trainingSampleCount}\n'
              '• خطأ اللون (Held-Out ΔE76): ${rt.heldOutDeltaE.toStringAsFixed(2)}\n'
              '• اجتياز تباين WCAG AA: ${rt.heldOutWcagAaPct.toStringAsFixed(1)}%',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }
}
