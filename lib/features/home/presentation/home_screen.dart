import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/library/library_repository.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import '../../../main.dart';
import '../../player/presentation/video_player_screen.dart';
import '../../subtitles/presentation/subtitle_studio_sheet.dart';

/// Unified, subscription-free Home Screen for Vela Player.
/// Zero paywalls, zero LumaSub remnants, cohesive obsidian cinema design.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const String demoVideoUrl =
      'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4';

  static const String sampleSrtContent = '''1
00:00:01,000 --> 00:00:05,000
[راوي]: مرحباً بكم في تطبيق Vela Player — كل الميزات مجانية بالكامل!

2
00:00:05,500 --> 00:00:10,000
تستطيع تلوين الترجمة، اختيار الخطوط، وتفعيل التكيف الذكي بسهولة.

3
00:00:10,500 --> 00:00:15,000
[أليس]: يمكنك سحب الترجمة بإصبعك إلى أي مكان على الشاشة!

4
00:00:15,500 --> 00:00:20,500
[بوب]: وجرّب ميزة الترجمة متعددة المحركات والبحث في جميع مواقع الترجمة!

5
00:00:21,000 --> 00:00:26,000
[راوي]: هذا التطبيق يجمع بين التشغيل الفائق واستوديو الترجمة الاحترافي.
''';

  Future<void> _openLocalVideo(BuildContext context) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp4', 'mkv', 'avi', 'mov', 'webm', 'flv', 'ts', 'm4v'],
    );
    if (files.isNotEmpty && files.first.path != null && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            videoPath: files.first.path!,
            videoTitle: files.first.name,
          ),
        ),
      );
    }
  }

  void _playDemo(BuildContext context, WidgetRef ref) {
    ref
        .read(subtitleWorkspaceProvider.notifier)
        .loadContent(sampleSrtContent, fileName: 'vela_demo_ar.srt');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const VideoPlayerScreen(
          videoPath: demoVideoUrl,
          videoTitle: 'Big Buck Bunny (Demo + Smart Subtitles)',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final recent = library.where((m) => m.hasStartedWatching).take(3).toList();
    final ws = ref.watch(subtitleWorkspaceProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 168,
            pinned: true,
            backgroundColor: AppColors.surface,
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsetsDirectional.only(start: 20, bottom: 16),
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/branding/vela_logo.png',
                      width: 30,
                      height: 30,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          gradient: AppColors.brandGradient,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Vela Player',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              background: Container(
                decoration: const BoxDecoration(gradient: AppColors.heroGradient),
                alignment: AlignmentDirectional.topEnd,
                padding: const EdgeInsetsDirectional.only(top: 46, end: 20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Text(
                    'v2026.2.0 • مجاني 100%',
                    style: TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ),

          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Flagship Highlight Banner
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: AppColors.brandGradient,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.palette_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'التلوين الذكي، الخطوط والتكيف التلقائي',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'تدرجات لونية، تلوين تلقائي لكل شخصية، 19 خطاً احترافياً، وحارس قراءة WCAG AAA دون أي اشتراكات.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                const Text(
                  'إجراءات سريعة',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),

                // 2x2 Action Grid
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.38,
                  children: [
                    _actionCard(
                      icon: Icons.video_library_rounded,
                      title: 'فتح فيديو',
                      subtitle: 'من ذاكرة الجهاز',
                      color: AppColors.primary,
                      onTap: () => _openLocalVideo(context),
                    ),
                    _actionCard(
                      icon: Icons.palette_outlined,
                      title: 'استوديو التنسيق',
                      subtitle: 'الخطوط والألوان والتكيف',
                      color: AppColors.accent,
                      onTap: () => SubtitleStudioSheet.show(context),
                    ),
                    _actionCard(
                      icon: Icons.travel_explore_rounded,
                      title: 'بحث مواقع الترجمة',
                      subtitle: '13 موقع وبوابة مدمجة',
                      color: AppColors.violet,
                      onTap: () {
                        ref.read(studioInitialTabProvider.notifier).state = 2;
                        ref.read(mainShellTabProvider.notifier).state = 2;
                      },
                    ),
                    _actionCard(
                      icon: Icons.translate_rounded,
                      title: 'تحويل لغة الترجمة',
                      subtitle: 'ترجمة دقيقة متعددة المحركات',
                      color: AppColors.accentNeon,
                      onTap: () {
                        ref.read(studioInitialTabProvider.notifier).state = 3;
                        ref.read(mainShellTabProvider.notifier).state = 2;
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 14),
                // Demo Launcher
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _playDemo(context, ref),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF312E81), Color(0xFF0E7490)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.smart_display_rounded, color: Colors.white, size: 32),
                        SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تجربة فورية مع فيديو وترجمة ملوّنة',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'اختبر سحب الترجمة، التلوين حسب المتحدث، والمزامنة الحية الآن',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 16),
                      ],
                    ),
                  ),
                ),

                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const Text(
                    'متابعة المشاهدة',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  ...recent.map(
                    (item) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0x336366F1),
                          child: Icon(Icons.play_arrow_rounded, color: AppColors.accent),
                        ),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: LinearProgressIndicator(
                            value: item.watchProgressFraction,
                            backgroundColor: Colors.white12,
                            color: AppColors.accent,
                            minHeight: 3,
                          ),
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VideoPlayerScreen(
                              videoPath: item.filePathOrUrl,
                              videoTitle: item.title,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],

                if (ws.hasCues) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.subtitles_rounded, color: AppColors.accent),
                      title: Text('ملف الترجمة المفتوح: ${ws.fileName}'),
                      subtitle: Text(
                        '${ws.cues.length} سطر • صحة ${ws.healthReport.overallScore}% • الخط: ${ws.style.fontFamily}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                      trailing: TextButton(
                        onPressed: () {
                          ref.read(studioInitialTabProvider.notifier).state = 0;
                          ref.read(mainShellTabProvider.notifier).state = 2;
                        },
                        child: const Text('فتح'),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
