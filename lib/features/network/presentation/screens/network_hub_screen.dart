import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/downloads/download_manager.dart';
import '../../../../core/preferences/app_preferences.dart';
import '../../../player/presentation/video_player_screen.dart';
import '../../domain/models/download_task.dart';

/// Working Network Hub: direct HTTP/HLS/DASH/RTSP/RTMP/UDP/MMS/FTP streaming launcher,
/// persisted recent streams history, and real background HTTP downloader.
class NetworkHubScreen extends ConsumerStatefulWidget {
  const NetworkHubScreen({super.key});

  @override
  ConsumerState<NetworkHubScreen> createState() => _NetworkHubScreenState();
}

class _NetworkHubScreenState extends ConsumerState<NetworkHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController();
  List<Map<String, dynamic>> _recentStreams = const [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadRecentStreams();
  }

  void _loadRecentStreams() {
    try {
      final saved = ref.read(appPreferencesProvider).loadSavedStreamsJson();
      _recentStreams = List<Map<String, dynamic>>.from(saved);
    } catch (_) {}
  }

  Future<void> _recordRecentStream(String url, String title) async {
    final entry = {
      'url': url,
      'title': title,
      'playedAt': DateTime.now().toIso8601String(),
    };
    final next = [
      entry,
      ..._recentStreams.where((item) => item['url'] != url),
    ].take(20).toList();
    if (mounted) {
      setState(() => _recentStreams = next);
    }
    try {
      await ref.read(appPreferencesProvider).saveSavedStreamsJson(next);
    } catch (_) {}
  }

  Future<void> _removeRecentStream(String url) async {
    final next = _recentStreams.where((item) => item['url'] != url).toList();
    if (mounted) {
      setState(() => _recentStreams = next);
    }
    try {
      await ref.read(appPreferencesProvider).saveSavedStreamsJson(next);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    _urlCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  static const List<String> _streamSchemes = [
    'http://',
    'https://',
    'rtsp://',
    'rtmp://',
    'udp://',
    'mms://',
    'ftp://',
  ];

  void _streamUrl({String? overrideUrl, String? overrideTitle}) {
    final url = (overrideUrl ?? _urlCtrl.text).trim();
    final lower = url.toLowerCase();
    final valid = url.isNotEmpty && _streamSchemes.any(lower.startsWith);
    if (!valid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أدخل رابط بث صحيح (http/https/rtsp/rtmp/udp/mms/ftp)',
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    final title = (overrideTitle ?? _titleCtrl.text).trim().isNotEmpty
        ? (overrideTitle ?? _titleCtrl.text).trim()
        : 'بث مباشر';
    _recordRecentStream(url, title);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(videoPath: url, videoTitle: title),
      ),
    );
  }

  Future<void> _downloadUrl() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل رابط ملف مباشر صحيح للتنزيل'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    final fallbackName = Uri.tryParse(url)?.pathSegments.lastWhere(
          (s) => s.isNotEmpty,
          orElse: () => 'video.mp4',
        ) ??
        'video.mp4';
    final title = _titleCtrl.text.trim().isNotEmpty
        ? _titleCtrl.text.trim()
        : fallbackName;
    await ref.read(downloadManagerProvider.notifier).startDownload(
          url: url,
          title: title,
        );
    _tabController.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    final downloads = ref.watch(downloadManagerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'البث المباشر والتنزيلات',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.accent,
          labelColor: AppColors.accent,
          unselectedLabelColor: AppColors.textSecondary,
          tabs: [
            const Tab(icon: Icon(Icons.link_rounded), text: 'بث أو تنزيل رابط'),
            Tab(
              icon: const Icon(Icons.download_rounded),
              text: 'التنزيلات (${downloads.length})',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _urlCtrl,
                decoration: InputDecoration(
                  labelText:
                      'رابط الفيديو أو البث (HLS/DASH/RTSP/RTMP/UDP/MMS/FTP)',
                  hintText: 'https://example.com/movie.mkv  أو  rtsp://...',
                  prefixIcon: const Icon(Icons.link_rounded, color: AppColors.accent),
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: 'اسم اختياري للعرض والحفظ',
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('تشغيل مباشر'),
                      onPressed: _streamUrl,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        side: const BorderSide(color: AppColors.accent),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('تنزيل للجهاز'),
                      onPressed: _downloadUrl,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: const Text(
                  'ملاحظة هندسية: البث المباشر يدعم HTTP/HTTPS وHLS وDASH وRTSP وRTMP وUDP وMMS وFTP عبر libmpv. التنزيل للجهاز مخصص لروابط HTTP/HTTPS المباشرة.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ),
              if (_recentStreams.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text(
                  'الروابط الأخيرة',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                for (final item in _recentStreams)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.history_rounded,
                        color: AppColors.accent,
                      ),
                      title: Text(
                        (item['title'] as String?) ?? 'بث مباشر',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        (item['url'] as String?) ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'حذف الرابط',
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () {
                          final u = item['url'] as String?;
                          if (u != null) _removeRecentStream(u);
                        },
                      ),
                      onTap: () {
                        final u = item['url'] as String?;
                        if (u != null && u.isNotEmpty) {
                          _streamUrl(
                            overrideUrl: u,
                            overrideTitle: item['title'] as String?,
                          );
                        }
                      },
                    ),
                  ),
              ],
            ],
          ),
          downloads.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد تنزيلات حالياً.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: downloads.length,
                  itemBuilder: (_, i) {
                    final task = downloads[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    task.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                Text(
                                  task.status == DownloadStatus.completed
                                      ? 'مكتمل ✓'
                                      : (task.status == DownloadStatus.failed
                                          ? 'فشل'
                                          : task.progressPercentage),
                                  style: TextStyle(
                                    color: task.status == DownloadStatus.completed
                                        ? AppColors.success
                                        : (task.status == DownloadStatus.failed
                                            ? AppColors.error
                                            : AppColors.accent),
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: task.totalBytes > 0
                                  ? task.progressFraction
                                  : (task.status == DownloadStatus.completed ? 1.0 : null),
                              color: AppColors.accent,
                              backgroundColor: Colors.white12,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  '${(task.speedKbps / 1024).toStringAsFixed(2)} MB/s',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const Spacer(),
                                if (task.status == DownloadStatus.completed)
                                  TextButton.icon(
                                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                    label: const Text('تشغيل'),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => VideoPlayerScreen(
                                            videoPath: task.localDestinationPath,
                                            videoTitle: task.title,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                if (task.status == DownloadStatus.downloading)
                                  TextButton(
                                    onPressed: () => ref
                                        .read(downloadManagerProvider.notifier)
                                        .cancelDownload(task.id),
                                    child: const Text('إلغاء'),
                                  ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                  onPressed: () => ref
                                      .read(downloadManagerProvider.notifier)
                                      .removeTask(task.id),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }
}
