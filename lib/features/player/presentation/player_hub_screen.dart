import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/library/library_repository.dart';
import '../../../core/subtitles/subtitle_file_io.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import '../../../main.dart';
import '../../network/presentation/screens/network_hub_screen.dart';
import '../../subtitles/presentation/subtitle_studio_sheet.dart';
import 'video_player_screen.dart';

/// Clean, honest Player Hub Screen (no orphan PlayerService instance, zero mock Dolby/LDAC claims).
class PlayerHubScreen extends ConsumerWidget {
  const PlayerHubScreen({super.key});

  Future<void> _pickVideo(BuildContext context) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp4', 'mkv', 'avi', 'mov', 'webm', 'flv', 'ts', 'm4v'],
    );
    if (files.isEmpty || files.first.path == null || !context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          videoPath: files.first.path!,
          videoTitle: files.first.name,
        ),
      ),
    );
  }

  Future<void> _pickSubtitle(BuildContext context, WidgetRef ref) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: SubtitleFileIo.supportedExtensions,
    );
    if (files.isEmpty || files.first.path == null) return;
    final ok = await ref
        .read(subtitleWorkspaceProvider.notifier)
        .loadFromFilePath(files.first.path!);
    if (context.mounted) {
      final ws = ref.read(subtitleWorkspaceProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'تم تحميل ${ws.fileName} (${ws.cues.length} سطر)'
                : (ws.lastError ?? 'تعذّر قراءة الترجمة'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(libraryProvider);
    final ws = ref.watch(subtitleWorkspaceProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.play_circle_filled_rounded, color: AppColors.accent),
            SizedBox(width: 8),
            Text(
              'مركز التشغيل (Vela Player)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'روابط البث والتنزيلات',
            icon: const Icon(Icons.hub_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NetworkHubScreen()),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Launch Deck
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.movie_creation_rounded,
                  size: 48,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 10),
                const Text(
                  'مشغل libmpv متكامل مع استوديو الترجمة الحي',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text(
                  'يدعم MKV / MP4 / WebM / AVI / HLS / DASH • معادل 10 نطاقات • تضخيم صوت 200% • سحب الترجمة وتلوينها حياً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.folder_open_rounded),
                        label: const Text('فتح فيديو'),
                        onPressed: () => _pickVideo(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.accent,
                          side: const BorderSide(color: AppColors.accent),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.subtitles_rounded),
                        label: const Text('تحميل ترجمة'),
                        onPressed: () => _pickSubtitle(context, ref),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Active Subtitle Status
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0x3322D3EE),
                child: Icon(Icons.palette_rounded, color: AppColors.accent),
              ),
              title: Text(
                ws.hasCues
                    ? 'الترجمة النشطة: ${ws.fileName}'
                    : 'لا توجد ترجمة محمّلة حالياً',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              subtitle: Text(
                ws.hasCues
                    ? '${ws.cues.length} سطر • النمط: ${ws.style.name} • الخط: ${ws.style.fontFamily}'
                    : 'اختر النمط واللون والخط من الاستوديو قبل أو أثناء التشغيل.',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
              trailing: FilledButton.tonal(
                onPressed: () => SubtitleStudioSheet.show(context),
                child: const Text('تخصيص'),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Quick Resume from Library
          if (items.isNotEmpty) ...[
            Row(
              children: [
                const Text(
                  'جاهز للتشغيل السريع',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () =>
                      ref.read(mainShellTabProvider.notifier).state = 1,
                  child: const Text('عرض المكتبة'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...items.take(4).map(
                  (item) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(
                        Icons.play_arrow_rounded,
                        color: AppColors.accent,
                        size: 28,
                      ),
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${item.resolution} • ${item.videoCodec}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VideoPlayerScreen(
                              videoPath: item.filePathOrUrl,
                              videoTitle: item.title,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
          ],

          const SizedBox(height: 14),
          // Keyboard shortcuts cheat-sheet (helpful on Windows/macOS/Linux)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'اختصارات التحكم السريع (لوحة المفاتيح والإيماءات)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '• Space: تشغيل / إيقاف   • ←/→: تقديم أو تراجع 10 ثوانٍ\n'
                    '• ↑/↓: رفع/خفض الصوت (حتى 200%)   • C: إظهار/إخفاء الترجمة\n'
                    '• G/H: تقديم/تأخير الترجمة ±100ms   • ضغط مطوّل: تسريع 2.0×',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.7,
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
}
