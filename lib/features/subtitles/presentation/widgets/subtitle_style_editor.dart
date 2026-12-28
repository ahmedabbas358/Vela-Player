import 'package:ai/ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../../core/ai/realtime_coloring_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/subtitles/subtitle_providers.dart';
import '../subtitle_overlay.dart';
import 'color_picker_dialog.dart';
import 'subtitle_font_helper.dart';

/// Flagship Subtitle Coloring, Fonts & Smart Adaptation Studio Editor.
/// Reusable across both the full-screen Subtitle Studio tab and the in-player quick sheet.
class SubtitleStyleEditor extends ConsumerStatefulWidget {
  const SubtitleStyleEditor({super.key});

  @override
  ConsumerState<SubtitleStyleEditor> createState() =>
      _SubtitleStyleEditorState();
}

class _SubtitleStyleEditorState extends ConsumerState<SubtitleStyleEditor>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _keywordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  void _update(SubtitleStyleConfig next) {
    ref.read(subtitleWorkspaceProvider.notifier).updateStyle(next);
  }

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(subtitleWorkspaceProvider);
    final style = ws.style;

    return Column(
      children: [
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: AppColors.accent,
          labelColor: AppColors.accent,
          unselectedLabelColor: AppColors.textSecondary,
          dividerColor: AppColors.hairline,
          tabs: const [
            Tab(icon: Icon(Icons.auto_awesome, size: 17), text: 'الأنماط'),
            Tab(icon: Icon(Icons.text_fields, size: 17), text: 'الخطوط'),
            Tab(icon: Icon(Icons.palette_outlined, size: 17), text: 'الألوان'),
            Tab(icon: Icon(Icons.groups_outlined, size: 17), text: 'الشخصيات'),
            Tab(icon: Icon(Icons.auto_fix_high, size: 17), text: 'التكيف الذكي'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildPresetsTab(ws, style),
              _buildTypographyTab(style),
              _buildColorsTab(style),
              _buildSpeakersAndDualTab(ws, style),
              _buildSmartAdaptTab(style),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Tab 1: Presets (11 built-in + Custom Saved Presets) ───
  Widget _buildPresetsTab(
    SubtitleWorkspaceState ws,
    SubtitleStyleConfig style,
  ) {
    final allPresets = [...ws.customPresets, ...SubtitleStyleConfig.builtInPresets];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'القوالب الاحترافية الجاهزة والمحفوظة',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.bookmark_add_outlined, size: 17),
              label: const Text('حفظ الحالي'),
              onPressed: () => _showSavePresetDialog(),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: allPresets.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
          ),
          itemBuilder: (context, index) {
            final preset = allPresets[index];
            final isSelected = style.id == preset.id;
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                ref.read(subtitleWorkspaceProvider.notifier).applyPreset(preset);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary.withValues(alpha: 0.18)
                      : AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected ? AppColors.accent : AppColors.hairline,
                    width: isSelected ? 1.8 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preset.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (preset.isCustomPreset)
                          GestureDetector(
                            onTap: () => ref
                                .read(subtitleWorkspaceProvider.notifier)
                                .deleteCustomPreset(preset.id),
                            child: const Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: AppColors.error,
                            ),
                          )
                        else if (isSelected)
                          const Icon(
                            Icons.check_circle,
                            size: 16,
                            color: AppColors.accent,
                          ),
                      ],
                    ),
                    // Mini visual sample
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0D14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          'مرحباً • Hello',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SubtitleFontHelper.resolve(
                            preset.fontFamily,
                            baseStyle: TextStyle(
                              fontSize: 13,
                              fontWeight: SubtitleFontHelper.weightFromInt(
                                preset.fontWeight,
                              ),
                              color: Color(preset.textColorArgb),
                              shadows: [
                                Shadow(
                                  color: Color(preset.outlineColorArgb),
                                  blurRadius: 3,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Text(
                      preset.fontFamily,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _showSavePresetDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حفظ نمط ترجمة مخصص'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'مثال: ستايل الأنمي الخاص بي',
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
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      ref
          .read(subtitleWorkspaceProvider.notifier)
          .saveCurrentAsCustomPreset(name);
    }
  }

  // ─── Tab 2: Typography & Fonts ───
  Widget _buildTypographyTab(SubtitleStyleConfig style) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'الخطوط العربية الاحترافية',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: SubtitleStyleConfig.arabicFonts.map((font) {
            final selected = style.fontFamily == font;
            return ChoiceChip(
              label: Text(
                font,
                style: SubtitleFontHelper.resolve(
                  font,
                  baseStyle: TextStyle(
                    fontSize: 13,
                    color: selected ? Colors.white : AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              selected: selected,
              selectedColor: AppColors.primary,
              backgroundColor: AppColors.surfaceVariant,
              onSelected: (_) => _update(style.copyWith(fontFamily: font)),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        const Text(
          'خطوط لاتينية وأنمي',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: SubtitleStyleConfig.latinFonts.map((font) {
            final selected = style.fontFamily == font;
            return ChoiceChip(
              label: Text(font),
              selected: selected,
              selectedColor: AppColors.primary,
              backgroundColor: AppColors.surfaceVariant,
              onSelected: (_) => _update(style.copyWith(fontFamily: font)),
            );
          }).toList(),
        ),
        const Divider(height: 28),
        Row(
          children: [
            const Expanded(
              child: Text(
                'حجم الخط',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'تصغير الخط',
              icon: const Icon(Icons.text_decrease_rounded, size: 19),
              onPressed: () => _update(
                style.copyWith(fontSize: (style.fontSize - 2).clamp(12.0, 52.0)),
              ),
            ),
            Text(
              '${style.fontSize.toInt()} px',
              style: const TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                fontFamily: 'monospace',
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'تكبير الخط',
              icon: const Icon(Icons.text_increase_rounded, size: 19),
              onPressed: () => _update(
                style.copyWith(fontSize: (style.fontSize + 2).clamp(12.0, 52.0)),
              ),
            ),
          ],
        ),
        Slider(
          min: 12,
          max: 52,
          value: style.fontSize.clamp(12.0, 52.0),
          onChanged: (v) => _update(style.copyWith(fontSize: v)),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final preset in const [
              ('صغير 18', 18.0),
              ('متوسط 23', 23.0),
              ('كبير 30', 30.0),
              ('ضخم 38', 38.0),
              ('سينمائي 44', 44.0),
            ])
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text(preset.$1, style: const TextStyle(fontSize: 11)),
                selected: (style.fontSize - preset.$2).abs() < 1.0,
                selectedColor: AppColors.primary,
                backgroundColor: AppColors.surfaceVariant,
                onSelected: (_) => _update(style.copyWith(fontSize: preset.$2)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _buildSliderRow(
          label: 'سماكة الخط (Weight)',
          valueLabel: '${style.fontWeight}',
          value: style.fontWeight.toDouble(),
          min: 300,
          max: 800,
          divisions: 5,
          onChanged: (v) =>
              _update(style.copyWith(fontWeight: (v / 100).round() * 100)),
        ),
        _buildSliderRow(
          label: 'ارتفاع السطر (Line Height)',
          valueLabel: style.lineHeight.toStringAsFixed(2),
          value: style.lineHeight,
          min: 1.0,
          max: 2.0,
          onChanged: (v) => _update(style.copyWith(lineHeight: v)),
        ),
        _buildSliderRow(
          label: 'تباعد الحروف',
          valueLabel: style.letterSpacing.toStringAsFixed(1),
          value: style.letterSpacing,
          min: -1.0,
          max: 4.0,
          onChanged: (v) => _update(style.copyWith(letterSpacing: v)),
        ),
        _buildSliderRow(
          label: 'أقصى عرض للسطر',
          valueLabel: '${(style.maxWidthRatio * 100).round()}%',
          value: style.maxWidthRatio,
          min: 0.55,
          max: 0.98,
          onChanged: (v) => _update(style.copyWith(maxWidthRatio: v)),
        ),
        _buildSliderRow(
          label: 'الموضع الرأسي',
          valueLabel: '${(style.verticalPosition * 100).round()}%',
          value: style.verticalPosition,
          min: 0.08,
          max: 0.94,
          onChanged: (v) => _update(
            style.copyWith(verticalPosition: v, clearCustomDrag: true),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text('محاذاة النص:', style: TextStyle(fontSize: 13)),
            const Spacer(),
            SegmentedButton<SubtitleTextAlignMode>(
              segments: const [
                ButtonSegment(
                  value: SubtitleTextAlignMode.start,
                  icon: Icon(Icons.format_align_right, size: 16),
                ),
                ButtonSegment(
                  value: SubtitleTextAlignMode.center,
                  icon: Icon(Icons.format_align_center, size: 16),
                ),
                ButtonSegment(
                  value: SubtitleTextAlignMode.end,
                  icon: Icon(Icons.format_align_left, size: 16),
                ),
              ],
              selected: {style.textAlign},
              onSelectionChanged: (s) =>
                  _update(style.copyWith(textAlign: s.first)),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('خط مائل (Italic)'),
          value: style.isItalic,
          onChanged: (v) => _update(style.copyWith(isItalic: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('أحرف كبيرة للنص الإنجليزي (UPPERCASE)'),
          value: style.uppercaseLatin,
          onChanged: (v) => _update(style.copyWith(uppercaseLatin: v)),
        ),
      ],
    );
  }

  // ─── Tab 3: Colors, Gradients, Outline, Glow & Glass Box ───
  Widget _buildColorsTab(SubtitleStyleConfig style) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _buildColorTile(
          label: 'لون النص الأساسي',
          color: Color(style.textColorArgb),
          onPick: (c) => _update(style.copyWith(textColorArgb: c.toARGB32())),
        ),
        _buildSliderRow(
          label: 'شفافية النص',
          valueLabel: '${(style.textOpacity * 100).round()}%',
          value: style.textOpacity,
          min: 0.25,
          max: 1.0,
          onChanged: (v) => _update(style.copyWith(textOpacity: v)),
        ),
        const Divider(height: 22),

        // Gradient text
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'تدرج لوني للنص (Gradient Text)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          subtitle: const Text(
            'مزج لونين بسلاسة سينمائية مذهلة',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: style.enableGradientText,
          onChanged: (v) => _update(style.copyWith(enableGradientText: v)),
        ),
        if (style.enableGradientText) ...[
          _buildColorTile(
            label: 'لون نهاية التدرج',
            color: Color(style.gradientEndColorArgb),
            onPick: (c) =>
                _update(style.copyWith(gradientEndColorArgb: c.toARGB32())),
          ),
          _buildSliderRow(
            label: 'زاوية التدرج',
            valueLabel: '${style.gradientAngleDeg.round()}°',
            value: style.gradientAngleDeg,
            min: 0,
            max: 180,
            onChanged: (v) => _update(style.copyWith(gradientAngleDeg: v)),
          ),
        ],
        const Divider(height: 22),

        // Outline
        _buildColorTile(
          label: 'لون الحد الخارجي (Outline / Stroke)',
          color: Color(style.outlineColorArgb),
          onPick: (c) =>
              _update(style.copyWith(outlineColorArgb: c.toARGB32())),
        ),
        _buildSliderRow(
          label: 'سماكة الحد الخارجي',
          valueLabel: '${style.outlineWidth.toStringAsFixed(1)} px',
          value: style.outlineWidth,
          min: 0,
          max: 7,
          onChanged: (v) => _update(style.copyWith(outlineWidth: v)),
        ),
        _buildSliderRow(
          label: 'شفافية الحد',
          valueLabel: '${(style.outlineOpacity * 100).round()}%',
          value: style.outlineOpacity,
          min: 0,
          max: 1,
          onChanged: (v) => _update(style.copyWith(outlineOpacity: v)),
        ),
        const Divider(height: 22),

        // Glow / Shadow
        _buildColorTile(
          label: 'لون الظل / التوهج (Glow & Shadow)',
          color: Color(style.glowColorArgb),
          onPick: (c) => _update(style.copyWith(glowColorArgb: c.toARGB32())),
        ),
        _buildSliderRow(
          label: 'نصف قطر التوهج / الضبابية',
          valueLabel: '${style.glowRadius.toStringAsFixed(1)} px',
          value: style.glowRadius,
          min: 0,
          max: 24,
          onChanged: (v) => _update(style.copyWith(glowRadius: v)),
        ),
        _buildSliderRow(
          label: 'إزاحة الظل الرأسية',
          valueLabel: style.shadowOffsetY.toStringAsFixed(1),
          value: style.shadowOffsetY,
          min: -4,
          max: 6,
          onChanged: (v) => _update(style.copyWith(shadowOffsetY: v)),
        ),
        const Divider(height: 22),

        // Background Mode
        const Text(
          'نمط الخلفية (Background Box)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _bgModeChip(style, SubtitleBackgroundMode.none, 'بدون'),
            _bgModeChip(style, SubtitleBackgroundMode.box, 'صندوق'),
            _bgModeChip(style, SubtitleBackgroundMode.pill, 'كبسولة'),
            _bgModeChip(style, SubtitleBackgroundMode.cinemaBar, 'شريط سينما'),
            _bgModeChip(style, SubtitleBackgroundMode.glassBlur, 'زجاج ضبابي'),
          ],
        ),
        if (style.showBackgroundBox) ...[
          const SizedBox(height: 12),
          _buildColorTile(
            label: 'لون الخلفية',
            color: Color(style.backgroundColorArgb),
            onPick: (c) =>
                _update(style.copyWith(backgroundColorArgb: c.toARGB32())),
          ),
          _buildSliderRow(
            label: 'شفافية الخلفية',
            valueLabel: '${(style.backgroundOpacity * 100).round()}%',
            value: style.backgroundOpacity,
            min: 0.1,
            max: 1.0,
            onChanged: (v) => _update(style.copyWith(backgroundOpacity: v)),
          ),
          _buildSliderRow(
            label: 'تدوير الحواف',
            valueLabel: '${style.borderRadius.round()} px',
            value: style.borderRadius,
            min: 0,
            max: 32,
            onChanged: (v) => _update(style.copyWith(borderRadius: v)),
          ),
          if (style.backgroundMode == SubtitleBackgroundMode.glassBlur)
            _buildSliderRow(
              label: 'شدة الضبابية (Glass Blur)',
              valueLabel: style.glassBlurSigma.round().toString(),
              value: style.glassBlurSigma,
              min: 2,
              max: 22,
              onChanged: (v) => _update(style.copyWith(glassBlurSigma: v)),
            ),
          _buildSliderRow(
            label: 'حشوة أفقية للصندوق',
            valueLabel: '${style.boxPaddingHorizontal.round()} px',
            value: style.boxPaddingHorizontal,
            min: 4,
            max: 32,
            onChanged: (v) =>
                _update(style.copyWith(boxPaddingHorizontal: v)),
          ),
          _buildSliderRow(
            label: 'حشوة رأسية للصندوق',
            valueLabel: '${style.boxPaddingVertical.round()} px',
            value: style.boxPaddingVertical,
            min: 2,
            max: 20,
            onChanged: (v) => _update(style.copyWith(boxPaddingVertical: v)),
          ),
        ],
      ],
    );
  }

  Widget _bgModeChip(
    SubtitleStyleConfig style,
    SubtitleBackgroundMode mode,
    String label,
  ) {
    final selected = style.backgroundMode == mode;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surfaceVariant,
      onSelected: (_) => _update(style.copyWith(backgroundMode: mode)),
    );
  }

  // ─── Tab 4: Speaker Auto-Coloring, Character Palettes, Dual Subtitles & Keywords ───
  Widget _buildSpeakersAndDualTab(
    SubtitleWorkspaceState ws,
    SubtitleStyleConfig style,
  ) {
    final speakers = ws.detectedSpeakers;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'تلوين تلقائي حسب المتحدث / الشخصية',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          subtitle: const Text(
            'يعطي كل شخصية لوناً مميزاً ومتناسقاً مع حارس التباين',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: style.enableSpeakerAutoColor,
          onChanged: (v) => _update(style.copyWith(enableSpeakerAutoColor: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إظهار شارة اسم المتحدث فوق السطر'),
          value: style.showSpeakerBadge,
          onChanged: (v) => _update(style.copyWith(showSpeakerBadge: v)),
        ),
        if (style.showSpeakerBadge)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إعدادات أيقونة وشارة الترجمة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final opt in const [
                      (SubtitleBadgeIconStyle.hairEyeDual, 'شعر + عين'),
                      (SubtitleBadgeIconStyle.colorDot, 'نقطة لون'),
                      (SubtitleBadgeIconStyle.person, 'شخصية'),
                      (SubtitleBadgeIconStyle.sparkle, 'شرارة AI'),
                      (SubtitleBadgeIconStyle.mic, 'مايكروفون'),
                      (SubtitleBadgeIconStyle.avatarLetter, 'حرف الشخصية'),
                      (SubtitleBadgeIconStyle.none, 'بدون أيقونة'),
                    ])
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(opt.$2, style: const TextStyle(fontSize: 11)),
                        selected: style.speakerBadgeIconStyle == opt.$1,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.surface,
                        onSelected: (_) => _update(
                          style.copyWith(speakerBadgeIconStyle: opt.$1),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'موضع الشارة',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                SegmentedButton<SubtitleBadgePlacement>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: SubtitleBadgePlacement.above,
                      label: Text('فوق السطر', style: TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: SubtitleBadgePlacement.inlineStart,
                      label: Text('بجانب السطر', style: TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: SubtitleBadgePlacement.hidden,
                      label: Text('إخفاء', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                  selected: {style.speakerBadgePlacement},
                  onSelectionChanged: (sel) => _update(
                    style.copyWith(speakerBadgePlacement: sel.first),
                  ),
                ),
                const SizedBox(height: 8),
                _buildSliderRow(
                  label: 'حجم الأيقونة والشارة',
                  valueLabel: '${(style.speakerBadgeScale * 100).round()}%',
                  value: style.speakerBadgeScale,
                  min: 0.6,
                  max: 1.6,
                  onChanged: (v) =>
                      _update(style.copyWith(speakerBadgeScale: v)),
                ),
                _buildSliderRow(
                  label: 'شفافية الشارة',
                  valueLabel: '${(style.speakerBadgeOpacity * 100).round()}%',
                  value: style.speakerBadgeOpacity,
                  min: 0.2,
                  max: 1.0,
                  onChanged: (v) =>
                      _update(style.copyWith(speakerBadgeOpacity: v)),
                ),
              ],
            ),
          ),
        if (speakers.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                'المتحدثون المكتشفون (${speakers.length})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('إعادة توزيع الألوان'),
                onPressed: () {
                  ref
                      .read(subtitleWorkspaceProvider.notifier)
                      .autoColorAllSpeakers();
                },
              ),
            ],
          ),
          ...speakers.map((sp) {
            final col = Color(
              style.speakerColors[sp] ?? style.textColorArgb,
            );
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: CircleAvatar(backgroundColor: col, radius: 14),
              title: Text(sp, style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: TextButton(
                onPressed: () async {
                  final picked = await VelaColorPickerDialog.show(
                    context,
                    initialColor: col,
                    title: 'لون الشخصية: $sp',
                  );
                  if (picked != null) {
                    ref
                        .read(subtitleWorkspaceProvider.notifier)
                        .setSpeakerColor(sp, picked.toARGB32());
                  }
                },
                child: const Text('تغيير'),
              ),
            );
          }),
        ] else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'حمّل ملف ترجمة يحتوي على أسماء متحدثين (مثل [أليس]: أو Eren: أو ملف ASS) لتخصيص لون كل شخصية.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
        const Divider(height: 26),

        // Dual Subtitles
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'عرض الترجمة الثنائية (Dual Subtitles)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          subtitle: const Text(
            'تعرض اللغة الأصلية أسفل الترجمة لتسهيل التعلم',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: style.showDualSubtitles,
          onChanged: (v) => _update(style.copyWith(showDualSubtitles: v)),
        ),
        if (style.showDualSubtitles) ...[
          _buildColorTile(
            label: 'لون السطر الثانوي',
            color: Color(style.secondaryTextColorArgb),
            onPick: (c) =>
                _update(style.copyWith(secondaryTextColorArgb: c.toARGB32())),
          ),
          _buildSliderRow(
            label: 'حجم السطر الثانوي',
            valueLabel: '${(style.secondaryScale * 100).round()}%',
            value: style.secondaryScale,
            min: 0.55,
            max: 1.0,
            onChanged: (v) => _update(style.copyWith(secondaryScale: v)),
          ),
        ],
        const Divider(height: 26),

        // SFX dimming
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تخفيف أسطر المؤثرات الصوتية والموسيقى'),
          subtitle: const Text(
            'يصغّر ويبهّت أسطر [موسيقى] و ♪ تلقائياً لتبقى الحوارات بارزة',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: style.dimSfxCues,
          onChanged: (v) => _update(style.copyWith(dimSfxCues: v)),
        ),
        const Divider(height: 26),

        // Keyword Highlighting
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تمييز الكلمات المفتاحية بلون خاص'),
          value: style.enableKeywordHighlight,
          onChanged: (v) => _update(style.copyWith(enableKeywordHighlight: v)),
        ),
        if (style.enableKeywordHighlight) ...[
          _buildColorTile(
            label: 'لون الكلمات المميزة',
            color: Color(style.keywordHighlightColorArgb),
            onPick: (c) =>
                _update(style.copyWith(keywordHighlightColorArgb: c.toARGB32())),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _keywordController,
                  decoration: InputDecoration(
                    hintText: 'أضف كلمة لتمييزها...',
                    filled: true,
                    fillColor: AppColors.surfaceVariant,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  final kw = _keywordController.text.trim();
                  if (kw.isEmpty) return;
                  if (!style.highlightKeywords.contains(kw)) {
                    _update(
                      style.copyWith(
                        highlightKeywords: [...style.highlightKeywords, kw],
                      ),
                    );
                  }
                  _keywordController.clear();
                },
                child: const Text('إضافة'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: style.highlightKeywords
                .map(
                  (kw) => Chip(
                    label: Text(kw),
                    onDeleted: () => _update(
                      style.copyWith(
                        highlightKeywords: style.highlightKeywords
                            .where((e) => e != kw)
                            .toList(),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }

  // ─── Tab 5: Smart Adaptation (التكيف الذكي) ───
  Widget _buildSmartAdaptTab(SubtitleStyleConfig style) {
    final previewBg = _sceneBgFor(style.previewSceneMode);
    final spec = ReadabilityGuard.enforceReadability(
      candidateColorArgb: style.textColorArgb,
      estimatedBackgroundArgb: previewBg.toARGB32(),
      targetRatio: style.targetContrastRatio,
    );
    final badgeColor = spec.isWcagAaaCompliant
        ? AppColors.success
        : (spec.contrastRatio >= 4.5
            ? AppColors.amberHighlight
            : AppColors.error);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Live Contrast Score Banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Icon(Icons.verified_user_outlined, color: badgeColor, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تقييم وضوح القراءة: ${spec.contrastRatio.toStringAsFixed(1)}:1 (${spec.ratingLabel})',
                      style: TextStyle(
                        color: badgeColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      spec.needsAdaptiveScrim
                          ? 'المشهد الحالي ساطع — حارس القراءة يعزّز الحدود والخلفية تلقائياً.'
                          : 'التباين ممتاز ومريح للعين وفق معايير WCAG 2.2.',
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
        ),
        const SizedBox(height: 12),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تفعيل حارس القراءة الذكي (Readability Guard)'),
          subtitle: const Text(
            'يعدّل سماكة الحد ولونه تلقائياً للحفاظ على وضوح النص دائماً',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: style.enableReadabilityGuard,
          onChanged: (v) => _update(style.copyWith(enableReadabilityGuard: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('خلفية تكيّفية تلقائية عند المشاهد الساطعة'),
          value: style.autoAdaptiveScrim,
          onChanged: (v) => _update(style.copyWith(autoAdaptiveScrim: v)),
        ),
        Row(
          children: [
            const Expanded(
              child: Text('معيار التباين المستهدف:', style: TextStyle(fontSize: 13)),
            ),
            SegmentedButton<double>(
              segments: const [
                ButtonSegment(value: 4.5, label: Text('AA 4.5:1')),
                ButtonSegment(value: 7.0, label: Text('AAA 7:1')),
              ],
              selected: {style.targetContrastRatio},
              onSelectionChanged: (s) =>
                  _update(style.copyWith(targetContrastRatio: s.first)),
            ),
          ],
        ),
        const Divider(height: 24),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('اتجاه تلقائي ذكي لكل سطر (Auto BiDi RTL/LTR)'),
          subtitle: const Text(
            'يمنع انقلاب علامات الترقيم والأقواس عند خلط العربية والإنجليزية',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: style.autoBidiDirection,
          onChanged: (v) => _update(style.copyWith(autoBidiDirection: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('موازنة تلقائية للأسطر الطويلة'),
          subtitle: const Text(
            'يقسّم السطر الطويل إلى سطرين متناسقين عند حدود الكلمات الطبيعية',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          value: style.autoLineBalance,
          onChanged: (v) => _update(style.copyWith(autoLineBalance: v)),
        ),
        if (style.autoLineBalance)
          _buildSliderRow(
            label: 'الحد الأقصى لحروف السطر',
            valueLabel: '${style.maxCharsPerLine} حرف',
            value: style.maxCharsPerLine.toDouble(),
            min: 24,
            max: 68,
            onChanged: (v) =>
                _update(style.copyWith(maxCharsPerLine: v.round())),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تحجيم متكيّف حسب حجم واتجاه الشاشة'),
          value: style.adaptiveScreenScale,
          onChanged: (v) => _update(style.copyWith(adaptiveScreenScale: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تجنب أزرار التحكم تلقائياً (Safe-Area Dodge)'),
          value: style.safeAreaHudDodge,
          onChanged: (v) => _update(style.copyWith(safeAreaHudDodge: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('الحفاظ على تنسيقات ASS و HTML المضمنة'),
          value: style.preserveAssInlineStyles,
          onChanged: (v) => _update(style.copyWith(preserveAssInlineStyles: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تلاشي سلس عند انتقال الأسطر'),
          value: style.smoothFadeTransition,
          onChanged: (v) => _update(style.copyWith(smoothFadeTransition: v)),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.center_focus_strong),
          label: const Text('إعادة موضع السحب إلى المنتصف الافتراضي'),
          onPressed: () {
            ref.read(subtitleWorkspaceProvider.notifier).resetDragPosition();
          },
        ),
      ],
    );
  }

  Widget _buildColorTile({
    required String label,
    required Color color,
    required ValueChanged<Color> onPick,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              final picked = await VelaColorPickerDialog.show(
                context,
                initialColor: color,
                title: label,
              );
              if (picked != null) onPick(picked);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white30),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSliderRow({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12.5)),
            Text(
              valueLabel,
              style: const TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
        Slider(
          min: min,
          max: max,
          divisions: divisions,
          value: value.clamp(min, max),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Color _sceneBgFor(SceneLightingMode mode) {
    switch (mode) {
      case SceneLightingMode.brightDay:
        return const Color(0xFFE2E8F0);
      case SceneLightingMode.sunset:
        return const Color(0xFFC2410C);
      case SceneLightingMode.colorfulAnime:
        return const Color(0xFF4F46E5);
      case SceneLightingMode.autoDark:
      case SceneLightingMode.darkNight:
        return const Color(0xFF0A0D16);
    }
  }
}

/// Interactive live preview banner with selectable scene lighting (dark, snow/day, anime, sunset).
class SubtitleScenePreviewBanner extends ConsumerWidget {
  final double height;
  const SubtitleScenePreviewBanner({super.key, this.height = 152});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(subtitleWorkspaceProvider);
    final rt = ref.watch(realtimeColoringProvider);
    final style = ws.style;
    final sampleCue = ws.activeCue ?? (ws.cues.isNotEmpty ? ws.cues.first : null);
    final primaryText =
        sampleCue?.text ?? 'مرحباً بكم في Vela Player • تجربة تلوين وترجمة ذكية!';
    final secondaryText = style.showDualSubtitles
        ? (sampleCue?.originalText ?? 'Welcome to Vela Player • Smart Subtitle Studio!')
        : null;

    final useLiveAi = rt.config.enabled && rt.hasLivePrediction;
    final sceneBg = _sceneGradient(style.previewSceneMode);
    final estColor = useLiveAi
        ? Color(rt.liveSceneBgArgb)
        : _estimatedColor(style.previewSceneMode);
    final sampleAi = (rt.config.enabled && !rt.hasLivePrediction)
        ? ref.read(realtimeColoringProvider.notifier).previewForPigments(
              hairArgb: 0xFF38BDF8,
              eyeArgb: 0xFFF472B6,
              sceneBgArgb: estColor.toARGB32(),
            )
        : null;
    final aiDotColor = rt.config.enabled
        ? Color(
            rt.hasLivePrediction
                ? rt.livePrimaryArgb
                : (sampleAi?.primaryArgb ?? 0xFF22D3EE),
          )
        : Colors.white38;

    return Container(
      height: height,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(
        gradient: sceneBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Scene lighting selector chips + live AI toggle pill
          Positioned(
            top: 8,
            right: 8,
            left: 8,
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _sceneChip(ref, style, SceneLightingMode.darkNight, 'ليلي'),
                        _sceneChip(ref, style, SceneLightingMode.brightDay, 'ساطع'),
                        _sceneChip(ref, style, SceneLightingMode.colorfulAnime, 'أنمي'),
                        _sceneChip(ref, style, SceneLightingMode.sunset, 'غروب'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => ref
                      .read(realtimeColoringProvider.notifier)
                      .toggleEnabled(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.62),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: rt.config.enabled ? aiDotColor : Colors.white24,
                        width: 0.9,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: aiDotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          rt.config.enabled ? 'AI: نشط' : 'AI: متوقف',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Live rendered cue
          Align(
            alignment: const Alignment(0, 0.55),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: SubtitleCueVisual(
                primaryText: primaryText,
                rawFormatting: style.preserveAssInlineStyles
                    ? sampleCue?.rawFormatting
                    : null,
                secondaryText: secondaryText,
                speakerName: sampleCue?.speakerName ?? 'أليس',
                liveMlPrimaryColor: useLiveAi
                    ? Color(rt.livePrimaryArgb)
                    : (sampleAi != null ? Color(sampleAi.primaryArgb) : null),
                liveMlOutlineColor: rt.config.coloredOutlineEnabled
                    ? (useLiveAi
                        ? Color(rt.liveOutlineArgb)
                        : (sampleAi != null
                            ? Color(sampleAi.outlineArgb)
                            : null))
                    : null,
                liveMlGlowColor: useLiveAi
                    ? Color(rt.liveGlowArgb)
                    : (sampleAi != null ? Color(sampleAi.glowArgb) : null),
                liveMlOutlineWidth: useLiveAi
                    ? rt.liveOutlineWidth
                    : sampleAi?.outlineWidth,
                liveHairColor: useLiveAi
                    ? Color(rt.liveHairArgb)
                    : const Color(0xFF38BDF8),
                liveEyeColor: useLiveAi
                    ? Color(rt.liveEyeArgb)
                    : const Color(0xFFF472B6),
                isSfxOrMusic: sampleCue?.isSfxOrMusic ?? false,
                style: style,
                scaleFactor: 0.88,
                maxWidth: 480,
                estimatedSceneBg: estColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sceneChip(
    WidgetRef ref,
    SubtitleStyleConfig style,
    SceneLightingMode mode,
    String label,
  ) {
    final active = style.previewSceneMode == mode;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          ref.read(subtitleWorkspaceProvider.notifier).updateStyle(
                style.copyWith(previewSceneMode: mode),
              );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? AppColors.accent.withValues(alpha: 0.9)
                : Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? Colors.white : Colors.white24,
              width: 0.8,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.black : Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  LinearGradient _sceneGradient(SceneLightingMode mode) {
    switch (mode) {
      case SceneLightingMode.brightDay:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF93C5FD), Color(0xFFE2E8F0), Color(0xFFF8FAFC)],
        );
      case SceneLightingMode.colorfulAnime:
        return const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF7C3AED), Color(0xFF2563EB), Color(0xFF06B6D4)],
        );
      case SceneLightingMode.sunset:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF7C2D12), Color(0xFFEA580C), Color(0xFFFBBF24)],
        );
      case SceneLightingMode.autoDark:
      case SceneLightingMode.darkNight:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F172A), Color(0xFF090D16), Color(0xFF030508)],
        );
    }
  }

  Color _estimatedColor(SceneLightingMode mode) {
    switch (mode) {
      case SceneLightingMode.brightDay:
        return const Color(0xFFE5EAF0);
      case SceneLightingMode.colorfulAnime:
        return const Color(0xFF3B82F6);
      case SceneLightingMode.sunset:
        return const Color(0xFFEA580C);
      case SceneLightingMode.autoDark:
      case SceneLightingMode.darkNight:
        return const Color(0xFF0A0D16);
    }
  }
}
