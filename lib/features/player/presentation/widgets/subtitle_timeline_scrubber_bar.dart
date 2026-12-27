import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/subtitles/subtitle_providers.dart';

/// Live Subtitle Timeline Scrubber Bar connected to `subtitleWorkspaceProvider`.
class SubtitleTimelineScrubberBar extends ConsumerWidget {
  final VoidCallback? onClose;
  final VoidCallback? onOpenAutoSync;

  const SubtitleTimelineScrubberBar({
    super.key,
    this.onClose,
    this.onOpenAutoSync,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(subtitleWorkspaceProvider);
    final activeText = ws.activeCue?.text;
    final delaySec = ws.offset.inMilliseconds / 1000.0;
    final delayFormatted =
        '${delaySec >= 0 ? '+' : ''}${delaySec.toStringAsFixed(2)}s';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.glassBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.tune_rounded, color: AppColors.accent, size: 17),
              const SizedBox(width: 6),
              const Text(
                'مزامنة مباشرة',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
              const Spacer(),
              Text(
                delayFormatted,
                style: const TextStyle(
                  color: AppColors.accent,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
              if (onClose != null)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: onClose,
                ),
            ],
          ),
          if (activeText != null && activeText.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                activeText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            children: [
              for (final d in [-1000, -500, -100, 0, 100, 500, 1000])
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    d == 0
                        ? '0'
                        : '${d > 0 ? '+' : ''}${(d / 1000).toStringAsFixed(1)}s',
                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                  onPressed: () {
                    final n = ref.read(subtitleWorkspaceProvider.notifier);
                    if (d == 0) {
                      n.resetOffset();
                    } else {
                      n.adjustOffset(Duration(milliseconds: d));
                    }
                  },
                ),
            ],
          ),
          if (onOpenAutoSync != null)
            TextButton.icon(
              icon: const Icon(Icons.settings_suggest_rounded, size: 15),
              label: const Text('خيارات المزامنة والإصلاح', style: TextStyle(fontSize: 11.5)),
              onPressed: onOpenAutoSync,
            ),
        ],
      ),
    );
  }
}
