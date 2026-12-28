import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import 'widgets/character_identity_panel.dart';
import 'widgets/subtitle_style_editor.dart';

/// Quick in-player Subtitle Coloring, Fonts, Smart Adaptation & Character Identity drawer.
/// Accepts an optional `onCaptureCurrentFrame` callback to extract REAL pigments from the live video!
class SubtitleStudioSheet extends StatefulWidget {
  final Future<Uint8List?> Function()? onCaptureCurrentFrame;
  final VoidCallback? onAnalyzeNow;

  const SubtitleStudioSheet({
    super.key,
    this.onCaptureCurrentFrame,
    this.onAnalyzeNow,
  });

  static Future<void> show(
    BuildContext context, {
    Future<Uint8List?> Function()? onCaptureCurrentFrame,
    VoidCallback? onAnalyzeNow,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SubtitleStudioSheet(
        onCaptureCurrentFrame: onCaptureCurrentFrame,
        onAnalyzeNow: onAnalyzeNow,
      ),
    );
  }

  @override
  State<SubtitleStudioSheet> createState() => _SubtitleStudioSheetState();
}

class _SubtitleStudioSheetState extends State<SubtitleStudioSheet> {
  int _section = 0; // 0 = Styling/Fonts/Smart Adapt, 1 = Character Identities

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.84;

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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.palette_rounded, color: AppColors.accent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'استوديو التلوين وهويات الشخصيات',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                  ),
                ),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(value: 0, label: Text('التنسيق', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: 1, label: Text('الشخصيات', style: TextStyle(fontSize: 11))),
                  ],
                  selected: {_section},
                  onSelectionChanged: (s) => setState(() => _section = s.first),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const SubtitleScenePreviewBanner(height: 116),
          Expanded(
            child: _section == 0
                ? const SubtitleStyleEditor()
                : CharacterIdentityPanel(
                    onCaptureCurrentFrame: widget.onCaptureCurrentFrame,
                    onAnalyzeNow: widget.onAnalyzeNow,
                  ),
          ),
        ],
      ),
    );
  }
}
