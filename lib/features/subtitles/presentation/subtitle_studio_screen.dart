import 'dart:io';

import 'package:ai/ai.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/preferences/settings_provider.dart';
import '../../../core/subtitles/subtitle_file_io.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import '../../../main.dart';
import 'subtitle_timeline_panel.dart';
import 'widgets/character_identity_panel.dart';
import 'widgets/subtitle_style_editor.dart';

/// Complete, unified Subtitle Intelligence Studio:
/// 1. التلوين والخطوط (Flagship Styling, Gradients, Fonts, Characters & Smart Adaptation)
/// 2. بحث المواقع (All subtitle providers: OpenSubtitles, SubDL, SubSource, Gestdown/Addic7ed, Wyzie, Jimaku, Custom Stremio Addon + Web Portals)
/// 3. الترجمة (Real multi-engine translator: Auto, Google Neural, MyMemory, LibreTranslate, Lingva, Gemini, OpenAI/Ollama, DeepL + Glossary + Quality Report)
/// 4. المحرر (Searchable interactive cue editor: edit, split, merge, add, delete, undo/redo)
/// 5. المزامنة (Offset, commit offset, FPS drift conversion, 2-point anchor sync)
/// 6. الصحة والتصدير (Health score + auto-repair + SDH cleanup + export SRT/VTT/Styled ASS/TXT)
class SubtitleStudioScreen extends ConsumerStatefulWidget {
  const SubtitleStudioScreen({super.key});

  @override
  ConsumerState<SubtitleStudioScreen> createState() =>
      _SubtitleStudioScreenState();
}

class _SubtitleStudioScreenState extends ConsumerState<SubtitleStudioScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Online search state
  final TextEditingController _searchQueryController = TextEditingController();
  final TextEditingController _imdbController = TextEditingController();
  final TextEditingController _seasonController = TextEditingController();
  final TextEditingController _episodeController = TextEditingController();
  String _searchLang = 'ar';
  bool _isSearchingOnline = false;
  MultiProviderSearchResponse? _searchResponse;
  String? _downloadingResultId;

  // Translation state
  TranslationEngineType _translationEngine = TranslationEngineType.autoBest;
  String _srcLang = 'auto';
  String _tgtLang = 'ar';
  bool _balanceLines = true;
  bool _polishArabic = true;
  bool _keepDualOriginal = true;
  final TextEditingController _transApiKeyController = TextEditingController();
  final TextEditingController _transEndpointController = TextEditingController();
  final TextEditingController _transModelController = TextEditingController();
  final TextEditingController _transEmailController = TextEditingController();
  final TextEditingController _glossarySrcController = TextEditingController();
  final TextEditingController _glossaryTgtController = TextEditingController();
  Map<String, String> _glossary = {};

  // Sync state
  VideoFpsStandard _srcFps = VideoFpsStandard.fps23976;
  VideoFpsStandard _dstFps = VideoFpsStandard.fps25000;
  final TextEditingController _subA1Ctrl = TextEditingController(text: '10000');
  final TextEditingController _vidA1Ctrl = TextEditingController(text: '10000');
  final TextEditingController _subA2Ctrl = TextEditingController(text: '300000');
  final TextEditingController _vidA2Ctrl = TextEditingController(text: '305000');

  // Editor search
  final TextEditingController _editorSearchCtrl = TextEditingController();
  String _editorFilter = '';

  @override
  void initState() {
    super.initState();
    final initial = ref.read(studioInitialTabProvider);
    _tabController = TabController(
      length: 7,
      vsync: this,
      initialIndex: initial.clamp(0, 6),
    );
    _loadTranslationDefaults();
  }

  void _loadTranslationDefaults() {
    try {
      final prefs = ref.read(appPreferencesProvider);
      final cfg = prefs.loadTranslationConfig();
      _translationEngine = cfg.engine;
      _tgtLang = cfg.targetLanguage;
      _transApiKeyController.text = cfg.apiKey ?? '';
      _transEndpointController.text = cfg.customEndpointUrl ?? '';
      _transModelController.text = cfg.modelName ?? '';
      _transEmailController.text = cfg.myMemoryEmail ?? '';
      _glossary = Map<String, String>.from(cfg.glossary);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchQueryController.dispose();
    _imdbController.dispose();
    _seasonController.dispose();
    _episodeController.dispose();
    _transApiKeyController.dispose();
    _transEndpointController.dispose();
    _transModelController.dispose();
    _transEmailController.dispose();
    _glossarySrcController.dispose();
    _glossaryTgtController.dispose();
    _subA1Ctrl.dispose();
    _vidA1Ctrl.dispose();
    _subA2Ctrl.dispose();
    _vidA2Ctrl.dispose();
    _editorSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickSubtitleFile({bool asSecondary = false}) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: SubtitleFileIo.supportedExtensions,
    );
    if (files.isEmpty || files.first.path == null) return;
    final path = files.first.path!;

    if (asSecondary) {
      final loaded = await SubtitleFileIo.readSubtitleFile(path);
      if (loaded != null && mounted) {
        ref
            .read(subtitleWorkspaceProvider.notifier)
            .loadSecondaryContent(loaded.content, fileName: loaded.fileName);
        _showSnack('تم تحميل الترجمة الثانوية: ${loaded.fileName}');
      }
      return;
    }

    final ok = await ref
        .read(subtitleWorkspaceProvider.notifier)
        .loadFromFilePath(path);
    if (mounted) {
      final ws = ref.read(subtitleWorkspaceProvider);
      if (ok) {
        _showSnack(
          'تم تحميل ${ws.fileName} (${ws.cues.length} سطر • ${ws.encodingName})',
        );
      } else {
        _showSnack(ws.lastError ?? 'تعذّر قراءة الملف', isError: true);
      }
    }
  }

  Future<void> _runOnlineSearch() async {
    final rawQuery = _searchQueryController.text.trim();
    final rawImdb = _imdbController.text.trim();
    if (rawQuery.isEmpty && rawImdb.isEmpty) {
      _showSnack('أدخل اسم الفيلم/المسلسل أو معرّف IMDb', isError: true);
      return;
    }

    setState(() => _isSearchingOnline = true);
    try {
      final parsed = MediaFilenameParser.parse(rawQuery);
      final query = SubtitleSearchQuery(
        query: parsed.cleanTitle.isNotEmpty ? parsed.cleanTitle : rawQuery,
        language: _searchLang,
        imdbId: rawImdb.isNotEmpty ? rawImdb : null,
        year: parsed.year,
        season: int.tryParse(_seasonController.text.trim()) ?? parsed.season,
        episode: int.tryParse(_episodeController.text.trim()) ?? parsed.episode,
      );

      final repo = ref.read(subtitleOnlineRepositoryProvider);
      final keys = ref.read(subtitleProviderKeysProvider);
      final settings = ref.read(appSettingsProvider);

      final enabled = SubtitleProviderId.values
          .where((id) => !settings.disabledProviders.contains(id.name))
          .toSet();

      final response = await repo.searchAll(
        query: query,
        apiKeys: keys,
        customStremioAddonUrl: settings.customStremioAddonUrl,
        enabledProviders: enabled,
      );
      if (mounted) {
        setState(() => _searchResponse = response);
      }
    } catch (e) {
      _showSnack('فشل البحث: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSearchingOnline = false);
    }
  }

  Future<void> _downloadOnlineSubtitle(SubtitleSearchResult result) async {
    if (result.isWebPortalOnly) {
      await Clipboard.setData(ClipboardData(text: result.downloadUrl));
      _showSnack(
        'تم نسخ رابط ${result.provider.displayName} — افتحه في المتصفح ثم استورد الملف هنا.',
      );
      return;
    }

    setState(() => _downloadingResultId = result.id);
    try {
      final repo = ref.read(subtitleOnlineRepositoryProvider);
      final keys = ref.read(subtitleProviderKeysProvider);
      final files = await repo.downloadAndExtract(
        result: result,
        apiKeys: keys,
      );
      if (!mounted) return;
      final selected = files.first;
      ref.read(subtitleWorkspaceProvider.notifier).loadContent(
            selected.content,
            fileName: selected.fileName,
            encodingName: selected.encodingName,
          );
      _showSnack(
        'تم استيراد ${selected.fileName} (${selected.encodingName}) بنجاح!',
      );
    } catch (e) {
      _showSnack('تعذّر تحميل الترجمة: $e', isError: true);
    } finally {
      if (mounted) setState(() => _downloadingResultId = null);
    }
  }

  Future<void> _runTranslation() async {
    final ws = ref.read(subtitleWorkspaceProvider);
    if (!ws.hasCues) {
      _showSnack('حمّل ملف ترجمة أولاً قبل بدء التحويل', isError: true);
      return;
    }

    try {
      await ref.read(appPreferencesProvider).saveTranslationSettings(
            engine: _translationEngine,
            targetLanguage: _tgtLang,
            apiKey: _transApiKeyController.text,
            customEndpoint: _transEndpointController.text,
            modelName: _transModelController.text,
            myMemoryEmail: _transEmailController.text,
            glossary: _glossary,
          );
    } catch (_) {}

    final config = TranslationConfig(
      engine: _translationEngine,
      sourceLanguage: _srcLang,
      targetLanguage: _tgtLang,
      polishArabicPunctuation: _polishArabic,
      balanceLines: _balanceLines,
      preserveOriginalForDual: _keepDualOriginal,
      glossary: _glossary,
      apiKey: _transApiKeyController.text.trim(),
      customEndpointUrl: _transEndpointController.text.trim(),
      modelName: _transModelController.text.trim().isEmpty
          ? null
          : _transModelController.text.trim(),
      myMemoryEmail: _transEmailController.text.trim(),
    );

    final res = await ref
        .read(subtitleWorkspaceProvider.notifier)
        .translateCurrentSubtitle(config);
    if (!mounted || res == null) return;

    if (res.wasCancelled) {
      _showSnack('تم إيقاف الترجمة.');
    } else if (res.qualityReport.translatedCount > 0) {
      _showSnack(
        'تمت ترجمة ${res.qualityReport.translatedCount}/${res.qualityReport.totalCues} سطر • دقة ${res.qualityReport.score}%',
      );
    } else {
      _showSnack(
        res.qualityReport.warnings.isNotEmpty
            ? res.qualityReport.warnings.first
            : 'لم تتم ترجمة الأسطر — تحقق من الاتصال أو مفتاح المحرك.',
        isError: true,
      );
    }
  }

  Future<void> _exportSubtitle(String format) async {
    final ws = ref.read(subtitleWorkspaceProvider);
    if (!ws.hasCues) {
      _showSnack('لا يوجد ملف ترجمة محمّل للتصدير', isError: true);
      return;
    }
    final content =
        ref.read(subtitleWorkspaceProvider.notifier).exportAs(format);
    final file = await SubtitleFileIo.saveExportedSubtitle(
      content: content,
      suggestedName: '${ws.fileName ?? 'vela_subtitle'}_vela',
      extension: format,
    );
    _showSnack('تم التصدير بنجاح: ${file.path}');
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.error : AppColors.surfaceElevated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(subtitleWorkspaceProvider);
    final externalTab = ref.watch(studioInitialTabProvider);
    if (externalTab != _tabController.index && externalTab >= 0 && externalTab < 7) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tabController.index != externalTab) {
          _tabController.animateTo(externalTab);
        }
      });
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'استوديو الترجمة الذكي',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(
              ws.hasCues
                  ? '${ws.fileName ?? 'ملف ترجمة'} • ${ws.cues.length} سطر • صحة ${ws.healthReport.overallScore}%'
                  : 'التلوين • الخطوط • التكيف الذكي • بحث المواقع • الترجمة',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'تراجع',
            icon: Icon(
              Icons.undo_rounded,
              color: ws.canUndo ? AppColors.accent : Colors.white24,
            ),
            onPressed: ws.canUndo
                ? () => ref.read(subtitleWorkspaceProvider.notifier).undo()
                : null,
          ),
          IconButton(
            tooltip: 'إعادة',
            icon: Icon(
              Icons.redo_rounded,
              color: ws.canRedo ? AppColors.accent : Colors.white24,
            ),
            onPressed: ws.canRedo
                ? () => ref.read(subtitleWorkspaceProvider.notifier).redo()
                : null,
          ),
          IconButton(
            tooltip: 'فتح ملف ترجمة محلي (SRT/ASS/VTT/SUB/ZIP)',
            icon: const Icon(Icons.folder_open_rounded, color: AppColors.accent),
            onPressed: () => _pickSubtitleFile(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: AppColors.accent,
          labelColor: AppColors.accent,
          unselectedLabelColor: AppColors.textSecondary,
          onTap: (idx) =>
              ref.read(studioInitialTabProvider.notifier).state = idx,
          tabs: const [
            Tab(icon: Icon(Icons.palette_outlined, size: 18), text: 'التلوين والخطوط'),
            Tab(icon: Icon(Icons.face_retouching_natural, size: 18), text: 'هويات الشخصيات'),
            Tab(icon: Icon(Icons.travel_explore_rounded, size: 18), text: 'بحث المواقع'),
            Tab(icon: Icon(Icons.translate_rounded, size: 18), text: 'ترجمة فورية'),
            Tab(icon: Icon(Icons.edit_note_rounded, size: 18), text: 'المحرر'),
            Tab(icon: Icon(Icons.sync_rounded, size: 18), text: 'المزامنة'),
            Tab(icon: Icon(Icons.verified_outlined, size: 18), text: 'الصحة والتصدير'),
          ],
        ),
      ),
      body: Column(
        children: [
          const SubtitleScenePreviewBanner(height: 140),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                const SubtitleStyleEditor(),
                const CharacterIdentityPanel(),
                _buildOnlineSearchTab(),
                _buildTranslatorTab(ws),
                _buildEditorTab(ws),
                _buildSyncTab(ws),
                _buildHealthAndExportTab(ws),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Tab 2: Multi-Site Subtitle Search ───
  Widget _buildOnlineSearchTab() {
    final keys = ref.watch(subtitleProviderKeysProvider);
    final configuredCount = keys.length + 2; // + OpenSubtitles Stremio + Gestdown

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.public, color: AppColors.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'بحث شامل في ${SubtitleProviderId.values.length} موقع وبوابة ترجمة',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$configuredCount API جاهزة',
                      style: const TextStyle(
                        color: AppColors.success,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchQueryController,
                onSubmitted: (_) => _runOnlineSearch(),
                decoration: InputDecoration(
                  labelText: 'اسم الفيلم / المسلسل / الأنمي',
                  hintText: 'مثال: Attack on Titan S04E01 أو Interstellar 2014',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _imdbController,
                      decoration: InputDecoration(
                        labelText: 'IMDb (اختياري)',
                        hintText: 'tt0816692',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _seasonController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'موسم',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _episodeController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'حلقة',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _searchLang,
                      dropdownColor: AppColors.surface,
                      decoration: InputDecoration(
                        labelText: 'لغة الترجمة',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                      items: SubtitleLanguage.all
                          .take(15)
                          .map(
                            (l) => DropdownMenuItem(
                              value: l.code.split('-').first,
                              child: Text('${l.nameAr} (${l.nativeName})'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _searchLang = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isSearchingOnline
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.search_rounded),
                    label: const Text('بحث الكل'),
                    onPressed: _isSearchingOnline ? null : _runOnlineSearch,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Provider Status Chips
        if (_searchResponse != null) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _searchResponse!.statuses.map((st) {
              final c = st.success ? AppColors.success : AppColors.warning;
              return Tooltip(
                message: st.message ?? '',
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: c.withValues(alpha: 0.14),
                  side: BorderSide(color: c.withValues(alpha: 0.4)),
                  label: Text(
                    '${st.provider.displayName.split('(').first.trim()}: ${st.count}',
                    style: TextStyle(fontSize: 10.5, color: c),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          ..._searchResponse!.results.map((r) {
            final isBusy = _downloadingResultId == r.id;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: r.isWebPortalOnly
                      ? AppColors.violet.withValues(alpha: 0.2)
                      : AppColors.primary.withValues(alpha: 0.22),
                  child: Icon(
                    r.isWebPortalOnly
                        ? Icons.open_in_new_rounded
                        : (r.hashMatched
                            ? Icons.verified_rounded
                            : Icons.subtitles_rounded),
                    color: r.isWebPortalOnly
                        ? AppColors.violet
                        : (r.hashMatched ? AppColors.success : AppColors.accent),
                    size: 19,
                  ),
                ),
                title: Text(
                  r.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                subtitle: Text(
                  '${r.provider.displayName} • ${r.format.toUpperCase()} • ${r.releaseName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
                trailing: isBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : FilledButton.tonal(
                        onPressed: () => _downloadOnlineSubtitle(r),
                        child: Text(r.isWebPortalOnly ? 'نسخ الرابط' : 'تحميل'),
                      ),
              ),
            );
          }),
        ] else ...[
          const Text(
            'المواقع والخدمات المدمجة في التطبيق',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
          ),
          const SizedBox(height: 8),
          ...SubtitleProviderId.values.map((p) {
            final hasKey = !p.requiresKey || keys.containsKey(p);
            return Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: Icon(
                  p.isDirectApi ? Icons.api_rounded : Icons.language_rounded,
                  color: hasKey ? AppColors.accent : AppColors.textMuted,
                ),
                title: Text(p.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  p.descriptionAr,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (hasKey ? AppColors.success : AppColors.warning)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    p.isDirectApi
                        ? (hasKey ? 'جاهز' : 'يحتاج مفتاح')
                        : 'بوابة ويب',
                    style: TextStyle(
                      fontSize: 10,
                      color: hasKey ? AppColors.success : AppColors.warning,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: const Icon(Icons.key_rounded),
            label: const Text('إدارة مفاتيح مواقع الترجمة وإضافة Stremio من الإعدادات'),
            onPressed: () =>
                ref.read(mainShellTabProvider.notifier).state = 4,
          ),
        ],
      ],
    );
  }

  // ─── Tab 3: High-Accuracy Multi-Engine Translation ───
  Widget _buildTranslatorTab(SubtitleWorkspaceState ws) {
    final progress = ws.translationProgress;
    final lastReport = ws.lastTranslationReport;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.translate_rounded, color: AppColors.accent),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'محرك تحويل لغة الترجمة عالي الدقة',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'يحافظ بنسبة 100% على التوقيتات، عدد الأسطر، وسوم التنسيق (HTML/ASS)، وأسماء الشخصيات والـ Glossary.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _srcLang,
                      isExpanded: true,
                      dropdownColor: AppColors.surface,
                      decoration: InputDecoration(
                        labelText: 'من لغة',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'auto',
                          child: Text('كشف تلقائي (Auto)'),
                        ),
                        ...SubtitleLanguage.all.map(
                          (l) => DropdownMenuItem(
                            value: l.code,
                            child: Text('${l.nameAr} (${l.code})'),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _srcLang = v);
                      },
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_back_rounded, color: AppColors.accent),
                  ),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _tgtLang,
                      isExpanded: true,
                      dropdownColor: AppColors.surface,
                      decoration: InputDecoration(
                        labelText: 'إلى لغة',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      items: SubtitleLanguage.all
                          .map(
                            (l) => DropdownMenuItem(
                              value: l.code,
                              child: Text('${l.nameAr} (${l.code})'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _tgtLang = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<TranslationEngineType>(
                initialValue: _translationEngine,
                isExpanded: true,
                dropdownColor: AppColors.surface,
                decoration: InputDecoration(
                  labelText: 'محرك الترجمة',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: TranslationEngineType.values
                    .map(
                      (e) => DropdownMenuItem(
                        value: e,
                        child: Text(
                          '${e.displayName}${e.requiresKey ? ' (مفتاحك الخاص)' : ''}',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _translationEngine = v);
                },
              ),
              const SizedBox(height: 6),
              Text(
                _translationEngine.descriptionAr,
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),

              if (_translationEngine.requiresKey ||
                  _translationEngine == TranslationEngineType.libreTranslate ||
                  _translationEngine == TranslationEngineType.lingva) ...[
                const SizedBox(height: 10),
                if (_translationEngine.requiresKey ||
                    _translationEngine == TranslationEngineType.libreTranslate)
                  TextField(
                    controller: _transApiKeyController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'مفتاح API (يحفظ محلياً على جهازك فقط)',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                if (_translationEngine == TranslationEngineType.openAiCompatible ||
                    _translationEngine == TranslationEngineType.libreTranslate ||
                    _translationEngine == TranslationEngineType.lingva) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _transEndpointController,
                    decoration: InputDecoration(
                      labelText: 'رابط الخادم (Endpoint اختياري)',
                      hintText: _translationEngine == TranslationEngineType.libreTranslate
                          ? 'http://127.0.0.1:5000'
                          : 'https://api.openai.com/v1/chat/completions',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
                if (_translationEngine == TranslationEngineType.gemini ||
                    _translationEngine == TranslationEngineType.openAiCompatible) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _transModelController,
                    decoration: InputDecoration(
                      labelText: 'اسم النموذج (Model اختياري)',
                      hintText: _translationEngine == TranslationEngineType.gemini
                          ? 'gemini-2.5-flash'
                          : 'gpt-4o-mini',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ],
              if (_translationEngine == TranslationEngineType.myMemory) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _transEmailController,
                  decoration: InputDecoration(
                    labelText: 'بريد إلكتروني لرفع الحد اليومي لـ MyMemory (اختياري)',
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تهذيب علامات الترقيم العربية (، ؟ ؛)'),
                value: _polishArabic,
                onChanged: (v) => setState(() => _polishArabic = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('موازنة الأسطر الطويلة تلقائياً'),
                value: _balanceLines,
                onChanged: (v) => setState(() => _balanceLines = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الاحتفاظ بالنص الأصلي للترجمة الثنائية'),
                value: _keepDualOriginal,
                onChanged: (v) => setState(() => _keepDualOriginal = v),
              ),
              const SizedBox(height: 10),

              if (ws.isTranslating && progress != null) ...[
                LinearProgressIndicator(
                  value: progress.fraction,
                  backgroundColor: Colors.white12,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 8),
                Text(
                  '${progress.percent}% • ${progress.completed}/${progress.total} • ${progress.activeEngineName}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.accent),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.stop_circle_outlined, color: AppColors.error),
                  label: const Text('إيقاف مؤقت'),
                  onPressed: () => ref
                      .read(subtitleWorkspaceProvider.notifier)
                      .cancelTranslation(),
                ),
              ] else
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.auto_fix_high_rounded),
                  label: Text(
                    ws.hasCues
                        ? 'ترجمة ${ws.cues.length} سطر بدقة عالية'
                        : 'حمّل ملف ترجمة أولاً',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: _runTranslation,
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Quality Validation Report
        if (lastReport != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (lastReport.score >= 85
                      ? AppColors.success
                      : AppColors.warning)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: (lastReport.score >= 85
                        ? AppColors.success
                        : AppColors.warning)
                    .withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تقرير جودة الترجمة: ${lastReport.score}% (${ws.lastTranslationEngines ?? ''})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'تمت ترجمة: ${lastReport.translatedCount} • تعذّرت: ${lastReport.failedCount} • وسوم محفوظة: ${lastReport.preservedTagsCount} • مصطلحات مسرد: ${lastReport.preservedGlossaryCount}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                for (final w in lastReport.warnings)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '• $w',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.warning),
                    ),
                  ),
              ],
            ),
          ),

        const SizedBox(height: 14),
        // Glossary Manager
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مسرد المصطلحات الثابتة (Glossary)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              const SizedBox(height: 4),
              const Text(
                'أسماء الشخصيات والتقنيات التي يجب ترجمتها دائماً بنفس الصيغة.',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _glossarySrcController,
                      decoration: InputDecoration(
                        hintText: 'الأصل (مثال: Eren)',
                        filled: true,
                        fillColor: AppColors.surface,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _glossaryTgtController,
                      decoration: InputDecoration(
                        hintText: 'المقابل (مثال: إيرين)',
                        filled: true,
                        fillColor: AppColors.surface,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      final k = _glossarySrcController.text.trim();
                      final v = _glossaryTgtController.text.trim();
                      if (k.isEmpty || v.isEmpty) return;
                      setState(() {
                        _glossary[k] = v;
                      });
                      _glossarySrcController.clear();
                      _glossaryTgtController.clear();
                    },
                  ),
                ],
              ),
              if (_glossary.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _glossary.entries
                      .map(
                        (e) => Chip(
                          label: Text('${e.key} → ${e.value}'),
                          onDeleted: () => setState(() => _glossary.remove(e.key)),
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.layers_outlined),
          label: Text(
            ws.secondaryFileName != null
                ? 'ترجمة ثانوية محمّلة: ${ws.secondaryFileName}'
                : 'تحميل ملف ترجمة ثانٍ للعرض الثنائي المتزامن',
          ),
          onPressed: () => _pickSubtitleFile(asSecondary: true),
        ),
      ],
    );
  }

  // ─── Tab 4: Interactive Cue Editor ───
  Widget _buildEditorTab(SubtitleWorkspaceState ws) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _editorSearchCtrl,
                  onChanged: (v) => setState(() => _editorFilter = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'ابحث داخل أسطر الترجمة أو اسم المتحدث...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    filled: true,
                    fillColor: AppColors.surfaceVariant,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'إضافة سطر جديد',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _showAddCueDialog(),
              ),
            ],
          ),
        ),
        Expanded(
          child: SubtitleTimelinePanel(filterQuery: _editorFilter),
        ),
      ],
    );
  }

  Future<void> _showAddCueDialog() async {
    final textCtrl = TextEditingController();
    final speakerCtrl = TextEditingController();
    final startCtrl = TextEditingController(text: '0');
    final endCtrl = TextEditingController(text: '3000');
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة سطر ترجمة جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: textCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'نص الترجمة'),
            ),
            TextField(
              controller: speakerCtrl,
              decoration: const InputDecoration(labelText: 'المتحدث (اختياري)'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: startCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'البداية (ms)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: endCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'النهاية (ms)'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (save == true && textCtrl.text.trim().isNotEmpty) {
      ref.read(subtitleWorkspaceProvider.notifier).addCue(
            startMs: int.tryParse(startCtrl.text.trim()) ?? 0,
            endMs: int.tryParse(endCtrl.text.trim()) ?? 3000,
            text: textCtrl.text.trim(),
            speakerName: speakerCtrl.text.trim().isEmpty
                ? null
                : speakerCtrl.text.trim(),
          );
    }
  }

  // ─── Tab 5: Sync & Drift Studio ───
  Widget _buildSyncTab(SubtitleWorkspaceState ws) {
    final offsetMs = ws.offset.inMilliseconds;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Live Offset
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'إزاحة التوقيت المباشرة (Global Offset)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    '${offsetMs >= 0 ? '+' : ''}$offsetMs ms',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accent,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final d in [-1000, -500, -100, 100, 500, 1000])
                      OutlinedButton(
                        onPressed: () => ref
                            .read(subtitleWorkspaceProvider.notifier)
                            .adjustOffset(Duration(milliseconds: d)),
                        child: Text('${d > 0 ? '+' : ''}${d}ms'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => ref
                            .read(subtitleWorkspaceProvider.notifier)
                            .resetOffset(),
                        child: const Text('تصفير (0ms)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: ws.hasCues && offsetMs != 0
                            ? () {
                                ref
                                    .read(subtitleWorkspaceProvider.notifier)
                                    .commitGlobalOffsetToCues();
                                _showSnack('تم دمج الإزاحة داخل التوقيتات.');
                              }
                            : null,
                        child: const Text('تثبيت داخل الملف'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. FPS Drift Conversion
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تصحيح انجراف معدل الإطارات (FPS Drift)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<VideoFpsStandard>(
                        initialValue: _srcFps,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'من'),
                        items: VideoFpsStandard.values
                            .map((f) => DropdownMenuItem(
                                  value: f,
                                  child: Text('${f.rate} fps'),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _srcFps = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<VideoFpsStandard>(
                        initialValue: _dstFps,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'إلى'),
                        items: VideoFpsStandard.values
                            .map((f) => DropdownMenuItem(
                                  value: f,
                                  child: Text('${f.rate} fps'),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _dstFps = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.speed_rounded),
                  label: const Text('تطبيق تحويل FPS'),
                  onPressed: ws.hasCues
                      ? () {
                          ref
                              .read(subtitleWorkspaceProvider.notifier)
                              .applyFpsDriftConversion(
                                sourceFps: _srcFps,
                                targetFps: _dstFps,
                              );
                          _showSnack('تم تطبيق تحويل FPS بنجاح.');
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. 2-Point Anchor Sync
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'مزامنة نقطتي ارتكاز خطية (2-Point Anchor)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subA1Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'ترجمة 1 (ms)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _vidA1Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'فيديو 1 (ms)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subA2Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'ترجمة 2 (ms)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _vidA2Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'فيديو 2 (ms)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.linear_scale_rounded),
                  label: const Text('تطبيق مواءمة النقطتين'),
                  onPressed: ws.hasCues
                      ? () {
                          ref
                              .read(subtitleWorkspaceProvider.notifier)
                              .applyTwoPointAnchorSync(
                                subA1Ms: int.tryParse(_subA1Ctrl.text) ?? 0,
                                vidA1Ms: int.tryParse(_vidA1Ctrl.text) ?? 0,
                                subA2Ms: int.tryParse(_subA2Ctrl.text) ?? 1000,
                                vidA2Ms: int.tryParse(_vidA2Ctrl.text) ?? 1000,
                              );
                          _showSnack('تمت المزامنة الخطية بنجاح.');
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── Tab 6: Health Repair, SDH Cleanup & Export ───
  Widget _buildHealthAndExportTab(SubtitleWorkspaceState ws) {
    final report = ws.healthReport;
    final scoreColor = report.overallScore >= 85
        ? AppColors.success
        : (report.overallScore >= 60 ? AppColors.warning : AppColors.error);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scoreColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${report.overallScore}/100',
                        style: TextStyle(
                          color: scoreColor,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'تقييم صحة الترجمة الحقيقي',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'إجمالي الأسطر: ${report.totalCues} • تداخل: ${report.overlappingCuesCount} • ومضات: ${report.shortFlashCount} • ترميز تالف: ${report.brokenEncodingCount}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (report.issuesSummary.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final issue in report.issuesSummary)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(issue, style: const TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.auto_fix_high),
                        label: const Text('إصلاح التوقيتات'),
                        onPressed: ws.hasCues
                            ? () {
                                ref
                                    .read(subtitleWorkspaceProvider.notifier)
                                    .runAutoRepair();
                                _showSnack('تم إصلاح جميع المشكلات الزمنية.');
                              }
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.cleaning_services_outlined),
                        label: const Text('تنظيف SDH'),
                        onPressed: ws.hasCues
                            ? () {
                                final res = ref
                                    .read(subtitleWorkspaceProvider.notifier)
                                    .runCleanup();
                                if (res != null) {
                                  _showSnack(
                                    'تم حذف ${res.removedMusicCuesCount} رمز موسيقى و${res.cleanedSdhTagsCount} مؤثر.',
                                  );
                                }
                              }
                            : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تصدير الترجمة (مع حفظ الألوان والخطوط)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 6),
                Text(
                  'صيغة ASS الملوّنة تحفظ خطك، لونك، الحدود، الظل، وألوان كل شخصية بالكامل (${Platform.operatingSystem}).',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.black,
                      ),
                      icon: const Icon(Icons.palette_outlined),
                      label: const Text('تصدير ASS ملوّن'),
                      onPressed: () => _exportSubtitle('ass'),
                    ),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.subtitles_outlined),
                      label: const Text('تصدير SRT'),
                      onPressed: () => _exportSubtitle('srt'),
                    ),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.code_rounded),
                      label: const Text('تصدير WebVTT'),
                      onPressed: () => _exportSubtitle('vtt'),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.article_outlined),
                      label: const Text('نص TXT'),
                      onPressed: () => _exportSubtitle('txt'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
