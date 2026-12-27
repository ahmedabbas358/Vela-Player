import 'package:ai/ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../core/backup/backup_service.dart';
import '../../../core/characters/character_repository.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/library/playlist_repository.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/preferences/settings_provider.dart';
import '../../../core/subtitles/subtitle_providers.dart';

/// Persisted, searchable, 100% subscription-free Settings Screen covering:
/// Playback, Audio, Subtitles, AI & Character Recognition, Gestures, Providers,
/// Appearance (Dark/Light + RTL/LTR), Backup/Restore, and Version Info (v2026.1.0).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final TextEditingController _addonUrlController;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _addonUrlController = TextEditingController(
      text: ref.read(appSettingsProvider).customStremioAddonUrl,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _addonUrlController.dispose();
    super.dispose();
  }

  bool _matches(String title, String subtitle) {
    if (_searchQuery.isEmpty) return true;
    final q = _searchQuery.toLowerCase();
    return title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q);
  }

  Future<void> _editProviderKey(SubtitleProviderId id, String current) async {
    final ctrl = TextEditingController(text: current);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('مفتاح API — ${id.displayName}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(
            hintText: 'ألصق المفتاح هنا (اتركه فارغاً للحذف)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('حفظ محلياً'),
          ),
        ],
      ),
    );
    if (saved != null) {
      await ref.read(subtitleProviderKeysProvider.notifier).setKey(id, saved);
    }
  }

  Future<void> _exportBackup() async {
    try {
      final prefs = ref.read(appPreferencesProvider);
      final ws = ref.read(subtitleWorkspaceProvider);
      final chars = ref.read(characterRepositoryProvider);
      final pls = ref.read(playlistsProvider);
      final json = VelaBackupService.createBackupJson(
        activeStyle: ws.style,
        customPresets: ws.customPresets,
        characters: chars,
        playlists: pls,
        prefs: prefs,
      );
      final file = await VelaBackupService.saveBackupToFile(json);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حفظ النسخة الاحتياطية: ${file.path}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذّر إنشاء النسخة الاحتياطية: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة ضبط الإعدادات؟'),
        content: const Text(
          'ستُستعاد جميع خيارات المشغل والصوت ومظهر الترجمة للافتراضي (لن تُحذف شخصياتك أو مكتبتك).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إعادة ضبط', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(appSettingsProvider.notifier).resetAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تمت استعادة الإعدادات الافتراضية.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appSettingsProvider);
    final n = ref.read(appSettingsProvider.notifier);
    final keys = ref.watch(subtitleProviderKeysProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'الإعدادات',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'إعادة ضبط الإعدادات',
            icon: const Icon(Icons.restart_alt_rounded),
            onPressed: _confirmReset,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            decoration: InputDecoration(
              hintText: 'بحث في الإعدادات ومواقع الترجمة...',
              prefixIcon: const Icon(Icons.search, color: AppColors.accent),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Open & Free Identity Banner with real logo
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withValues(alpha: 0.24),
                  AppColors.accent.withValues(alpha: 0.14),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/branding/vela_logo.png',
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.verified_rounded,
                      color: AppColors.accentNeon,
                      size: 36,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Vela Player v2026.1.0 — مجاني 100%',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'بدون اشتراكات، بدون إعلانات، وكل ميزات التلوين والترجمة والذكاء التكيّفي مفتوحة.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          _sectionHeader('المظهر واللغة', Icons.palette_outlined),
          if (_matches('الوضع الداكن', 'dark light theme'))
            SwitchListTile(
              title: const Text('الوضع الداكن السينمائي (Dark Mode)'),
              value: s.darkMode,
              onChanged: n.setDarkMode,
            ),
          if (_matches('اتجاه الواجهة', 'language rtl ltr'))
            ListTile(
              title: const Text('اتجاه الواجهة (RTL / LTR)'),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'ar', label: Text('عربي')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {s.localeCode},
                onSelectionChanged: (sel) => n.setLocaleCode(sel.first),
              ),
            ),

          const Divider(height: 28),
          _sectionHeader('التشغيل والصوت والإيماءات', Icons.play_circle_outline_rounded),
          if (_matches('تسريع العتاد', 'hardware decoding'))
            SwitchListTile(
              title: const Text('تسريع فك التشفير بالعتاد (HW Decode)'),
              value: s.hardwareDecoding,
              onChanged: n.setHardwareDecoding,
            ),
          if (_matches('استئناف المشاهدة', 'resume'))
            SwitchListTile(
              title: const Text('استئناف المشاهدة من آخر نقطة تلقائياً'),
              value: s.autoResume,
              onChanged: n.setAutoResume,
            ),
          if (_matches('إيماءة التقديم', 'gesture seek'))
            SwitchListTile(
              title: const Text('سحب أفقي للتقديم والتأخير'),
              value: s.gestureSeekEnabled,
              onChanged: n.setGestureSeekEnabled,
            ),
          if (_matches('إيماءة الصوت', 'gesture volume'))
            SwitchListTile(
              title: const Text('سحب عمودي يمين الشاشة للصوت (حتى 200%)'),
              value: s.gestureVolumeEnabled,
              onChanged: n.setGestureVolumeEnabled,
            ),
          if (_matches('إيماءة السطوع', 'gesture brightness'))
            SwitchListTile(
              title: const Text('سحب عمودي يسار الشاشة للسطوع'),
              value: s.gestureBrightnessEnabled,
              onChanged: n.setGestureBrightnessEnabled,
            ),
          if (_matches('محدد الذروة', 'limiter 200'))
            SwitchListTile(
              title: const Text('حماية الصوت Soft-Knee Limiter (عند 200%)'),
              value: s.softKneeLimiter,
              onChanged: n.setSoftKneeLimiter,
            ),
          if (_matches('الوضع الليلي', 'night drc'))
            SwitchListTile(
              title: const Text('الوضع الليلي (Night Mode DRC) تلقائياً'),
              value: s.nightModeDrc,
              onChanged: n.setNightModeDrc,
            ),

          const Divider(height: 28),
          _sectionHeader('الذكاء الاصطناعي وهويات الشخصيات', Icons.face_retouching_natural),
          if (_matches('ملف الأداء', 'performance battery balanced'))
            ListTile(
              title: const Text('ملف أداء التحليل الذكي'),
              subtitle: Text(
                AiPerformanceProfile.values
                    .firstWhere(
                      (p) => p.name == s.aiPerformanceProfile,
                      orElse: () => AiPerformanceProfile.balanced,
                    )
                    .descriptionAr,
                style: const TextStyle(fontSize: 11.5),
              ),
              trailing: DropdownButton<String>(
                value: s.aiPerformanceProfile,
                items: AiPerformanceProfile.values
                    .map((p) => DropdownMenuItem(value: p.name, child: Text(p.labelAr)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) n.setAiPerformanceProfile(v);
                },
              ),
            ),
          if (_matches('حد الثقة', 'confidence threshold'))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'حد الثقة لتطبيق لون الشخصية تلقائياً: ${(s.aiConfidenceThreshold * 100).round()}%',
                    style: const TextStyle(fontSize: 13),
                  ),
                  Slider(
                    min: 0.35,
                    max: 0.95,
                    value: s.aiConfidenceThreshold,
                    onChanged: n.setAiConfidenceThreshold,
                  ),
                ],
              ),
            ),

          const Divider(height: 28),
          _sectionHeader('الترجمة والبيانات', Icons.subtitles_outlined),
          if (_matches('تحميل الترجمة المجاورة', 'companion'))
            SwitchListTile(
              title: const Text('تحميل ملف الترجمة المجاور للفيديو تلقائياً'),
              value: s.autoLoadCompanionSub,
              onChanged: n.setAutoLoadCompanionSub,
            ),
          if (_matches('فحص صحة الترجمة', 'health'))
            SwitchListTile(
              title: const Text('فحص صحة الترجمة تلقائياً عند الاستيراد'),
              value: s.autoHealthScan,
              onChanged: n.setAutoHealthScan,
            ),
          if (_matches('شاشة بيانات البث', 'telemetry hud'))
            SwitchListTile(
              title: const Text('إظهار شاشة بيانات البث الحقيقية تلقائياً'),
              value: s.showDiagnosticHud,
              onChanged: n.setShowDiagnosticHud,
            ),
          ListTile(
            leading: const Icon(Icons.backup_outlined, color: AppColors.accent),
            title: const Text('تصدير نسخة احتياطية كاملة (JSON)'),
            subtitle: const Text('تحفظ الأنماط، القوالب، هويات الشخصيات، قوائم التشغيل، والمكتبة (بدون مفاتيح API).'),
            onTap: _exportBackup,
          ),

          const Divider(height: 28),
          _sectionHeader('مفاتيح ومصادر مواقع الترجمة', Icons.key_rounded),
          ...SubtitleProviderId.values
              .where((p) => _matches(p.displayName, p.descriptionAr))
              .map((p) {
            final enabled = !s.disabledProviders.contains(p.name);
            final hasKey = !p.requiresKey || keys.containsKey(p);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Checkbox(
                  value: enabled,
                  onChanged: (v) => n.toggleProviderEnabled(p.name, v ?? true),
                ),
                title: Text(p.displayName, style: const TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  p.requiresKey
                      ? (hasKey ? 'مفتاح محفوظ محلياً ✓' : p.descriptionAr)
                      : p.descriptionAr,
                  style: TextStyle(
                    fontSize: 11,
                    color: p.requiresKey && hasKey
                        ? AppColors.success
                        : AppColors.textSecondary,
                  ),
                ),
                trailing: p.requiresKey
                    ? FilledButton.tonal(
                        onPressed: () => _editProviderKey(p, keys[p] ?? ''),
                        child: Text(hasKey ? 'تعديل' : 'مفتاح'),
                      )
                    : null,
              ),
            );
          }),
          const SizedBox(height: 8),
          TextField(
            controller: _addonUrlController,
            onSubmitted: n.setCustomStremioAddonUrl,
            decoration: InputDecoration(
              labelText: 'رابط إضافة Stremio Subtitle مخصصة (اختياري)',
              hintText: 'https://your-addon.example.com',
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.save_rounded, color: AppColors.accent),
                onPressed: () {
                  n.setCustomStremioAddonUrl(_addonUrlController.text);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم حفظ رابط الإضافة المخصصة.')),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.accent),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}
