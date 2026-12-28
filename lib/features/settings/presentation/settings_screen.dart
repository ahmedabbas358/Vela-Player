import 'package:ai/ai.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../core/ai/realtime_coloring_provider.dart';
import '../../../core/backup/backup_service.dart';
import '../../../core/characters/character_repository.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/library/local_media_scanner.dart';
import '../../../core/library/playlist_repository.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/preferences/settings_provider.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import '../../player/presentation/widgets/realtime_ai_coloring_sheet.dart';
import '../../subtitles/presentation/subtitle_studio_sheet.dart';

/// Authentic MX Player 6-Category Settings Screen (100% subscription-free):
/// 1. القائمة والمجلدات (List & Folders)
/// 2. المشغّل والتحكم (Player & Gestures)
/// 3. وحدة فك التشفير (Decoder)
/// 4. الصوت (Audio)
/// 5. الترجمة والتلوين اللحظي الذكي (Subtitles & Live AI ColorNet)
/// 6. عام (General)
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
          'ستُستعاد جميع خيارات المشغل والصوت ومظهر الترجمة والتلوين الذكي للافتراضي (لن تُحذف شخصياتك أو مكتبتك).',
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
      ref
          .read(realtimeColoringProvider.notifier)
          .updateConfig(const RealtimeColoringConfig());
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
    final rt = ref.watch(realtimeColoringProvider);
    final rtNotifier = ref.read(realtimeColoringProvider.notifier);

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
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            decoration: InputDecoration(
              hintText: 'بحث في إعدادات MX ومواقع الترجمة...',
              prefixIcon: const Icon(Icons.search, color: AppColors.accent),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Free Identity Banner
          Container(
            padding: const EdgeInsets.all(14),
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
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.verified_rounded,
                      color: AppColors.accentNeon,
                      size: 34,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Vela Player v2026.3.0 — مجاني 100%',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                      Text(
                        'MX Player Architecture • VelaColorNet v${rt.modelVersion} (${rt.corpusCount} نمط ترجمة ملونة)',
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 1. List & Folders
          _mxCategoryCard(
            title: '1. القائمة والمجلدات (List)',
            subtitle: 'وضع العرض، التخطيط، الترتيب، ومسح الذاكرة',
            icon: Icons.folder_outlined,
            initiallyExpanded: _searchQuery.isNotEmpty,
            children: [
              if (_matches('وضع العرض', 'folders all files'))
                ListTile(
                  title: const Text('وضع العرض الافتراضي'),
                  trailing: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'folders', label: Text('مجلدات')),
                      ButtonSegment(value: 'allFiles', label: Text('الكل')),
                    ],
                    selected: {s.mxViewMode},
                    onSelectionChanged: (sel) => n.setMxViewMode(sel.first),
                  ),
                ),
              if (_matches('تخطيط العرض', 'list grid'))
                ListTile(
                  title: const Text('تخطيط العناصر'),
                  trailing: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'list', label: Text('قائمة')),
                      ButtonSegment(value: 'grid', label: Text('شبكة')),
                    ],
                    selected: {s.mxLayoutMode},
                    onSelectionChanged: (sel) => n.setMxLayoutMode(sel.first),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.create_new_folder_outlined, color: AppColors.accent),
                title: const Text('إضافة مجلد للفحص'),
                subtitle: Text(
                  s.customScanFolders.isEmpty
                      ? 'لا توجد مجلدات مخصصة'
                      : '${s.customScanFolders.length} مجلد مخصص مضاف',
                ),
                onTap: () async {
                  final dir = await FilePicker.getDirectoryPath();
                  if (dir != null && dir.isNotEmpty) {
                    n.addCustomScanFolder(dir);
                    ref.read(localMediaFoldersProvider.notifier).scan();
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.refresh_rounded, color: AppColors.accent),
                title: const Text('إعادة فحص ذاكرة الجهاز الآن'),
                onTap: () => ref
                    .read(localMediaFoldersProvider.notifier)
                    .scan(requestPermission: true),
              ),
            ],
          ),

          // 2. Player & Gestures
          _mxCategoryCard(
            title: '2. المشغّل والتحكم والإيماءات (Player)',
            subtitle: 'الاستئناف، الحلقة التالية، الإيماءات، والتكبير بالقرص',
            icon: Icons.play_circle_outline_rounded,
            initiallyExpanded: _searchQuery.isNotEmpty,
            children: [
              if (_matches('استئناف المشاهدة', 'resume'))
                SwitchListTile(
                  title: const Text('استئناف المشاهدة تلقائياً'),
                  value: s.autoResume,
                  onChanged: n.setAutoResume,
                ),
              if (_matches('تشغيل الحلقة التالية', 'next episode autoplay'))
                SwitchListTile(
                  title: const Text('تشغيل الفيديو التالي تلقائياً (Auto-Next)'),
                  value: s.autoPlayNextEpisode,
                  onChanged: n.setAutoPlayNextEpisode,
                ),
              if (_matches('التشغيل بالخلفية', 'background play audio'))
                SwitchListTile(
                  title: const Text('التشغيل في الخلفية عند مغادرة التطبيق'),
                  value: s.backgroundPlayEnabled,
                  onChanged: n.setBackgroundPlayEnabled,
                ),
              if (_matches('تذكر السطوع', 'brightness remember'))
                SwitchListTile(
                  title: const Text('تذكّر مستوى سطوع المشغّل'),
                  value: s.rememberBrightness,
                  onChanged: n.setRememberBrightness,
                ),
              if (_matches('مدة النقر المزدوج', 'double tap seek'))
                ListTile(
                  title: const Text('مدة التقديم/التأخير بالنقر المزدوج'),
                  trailing: DropdownButton<int>(
                    value: const [5, 10, 15, 30].contains(s.doubleTapSeekSeconds)
                        ? s.doubleTapSeekSeconds
                        : 10,
                    items: const [5, 10, 15, 30]
                        .map((sec) => DropdownMenuItem(value: sec, child: Text('$sec ث')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) n.setDoubleTapSeekSeconds(v);
                    },
                  ),
                ),
              SwitchListTile(
                title: const Text('سحب أفقي للتقديم والتأخير'),
                value: s.gestureSeekEnabled,
                onChanged: n.setGestureSeekEnabled,
              ),
              SwitchListTile(
                title: const Text('سحب عمودي يمين الشاشة للصوت (حتى 200%)'),
                value: s.gestureVolumeEnabled,
                onChanged: n.setGestureVolumeEnabled,
              ),
              SwitchListTile(
                title: const Text('سحب عمودي يسار الشاشة للسطوع الحقيقي'),
                value: s.gestureBrightnessEnabled,
                onChanged: n.setGestureBrightnessEnabled,
              ),
              SwitchListTile(
                title: const Text('التكبير والتحريك بالقرص بإصبعين (Pinch Zoom)'),
                value: s.pinchZoomEnabled,
                onChanged: n.setPinchZoomEnabled,
              ),
              SwitchListTile(
                title: const Text('إيماءات الترجمة (سحب للتنقل وقرص للحجم)'),
                value: s.subtitleGesturesEnabled,
                onChanged: n.setSubtitleGesturesEnabled,
              ),
              SwitchListTile(
                title: const Text('إظهار شاشة بيانات البث الحقيقية تلقائياً'),
                value: s.showDiagnosticHud,
                onChanged: n.setShowDiagnosticHud,
              ),
            ],
          ),

          // 3. Decoder
          _mxCategoryCard(
            title: '3. وحدة فك التشفير (Decoder)',
            subtitle: 'HW / HW+ / SW ومحرك التشغيل الافتراضي',
            icon: Icons.memory_rounded,
            initiallyExpanded: _searchQuery.isNotEmpty,
            children: [
              SwitchListTile(
                title: const Text('تسريع فك التشفير بالعتاد (HW Decode)'),
                subtitle: const Text('أفضل كفاءة للبطارية ودقة 4K HDR'),
                value: s.hardwareDecoding,
                onChanged: n.setHardwareDecoding,
              ),
              ListTile(
                title: const Text('المحرك المفضّل'),
                trailing: DropdownButton<String>(
                  value: const ['libmpv', 'media3'].contains(s.preferredEngine)
                      ? s.preferredEngine
                      : 'libmpv',
                  items: const [
                    DropdownMenuItem(value: 'libmpv', child: Text('libmpv (شامل)')),
                    DropdownMenuItem(value: 'media3', child: Text('Media3 (Android)')),
                  ],
                  onChanged: (v) {
                    if (v != null) n.setPreferredEngine(v);
                  },
                ),
              ),
            ],
          ),

          // 4. Audio
          _mxCategoryCard(
            title: '4. الصوت (Audio)',
            subtitle: 'تضخيم 200%، محدد الذروة، والوضع الليلي DRC',
            icon: Icons.graphic_eq_rounded,
            initiallyExpanded: _searchQuery.isNotEmpty,
            children: [
              SwitchListTile(
                title: const Text('حماية الصوت Soft-Knee Limiter (عند 200%)'),
                value: s.softKneeLimiter,
                onChanged: n.setSoftKneeLimiter,
              ),
              SwitchListTile(
                title: const Text('تفعيل الوضع الليلي (Night Mode DRC) تلقائياً'),
                value: s.nightModeDrc,
                onChanged: n.setNightModeDrc,
              ),
            ],
          ),

          // 5. Subtitles & Live AI ColorNet
          _mxCategoryCard(
            title: '5. الترجمة والتلوين اللحظي الذكي (Subtitle & AI)',
            subtitle: 'التلوين التلقائي حسب الشعر/العين + 13 موقع ترجمة',
            icon: Icons.auto_awesome_rounded,
            initiallyExpanded: true,
            children: [
              SwitchListTile(
                title: const Text('التلوين اللحظي التلقائي للشخصية المتحدثة'),
                subtitle: Text(
                  'الوضع: ${rt.config.mode.labelAr} • دقة ${(rt.config.colorFidelity * 100).round()}%',
                ),
                value: rt.config.enabled,
                onChanged: (v) =>
                    rtNotifier.updateConfig(rt.config.copyWith(enabled: v)),
              ),
              ListTile(
                leading: const Icon(Icons.tune_rounded, color: AppColors.accent),
                title: const Text('لوحة التحكم المتكاملة للتلوين اللحظي AI'),
                subtitle: const Text('اختيار الشعر/العين/الفانسب، الحيوية، سرعة الفحص'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => RealtimeAiColoringSheet.show(context),
              ),
              ListTile(
                leading: const Icon(Icons.subtitles_rounded, color: AppColors.primaryLight),
                title: const Text('تخصيص عرض الترجمة والحجم والأيقونة والخطوط'),
                subtitle: const Text('حجم الخط (12..52px)، 7 أنماط لأيقونة الشارة، الموضع، الخلفية'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => SubtitleStudioSheet.show(context),
              ),
              SwitchListTile(
                title: const Text('تحميل ملف الترجمة المجاور للفيديو تلقائياً'),
                value: s.autoLoadCompanionSub,
                onChanged: n.setAutoLoadCompanionSub,
              ),
              SwitchListTile(
                title: const Text('فحص صحة الترجمة تلقائياً عند الاستيراد'),
                value: s.autoHealthScan,
                onChanged: n.setAutoHealthScan,
              ),
              ListTile(
                title: const Text('ملف أداء التحليل الذكي'),
                subtitle: Text(
                  AiPerformanceProfile.values
                      .firstWhere(
                        (p) => p.name == s.aiPerformanceProfile,
                        orElse: () => AiPerformanceProfile.balanced,
                      )
                      .descriptionAr,
                  style: const TextStyle(fontSize: 11),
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
              const Divider(height: 16),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'مفاتيح ومصادر مواقع الترجمة (13 مزود)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
              ...SubtitleProviderId.values
                  .where((p) => _matches(p.displayName, p.descriptionAr))
                  .map((p) {
                final enabled = !s.disabledProviders.contains(p.name);
                final hasKey = !p.requiresKey || keys.containsKey(p);
                return ListTile(
                  dense: true,
                  leading: Checkbox(
                    value: enabled,
                    onChanged: (v) => n.toggleProviderEnabled(p.name, v ?? true),
                  ),
                  title: Text(p.displayName, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    p.requiresKey
                        ? (hasKey ? 'مفتاح محفوظ محلياً ✓' : p.descriptionAr)
                        : p.descriptionAr,
                    style: TextStyle(
                      fontSize: 10.5,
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
                );
              }),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: TextField(
                  controller: _addonUrlController,
                  onSubmitted: n.setCustomStremioAddonUrl,
                  decoration: InputDecoration(
                    labelText: 'رابط إضافة Stremio Subtitle مخصصة',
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
              ),
            ],
          ),

          // 6. General
          _mxCategoryCard(
            title: '6. عام والمظهر (General)',
            subtitle: 'السمة (داكن / AMOLED / فاتح)، اللغة، النسخ الاحتياطي',
            icon: Icons.settings_outlined,
            initiallyExpanded: _searchQuery.isNotEmpty,
            children: [
              ListTile(
                title: const Text('مظهر التطبيق'),
                trailing: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'dark', label: Text('داكن', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: 'amoled', label: Text('AMOLED', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: 'light', label: Text('فاتح', style: TextStyle(fontSize: 11))),
                  ],
                  selected: {s.themeVariant},
                  onSelectionChanged: (sel) => n.setThemeVariant(sel.first),
                ),
              ),
              ListTile(
                title: const Text('اتجاه الواجهة (RTL / LTR)'),
                trailing: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'ar', label: Text('عربي')),
                    ButtonSegment(value: 'en', label: Text('EN')),
                  ],
                  selected: {s.localeCode},
                  onSelectionChanged: (sel) => n.setLocaleCode(sel.first),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.backup_outlined, color: AppColors.accent),
                title: const Text('تصدير نسخة احتياطية كاملة (JSON)'),
                subtitle: const Text(
                  'تحفظ الأنماط، القوالب، هويات الشخصيات، قوائم التشغيل، والمكتبة.',
                ),
                onTap: _exportBackup,
              ),
              ListTile(
                leading: const Icon(Icons.model_training_rounded, color: AppColors.accentNeon),
                title: Text('حالة نموذج VelaColorNet v${rt.modelVersion}'),
                subtitle: Text(
                  'مُدرّب على ${rt.corpusCount} نمط ترجمة ملونة (${rt.trainingSampleCount} مثال) • '
                  'ΔE=${rt.heldOutDeltaE.toStringAsFixed(2)} • WCAG AA=${rt.heldOutWcagAaPct.toStringAsFixed(1)}%',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _mxCategoryCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
    bool initiallyExpanded = false,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppColors.accent, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        children: children,
      ),
    );
  }
}
