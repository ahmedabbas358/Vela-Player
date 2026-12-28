import 'package:ai/ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ai/realtime_coloring_provider.dart';
import '../../../../core/characters/character_repository.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/subtitles/subtitle_providers.dart';
import '../../../subtitles/presentation/widgets/color_picker_dialog.dart';
import '../../../subtitles/presentation/widgets/subtitle_font_helper.dart';

/// Instant Real-Time AI Speaking-Character Coloring Control Sheet.
/// Accessible in 1 tap from the Player top bar AI pill, quick-action strip,
/// Subtitle Studio, and Settings — zero image upload required!
class RealtimeAiColoringSheet extends ConsumerWidget {
  final VoidCallback? onAnalyzeNow;

  const RealtimeAiColoringSheet({super.key, this.onAnalyzeNow});

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onAnalyzeNow,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RealtimeAiColoringSheet(onAnalyzeNow: onAnalyzeNow),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final maxH = MediaQuery.of(context).size.height * 0.86;
    return Container(
      height: maxH,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: const Border(top: BorderSide(color: AppColors.glassBorder)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 4),
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    gradient: AppColors.brandGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'التلوين اللحظي التلقائي (Vela ColorNet AI)',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: RealtimeAiColoringControls(
              scrollable: true,
              onAnalyzeNow: onAnalyzeNow,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable control center embedded inside RealtimeAiColoringSheet & CharacterIdentityPanel.
class RealtimeAiColoringControls extends ConsumerWidget {
  final bool scrollable;
  final VoidCallback? onAnalyzeNow;

  const RealtimeAiColoringControls({
    super.key,
    this.scrollable = false,
    this.onAnalyzeNow,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rt = ref.watch(realtimeColoringProvider);
    final notifier = ref.read(realtimeColoringProvider.notifier);
    final cfg = rt.config;
    final subState = ref.watch(subtitleWorkspaceProvider);
    final charRepo = ref.read(characterRepositoryProvider.notifier);
    final allChars = ref.watch(characterRepositoryProvider);

    final samplePred = (!rt.hasLivePrediction && cfg.enabled)
        ? notifier.previewForPigments(
            hairArgb: 0xFFE11D48,
            eyeArgb: 0xFF38BDF8,
            sceneBgArgb: 0xFF10131C,
          )
        : null;
    final previewPrimary = rt.hasLivePrediction
        ? Color(rt.livePrimaryArgb)
        : (samplePred != null
            ? Color(samplePred.primaryArgb)
            : const Color(0xFF7DD3FC));
    final previewOutline = cfg.coloredOutlineEnabled
        ? (rt.hasLivePrediction
            ? Color(rt.liveOutlineArgb)
            : (samplePred != null
                ? Color(samplePred.outlineArgb)
                : const Color(0xFF0A0D14)))
        : const Color(0xFF0A0D14);
    final previewOutlineWidth = rt.hasLivePrediction
        ? rt.liveOutlineWidth
        : (samplePred?.outlineWidth ?? 2.6);
    final previewBg = rt.hasLivePrediction
        ? Color(rt.liveSceneBgArgb)
        : const Color(0xFF10131C);
    final previewHair =
        rt.hasLivePrediction ? Color(rt.liveHairArgb) : const Color(0xFFE11D48);
    final previewEye =
        rt.hasLivePrediction ? Color(rt.liveEyeArgb) : const Color(0xFF38BDF8);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Master Auto Toggle Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cfg.enabled
                ? AppColors.primary.withValues(alpha: 0.16)
                : AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: cfg.enabled
                  ? AppColors.accent.withValues(alpha: 0.55)
                  : AppColors.hairline,
            ),
          ),
          child: Row(
            children: [
              Icon(
                cfg.enabled
                    ? Icons.bolt_rounded
                    : Icons.pause_circle_outline_rounded,
                color: cfg.enabled ? AppColors.accent : AppColors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تلوين لحظي تلقائي حسب الشخصية المتحدثة',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      cfg.enabled
                          ? 'يعمل فوراً أثناء التشغيل من لون الشعر/العين دون رفع أي صورة'
                          : 'متوقف — اضغط لتفعيل التلوين التلقائي الفوري',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: cfg.enabled,
                onChanged: (v) => notifier.updateConfig(cfg.copyWith(enabled: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Live Status & Model Preview Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: previewBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _badge(
                    'VelaColorNet v${rt.modelVersion} • ${rt.corpusCount} نمط ملون',
                    AppColors.primaryLight,
                  ),
                  if (rt.hasLivePrediction)
                    _badge(
                      'ثقة ${(rt.confidence * 100).round()}% • ${rt.lastLatencyMs.toStringAsFixed(1)}ms',
                      AppColors.accentNeon,
                    ),
                  if (rt.hasLivePrediction || samplePred != null)
                    _badge(
                      'تباين ${(rt.hasLivePrediction ? rt.contrastRatio : samplePred!.contrastRatio).toStringAsFixed(1)}:1',
                      (rt.hasLivePrediction
                                  ? rt.contrastRatio
                                  : samplePred!.contrastRatio) >=
                              4.5
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                  _badge(
                    'المصدر: ${rt.captureSource.labelAr}',
                    rt.captureSource == FrameCaptureSource.none
                        ? AppColors.textMuted
                        : AppColors.accent,
                  ),
                  _badge(
                    'ΔE ${rt.heldOutDeltaE.toStringAsFixed(2)} • WCAG ${rt.heldOutWcagAaPct.toStringAsFixed(0)}%',
                    AppColors.primaryLight,
                  ),
                  if (rt.candidateCount > 0)
                    _badge(
                      'المكتشفين: ${rt.candidateCount}',
                      AppColors.amberHighlight,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      subState.activeCue?.text ??
                          'سأواصل التقدم مهما حدث!',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SubtitleFontHelper.resolve(
                        subState.style.fontFamily,
                        baseStyle: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          foreground: Paint()
                            ..style = PaintingStyle.stroke
                            ..strokeWidth = (previewOutlineWidth * 1.9).clamp(2.5, 8.0)
                            ..strokeJoin = StrokeJoin.round
                            ..color = previewOutline,
                        ),
                      ),
                    ),
                    Text(
                      subState.activeCue?.text ??
                          'سأواصل التقدم مهما حدث!',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SubtitleFontHelper.resolve(
                        subState.style.fontFamily,
                        baseStyle: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: previewPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _swatchPill('شعر', previewHair),
                  _swatchPill('عين', previewEye),
                  if (rt.hasHeterochromia)
                    _swatchPill('عين 2', Color(rt.liveSecondaryEyeArgb!)),
                  _swatchPill('خلفية', previewBg),
                  _swatchPill('الناتج', previewPrimary),
                ],
              ),
              if (rt.framesAnalyzed > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'الإطارات المحلّلة: ${rt.framesAnalyzed} • '
                  'الاستراتيجية: ${rt.predictedStrategy.labelAr}'
                  '${rt.matchedCharacterName != null ? ' • المتحدث: ${rt.matchedCharacterName}' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (onAnalyzeNow != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.center,
                  child: FilledButton.tonalIcon(
                    onPressed: onAnalyzeNow,
                    icon: const Icon(Icons.camera_enhance_rounded, size: 16),
                    label: const Text(
                      'تحليل الإطار الآن',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Quick AI Presets
        const Text(
          'قوالب ذكاء سريعة (AI Presets)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ActionChip(
              avatar: const Icon(Icons.face_retouching_natural_rounded, size: 15),
              label: const Text('أنمي شعر', style: TextStyle(fontSize: 11.5)),
              onPressed: () =>
                  notifier.applyPreset(RealtimeColoringConfig.animeExactHair),
            ),
            ActionChip(
              avatar: const Icon(Icons.visibility_rounded, size: 15),
              label: const Text('أنمي عين', style: TextStyle(fontSize: 11.5)),
              onPressed: () =>
                  notifier.applyPreset(RealtimeColoringConfig.animeExactEye),
            ),
            ActionChip(
              avatar: const Icon(Icons.auto_awesome_rounded, size: 15),
              label: const Text('فانسب مزدوج', style: TextStyle(fontSize: 11.5)),
              onPressed: () =>
                  notifier.applyPreset(RealtimeColoringConfig.fansubCinema),
            ),
            ActionChip(
              avatar: const Icon(Icons.battery_saver_rounded, size: 15),
              label: const Text('توفير طاقة', style: TextStyle(fontSize: 11.5)),
              onPressed: () =>
                  notifier.applyPreset(RealtimeColoringConfig.batterySaver),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 3. Mode Selector (Auto AI / Exact Hair / Exact Eye / Fansub Dual / Blend)
        const Text(
          'مصدر اللون اللحظي',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: RealtimeColorMode.values.map((m) {
            final selected = cfg.mode == m;
            return ChoiceChip(
              label: Text(m.labelAr),
              selected: selected,
              selectedColor: AppColors.primary,
              backgroundColor: AppColors.surfaceVariant,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppColors.textSecondary,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                fontSize: 12,
              ),
              onSelected: (_) => notifier.setMode(m),
            );
          }).toList(),
        ),
        const SizedBox(height: 4),
        Text(
          cfg.mode.descriptionAr,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),

        if (cfg.mode == RealtimeColorMode.hairEyeBlend) ...[
          const SizedBox(height: 10),
          Text(
            'التوازن بين العين والشعر: ${(cfg.hairEyeBlend * 100).round()}% شعر',
            style: const TextStyle(fontSize: 12),
          ),
          Slider(
            value: cfg.hairEyeBlend,
            onChanged: (v) =>
                notifier.updateConfig(cfg.copyWith(hairEyeBlend: v)),
          ),
        ],

        const SizedBox(height: 12),
        // 4. Fine-tuning sliders
        _sliderRow(
          label: 'دقة مطابقة اللون الأصلي (Color Fidelity)',
          value: cfg.colorFidelity,
          display: '${(cfg.colorFidelity * 100).round()}%',
          onChanged: (v) =>
              notifier.updateConfig(cfg.copyWith(colorFidelity: v)),
        ),
        _sliderRow(
          label: 'حيوية وتشبع اللون (Vibrancy)',
          value: cfg.vibrancy,
          display: '${(cfg.vibrancy * 100).round()}%',
          onChanged: (v) => notifier.updateConfig(cfg.copyWith(vibrancy: v)),
        ),
        _sliderRow(
          label: 'قوة التثبيت الزمني (منع الوميض)',
          value: cfg.smoothingStrength,
          max: 0.85,
          display: '${(cfg.smoothingStrength * 100).round()}%',
          onChanged: (v) =>
              notifier.updateConfig(cfg.copyWith(smoothingStrength: v)),
        ),
        _sliderRow(
          label: 'حد الثقة الأدنى للتطبيق التلقائي',
          value: cfg.minConfidence,
          min: 0.25,
          max: 0.90,
          display: '${(cfg.minConfidence * 100).round()}%',
          onChanged: (v) =>
              notifier.updateConfig(cfg.copyWith(minConfidence: v)),
        ),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'تلوين الإطار الخارجي بأسلوب الفانسب',
            style: TextStyle(fontSize: 13),
          ),
          subtitle: const Text(
            'يضيف إطاراً متبايناً من لون عين/شعر الشخصية لوضوح فائق',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: cfg.coloredOutlineEnabled,
          onChanged: (v) =>
              notifier.updateConfig(cfg.copyWith(coloredOutlineEnabled: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'تذكّر الشخصيات المكتشفة تلقائياً خلال الحلقة',
            style: TextStyle(fontSize: 13),
          ),
          value: cfg.autoRememberCharacters,
          onChanged: (v) =>
              notifier.updateConfig(cfg.copyWith(autoRememberCharacters: v)),
        ),

        // Sample speed selector
        const SizedBox(height: 6),
        const Text(
          'سرعة الفحص اللحظي للإطارات',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 250, label: Text('دقة 250ms', style: TextStyle(fontSize: 11))),
            ButtonSegment(value: 450, label: Text('متوازن 450ms', style: TextStyle(fontSize: 11))),
            ButtonSegment(value: 900, label: Text('توفير 900ms', style: TextStyle(fontSize: 11))),
          ],
          selected: {
            const [250, 450, 900].contains(cfg.sampleIntervalMs)
                ? cfg.sampleIntervalMs
                : 450,
          },
          onSelectionChanged: (sel) =>
              notifier.updateConfig(cfg.copyWith(sampleIntervalMs: sel.first)),
        ),

        // 5. Auto-Discovered Speaking Characters during this session
        if (rt.sessionDiscovered.isNotEmpty) ...[
          const Divider(height: 24),
          Row(
            children: [
              Text(
                'الشخصيات المكتشفة تلقائياً (${rt.sessionDiscovered.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('إعادة الضبط'),
                onPressed: notifier.resetSession,
              ),
            ],
          ),
          for (final ch in rt.sessionDiscovered)
            _buildDiscoveredTile(context, ch, allChars, charRepo),
        ],
      ],
    );

    if (scrollable) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: content,
      );
    }
    return content;
  }

  Widget _buildDiscoveredTile(
    BuildContext context,
    CharacterProfile ch,
    List<CharacterProfile> allChars,
    CharacterRepositoryNotifier repo,
  ) {
    final stored =
        allChars.where((c) => c.characterId == ch.characterId).firstOrNull ??
            ch;
    final primary = _hexColor(stored.assignedSubtitleColorHex, Colors.white);
    final hair = _hexColor(stored.hairColorHex, Colors.grey);
    final eye = _hexColor(stored.eyeColorHex, Colors.cyan);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        dense: true,
        leading: CircleAvatar(
          backgroundColor: primary,
          radius: 17,
          child: Text(
            stored.name.characters.firstOrNull ?? '?',
            style: TextStyle(
              color: Color(ReadabilityGuard.bestForegroundFor(primary.toARGB32())),
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                stored.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold, color: primary),
              ),
            ),
            if (stored.isLocked)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.lock_rounded, size: 14, color: AppColors.amberHighlight),
              ),
          ],
        ),
        subtitle: Row(
          children: [
            _miniDot(hair),
            const SizedBox(width: 4),
            const Text('شعر', style: TextStyle(fontSize: 10.5)),
            const SizedBox(width: 8),
            _miniDot(eye),
            const SizedBox(width: 4),
            const Text('عين', style: TextStyle(fontSize: 10.5)),
            const SizedBox(width: 8),
            Text(
              '• ${(stored.confidence * 100).round()}%',
              style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            ),
          ],
        ),
        trailing: Wrap(
          spacing: 0,
          children: [
            IconButton(
              tooltip: 'تبديل شعر / عين',
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              onPressed: () {
                final next = stored.colorStrategy == CharacterColorStrategy.hair
                    ? CharacterColorStrategy.eye
                    : CharacterColorStrategy.hair;
                repo.upsert(stored.copyWith(isLocked: true));
                repo.updateColorStrategy(
                  characterId: stored.characterId,
                  strategy: next,
                );
              },
            ),
            IconButton(
              tooltip: 'لون مخصص',
              icon: const Icon(Icons.colorize_rounded, size: 18),
              onPressed: () async {
                final picked = await VelaColorPickerDialog.show(
                  context,
                  initialColor: primary,
                  title: 'تخصيص لون ${stored.name}',
                );
                if (picked != null) {
                  repo.upsert(stored.copyWith(isLocked: true));
                  repo.updateColorStrategy(
                    characterId: stored.characterId,
                    strategy: CharacterColorStrategy.custom,
                    customColorHex:
                        CharacterColorExtractor.toHex(picked.toARGB32()),
                  );
                }
              },
            ),
            IconButton(
              tooltip: stored.isLocked ? 'فك القفل' : 'تثبيت الهوية',
              icon: Icon(
                stored.isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                size: 18,
                color: stored.isLocked ? AppColors.amberHighlight : null,
              ),
              onPressed: () {
                repo.upsert(stored);
                repo.toggleLock(stored.characterId);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _swatchPill(String label, Color color) {
    return Column(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white38, width: 1.2),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _miniDot(Color c) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white38, width: 0.6),
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required double value,
    required String display,
    double min = 0.0,
    double max = 1.0,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: const TextStyle(fontSize: 12)),
            ),
            Text(
              display,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
        Slider(
          min: min,
          max: max,
          value: value.clamp(min, max),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Color _hexColor(String? hex, Color fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    var clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) clean = 'FF$clean';
    final parsed = int.tryParse(clean, radix: 16);
    return parsed != null ? Color(parsed) : fallback;
  }
}
