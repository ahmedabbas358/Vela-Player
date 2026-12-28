import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/preferences/settings_provider.dart';

/// Polished first-launch onboarding sheet introducing Vela Player's core capabilities.
class OnboardingSheet extends StatelessWidget {
  const OnboardingSheet({super.key});

  static Future<void> showIfNeeded(BuildContext context, WidgetRef ref) async {
    final seen = ref.read(appSettingsProvider).onboardingSeen;
    if (seen) return;
    ref.read(appSettingsProvider.notifier).markOnboardingSeen();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const OnboardingSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/branding/vela_logo.png',
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.play_circle_filled_rounded,
                  size: 72,
                  color: AppColors.accent,
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'مرحباً بك في Vela Player v2026.3.1',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'مشغّل وسائط احترافي مجاني بالكامل بدون أي اشتراكات أو إعلانات.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            _tip(
              Icons.auto_awesome_rounded,
              'تلوين لحظي تلقائي حسب الشعر والعين (VelaColorNet AI)',
              'يعمل فوراً أثناء تشغيل الفيديو بدون رفع أي صور — مُدرّب على أنماط ترجمات ملونة حقيقية مع تحكم كامل.',
            ),
            _tip(
              Icons.touch_app_rounded,
              'هندسة وإيماءات MX Player الكاملة',
              'مجلدات محلية، سطوع/صوت 200%، تقديم بالسحب، تكبير بالقرص، قفل الأطفال، وإيماءات الترجمة المباشرة.',
            ),
            _tip(
              Icons.translate_rounded,
              '13 موقع ترجمة + ترجمة متعددة المحركات',
              'ابحث، نزّل (مع فك ZIP وWindows-1256 للعربية)، وترجم بدقة مع مسرد المصطلحات.',
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  'ابدأ الاستخدام الآن',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tip(IconData icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
