import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/subtitles/subtitle_providers.dart';

/// Real-time subtitle sync offset dialog connected directly to `subtitleWorkspaceProvider`.
class SubtitleQuickOffsetDialog extends ConsumerWidget {
  const SubtitleQuickOffsetDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const SubtitleQuickOffsetDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(subtitleWorkspaceProvider);
    final offsetMs = ws.offset.inMilliseconds;

    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Row(
        children: [
          Icon(Icons.sync_rounded, color: AppColors.accent),
          SizedBox(width: 8),
          Text('مزامنة التوقيت السريعة', style: TextStyle(fontSize: 16)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${offsetMs >= 0 ? '+' : ''}$offsetMs ms',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: AppColors.accent,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'أضف (+) لتأخير الترجمة، أو (-) لتقديمها.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 14),
          if (ws.hasCues)
            FilledButton.tonalIcon(
              icon: const Icon(Icons.auto_fix_high_rounded),
              label: const Text('إصلاح التداخلات الزمنية تلقائياً'),
              onPressed: () {
                ref.read(subtitleWorkspaceProvider.notifier).runAutoRepair();
                final newScore =
                    ref.read(subtitleWorkspaceProvider).healthReport.overallScore;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('تم الإصلاح • صحة الترجمة الآن $newScore%'),
                  ),
                );
              },
            ),
          if (ws.hasCues) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.speed_rounded, size: 17),
              label: const Text('تحويل سريع 23.976 → 25.0 fps'),
              onPressed: () {
                ref
                    .read(subtitleWorkspaceProvider.notifier)
                    .applyFpsDriftConversion(
                      sourceFps: VideoFpsStandard.fps23976,
                      targetFps: VideoFpsStandard.fps25000,
                    );
              },
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () =>
              ref.read(subtitleWorkspaceProvider.notifier).resetOffset(),
          child: const Text('تصفير', style: TextStyle(color: AppColors.warning)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('تم'),
        ),
      ],
    );
  }
}
