import 'package:ai/ai.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

/// Interactive HSV + Hex + Curated Swatches Color Picker Dialog
/// with live WCAG contrast readout.
class VelaColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final String title;
  final Color? contrastAgainst;

  const VelaColorPickerDialog({
    super.key,
    required this.initialColor,
    this.title = 'اختيار لون مخصص',
    this.contrastAgainst,
  });

  static Future<Color?> show(
    BuildContext context, {
    required Color initialColor,
    String title = 'اختيار لون مخصص',
    Color? contrastAgainst,
  }) {
    return showDialog<Color>(
      context: context,
      builder: (_) => VelaColorPickerDialog(
        initialColor: initialColor,
        title: title,
        contrastAgainst: contrastAgainst,
      ),
    );
  }

  @override
  State<VelaColorPickerDialog> createState() => _VelaColorPickerDialogState();
}

class _VelaColorPickerDialogState extends State<VelaColorPickerDialog> {
  late HSVColor _hsv;
  late TextEditingController _hexController;

  static const List<Color> _cinemaSwatches = [
    Color(0xFFFFFFFF),
    Color(0xFFF8FAFC),
    Color(0xFFE2E8F0),
    Color(0xFFFEF08A),
    Color(0xFFFFD54F),
    Color(0xFFF59E0B),
    Color(0xFFFB923C),
    Color(0xFFF87171),
    Color(0xFFF43F5E),
    Color(0xFFF472B6),
    Color(0xFFE879F9),
    Color(0xFFA78BFA),
    Color(0xFF818CF8),
    Color(0xFF38BDF8),
    Color(0xFF22D3EE),
    Color(0xFF2DD4BF),
    Color(0xFF4ADE80),
    Color(0xFFA3E635),
    Color(0xFF1E293B),
    Color(0xFF000000),
  ];

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
    _hexController = TextEditingController(text: _toHex(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  String _toHex(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
  }

  void _updateHsv(HSVColor next) {
    setState(() {
      _hsv = next;
      _hexController.text = _toHex(next.toColor());
    });
  }

  void _onHexSubmitted(String value) {
    final clean = value.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) {
        setState(() {
          _hsv = HSVColor.fromColor(Color(parsed));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _hsv.toColor();
    final bg = widget.contrastAgainst ?? Colors.black;
    final ratio = ReadabilityGuard.calculateContrastRatio(
      current.toARGB32(),
      bg.toARGB32(),
    );
    final rating = ratio >= 7.0
        ? 'AAA ✓'
        : (ratio >= 4.5 ? 'AA ✓' : 'منخفض');
    final ratingColor = ratio >= 7.0
        ? AppColors.success
        : (ratio >= 4.5 ? AppColors.amberHighlight : AppColors.error);

    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Live Color & Contrast Preview
              Container(
                height: 64,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: current,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white24),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'نموذج النص',
                          style: TextStyle(
                            color: current,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ratingColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${ratio.toStringAsFixed(1)}:1 $rating',
                        style: TextStyle(
                          color: ratingColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Hue slider with rainbow track
              const Text(
                'درجة اللون (Hue)',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 6),
              Container(
                height: 20,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFF0000),
                      Color(0xFFFFFF00),
                      Color(0xFF00FF00),
                      Color(0xFF00FFFF),
                      Color(0xFF0000FF),
                      Color(0xFFFF00FF),
                      Color(0xFFFF0000),
                    ],
                  ),
                ),
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 0,
                    activeTrackColor: Colors.transparent,
                    inactiveTrackColor: Colors.transparent,
                    thumbColor: Colors.white,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 9,
                    ),
                  ),
                  child: Slider(
                    min: 0,
                    max: 360,
                    value: _hsv.hue,
                    onChanged: (v) => _updateHsv(_hsv.withHue(v)),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Saturation slider
              Text(
                'التشبع: ${(_hsv.saturation * 100).round()}%',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              Slider(
                min: 0,
                max: 1,
                value: _hsv.saturation,
                activeColor: current,
                onChanged: (v) => _updateHsv(_hsv.withSaturation(v)),
              ),

              // Brightness / Value slider
              Text(
                'السطوع: ${(_hsv.value * 100).round()}%',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              Slider(
                min: 0,
                max: 1,
                value: _hsv.value,
                activeColor: current,
                onChanged: (v) => _updateHsv(_hsv.withValue(v)),
              ),

              // Hex input
              TextField(
                controller: _hexController,
                onChanged: _onHexSubmitted,
                maxLength: 6,
                style: const TextStyle(fontFamily: 'monospace'),
                decoration: InputDecoration(
                  prefixText: '# ',
                  counterText: '',
                  labelText: 'كود اللون Hex',
                  filled: true,
                  fillColor: AppColors.surfaceVariant,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Quick cinema swatches
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _cinemaSwatches.map((sw) {
                  final selected =
                      sw.toARGB32() == current.toARGB32();
                  return GestureDetector(
                    onTap: () => _updateHsv(HSVColor.fromColor(sw)),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: sw,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? AppColors.accent
                              : Colors.white24,
                          width: selected ? 2.5 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(context).pop(current),
          child: const Text('تطبيق اللون'),
        ),
      ],
    );
  }
}
