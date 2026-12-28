import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/subtitles/subtitle_providers.dart';

/// Interactive searchable Subtitle Cue Timeline & Inline Editor Panel.
/// Supports tapping to edit, split, merge with next, delete, and seek callback.
class SubtitleTimelinePanel extends ConsumerWidget {
  final ScrollController? scrollController;
  final String filterQuery;
  final ValueChanged<Duration>? onSeekToCue;

  const SubtitleTimelinePanel({
    super.key,
    this.scrollController,
    this.filterQuery = '',
    this.onSeekToCue,
  });

  String _fmt(int ms) {
    final clamped = ms < 0 ? 0 : ms;
    final h = clamped ~/ 3600000;
    final m = (clamped % 3600000) ~/ 60000;
    final s = (clamped % 60000) ~/ 1000;
    final rem = clamped % 1000;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${(rem ~/ 10).toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${(rem ~/ 10).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(subtitleWorkspaceProvider);
    final q = filterQuery.toLowerCase();
    final cues = q.isEmpty
        ? ws.cues
        : ws.cues.where((c) {
            return c.text.toLowerCase().contains(q) ||
                (c.originalText?.toLowerCase().contains(q) ?? false) ||
                (c.speakerName?.toLowerCase().contains(q) ?? false);
          }).toList();

    if (cues.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.subtitles_off_outlined,
                size: 46,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 10),
              Text(
                q.isEmpty ? 'لا يوجد ملف ترجمة محمّل بعد' : 'لا توجد أسطر مطابقة للبحث',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: cues.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final cue = cues[index];
        final isActive = ws.activeCue?.id == cue.id;
        final speakerColor = (cue.speakerName != null &&
                ws.style.speakerColors.containsKey(cue.speakerName!.trim()))
            ? Color(ws.style.speakerColors[cue.speakerName!.trim()]!)
            : AppColors.accent;

        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onSeekToCue?.call(
            Duration(
              milliseconds: (cue.startMs + ws.offset.inMilliseconds)
                  .clamp(0, 0x7FFFFFFF),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isActive
                  ? AppColors.primary.withValues(alpha: 0.22)
                  : AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive ? AppColors.accent : AppColors.hairline,
                width: isActive ? 1.4 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '#${cue.index}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isActive ? AppColors.accent : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_fmt(cue.startMs)} → ${_fmt(cue.endMs)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (cue.speakerName != null &&
                        cue.speakerName!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: speakerColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          cue.speakerName!,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: speakerColor,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      onSelected: (action) {
                        final notifier =
                            ref.read(subtitleWorkspaceProvider.notifier);
                        if (action == 'edit') {
                          _showEditDialog(context, ref, cue);
                        } else if (action == 'split') {
                          notifier.splitCue(cue.id);
                        } else if (action == 'merge') {
                          notifier.mergeCueWithNext(cue.id);
                        } else if (action == 'delete') {
                          notifier.deleteCue(cue.id);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('تعديل السطر')),
                        PopupMenuItem(value: 'split', child: Text('تقسيم إلى سطرين')),
                        PopupMenuItem(value: 'merge', child: Text('دمج مع التالي')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'حذف',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  cue.text,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (cue.originalText != null &&
                    cue.originalText!.isNotEmpty &&
                    cue.originalText != cue.text) ...[
                  const SizedBox(height: 3),
                  Text(
                    cue.originalText!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEditDialog(
    BuildContext context,
    WidgetRef ref,
    UnifiedSubtitleCue cue,
  ) async {
    final textCtrl = TextEditingController(text: cue.text);
    final speakerCtrl = TextEditingController(text: cue.speakerName ?? '');
    final startCtrl = TextEditingController(text: '${cue.startMs}');
    final endCtrl = TextEditingController(text: '${cue.endMs}');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تعديل السطر #${cue.index}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: textCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'النص'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: speakerCtrl,
              decoration: const InputDecoration(labelText: 'المتحدث'),
            ),
            const SizedBox(height: 8),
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
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (saved == true) {
      final newStart = int.tryParse(startCtrl.text.trim()) ?? cue.startMs;
      final newEnd = int.tryParse(endCtrl.text.trim()) ?? cue.endMs;
      ref.read(subtitleWorkspaceProvider.notifier).updateCue(
            cue.copyWith(
              text: textCtrl.text.trim(),
              speakerName: speakerCtrl.text.trim().isEmpty
                  ? null
                  : speakerCtrl.text.trim(),
              clearSpeakerName: speakerCtrl.text.trim().isEmpty,
              startMs: newStart < 0 ? 0 : newStart,
              endMs: newEnd > newStart ? newEnd : newStart + 500,
              clearRawFormatting: true,
            ),
          );
    }
  }
}
