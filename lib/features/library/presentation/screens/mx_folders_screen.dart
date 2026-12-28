import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ai/realtime_coloring_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/library/library_repository.dart';
import '../../../../core/library/local_media_scanner.dart';
import '../../../../core/preferences/settings_provider.dart';
import '../../../../core/subtitles/subtitle_providers.dart';
import '../../../home/presentation/home_screen.dart';
import '../../../player/presentation/video_player_screen.dart';
import '../../../player/presentation/widgets/realtime_ai_coloring_sheet.dart';
import '../../domain/models/media_item.dart';
import 'mx_folder_videos_screen.dart';
import 'mx_navigation_drawer.dart';

/// Authentic MX Player Primary Screen:
/// - Local Folders / All Videos view toggle
/// - List / Grid layout switch & Sort bottom sheet (Name / Date / Size / Duration)
/// - Live search bar, pull-to-refresh storage scan, custom folder picker
/// - Compact 1-tap Live AI Auto-Coloring Demo launcher
/// - Iconic circular Resume Floating Action Button (FAB)
/// - Slide-out MX Navigation Drawer
class MxFoldersScreen extends ConsumerStatefulWidget {
  const MxFoldersScreen({super.key});

  @override
  ConsumerState<MxFoldersScreen> createState() => _MxFoldersScreenState();
}

class _MxFoldersScreenState extends ConsumerState<MxFoldersScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _searchOpen = false;
  String _searchQuery = '';
  String _activeFilter = 'all'; // all | continue | new | favorites | anime

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openLocalFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        ...LocalMediaScannerNotifier.videoExtensions,
        ...LocalMediaScannerNotifier.audioExtensions,
      ],
    );
    if (files.isEmpty || files.first.path == null || !mounted) return;
    final f = files.first;
    ref.read(libraryProvider.notifier).addOrPlay(
          pathOrUrl: f.path!,
          title: f.name,
        );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          videoPath: f.path!,
          videoTitle: f.name,
        ),
      ),
    );
  }

  void _launchLiveAiDemo() {
    ref
        .read(subtitleWorkspaceProvider.notifier)
        .loadContent(HomeScreen.sampleSrtContent, fileName: 'vela_demo_ar.srt');
    final cfg = ref.read(realtimeColoringProvider).config;
    if (!cfg.enabled) {
      ref
          .read(realtimeColoringProvider.notifier)
          .updateConfig(cfg.copyWith(enabled: true));
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const VideoPlayerScreen(
          videoPath: HomeScreen.demoVideoUrl,
          videoTitle: 'Big Buck Bunny (Demo + Live AI ColorNet)',
        ),
      ),
    );
  }

  void _showViewSortSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final s = ref.watch(appSettingsProvider);
          final n = ref.read(appSettingsProvider.notifier);
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'خيارات العرض والترتيب (View & Sort)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'وضع العرض',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'folders',
                        icon: Icon(Icons.folder_outlined, size: 17),
                        label: Text('مجلدات'),
                      ),
                      ButtonSegment(
                        value: 'allFiles',
                        icon: Icon(Icons.video_collection_outlined, size: 17),
                        label: Text('كل الفيديوهات'),
                      ),
                    ],
                    selected: {s.mxViewMode},
                    onSelectionChanged: (sel) {
                      n.setMxViewMode(sel.first);
                      setState(() {
                        _activeFilter =
                            sel.first == 'folders' ? 'all' : 'allVideos';
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'التخطيط',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'list',
                        icon: Icon(Icons.view_list_rounded, size: 17),
                        label: Text('قائمة'),
                      ),
                      ButtonSegment(
                        value: 'grid',
                        icon: Icon(Icons.grid_view_rounded, size: 17),
                        label: Text('شبكة'),
                      ),
                    ],
                    selected: {s.mxLayoutMode},
                    onSelectionChanged: (sel) => n.setMxLayoutMode(sel.first),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'الترتيب حسب',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final opt in const [
                        ('name', 'الاسم'),
                        ('date', 'التاريخ'),
                        ('size', 'الحجم'),
                        ('duration', 'المدة'),
                      ])
                        ChoiceChip(
                          label: Text(
                            opt.$2,
                            style: TextStyle(
                              color: s.mxSortField == opt.$1
                                  ? Colors.white
                                  : (isLight
                                      ? const Color(0xFF0F172A)
                                      : Colors.white70),
                            ),
                          ),
                          selected: s.mxSortField == opt.$1,
                          selectedColor: AppColors.primary,
                          onSelected: (_) => n.setMxSortField(opt.$1),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('ترتيب تصاعدي (A → Z)'),
                    value: s.mxSortAscending,
                    onChanged: n.setMxSortAscending,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<MediaFolder> _sortedFolders(List<MediaFolder> input, AppSettingsState s) {
    final q = _searchQuery.toLowerCase();
    final filtered = input.where((f) {
      if (q.isEmpty) return true;
      return f.name.toLowerCase().contains(q) ||
          f.videos.any((v) => v.item.title.toLowerCase().contains(q));
    }).toList();

    filtered.sort((a, b) {
      int cmp;
      switch (s.mxSortField) {
        case 'date':
          cmp = a.lastModified.compareTo(b.lastModified);
          break;
        case 'size':
          cmp = a.totalSizeBytes.compareTo(b.totalSizeBytes);
          break;
        case 'duration':
          final da = a.videos.fold<int>(0, (sum, v) => sum + v.item.durationMs);
          final db = b.videos.fold<int>(0, (sum, v) => sum + v.item.durationMs);
          cmp = da.compareTo(db);
          break;
        case 'name':
        default:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
      return s.mxSortAscending ? cmp : -cmp;
    });
    return filtered;
  }

  List<ScannedVideoEntry> _filteredVideos(
    List<ScannedVideoEntry> all,
    List<MediaItem> library,
    AppSettingsState s,
  ) {
    final libMap = {for (final m in library) m.filePathOrUrl: m};
    final q = _searchQuery.toLowerCase();
    final merged = all.map((e) {
      final live = libMap[e.item.filePathOrUrl];
      if (live == null) return e;
      return ScannedVideoEntry(
        item: e.item.copyWith(
          isFavorite: live.isFavorite,
          lastPositionMs: live.lastPositionMs,
          durationMs:
              live.durationMs > 0 ? live.durationMs : e.item.durationMs,
          lastWatchedAt: live.lastWatchedAt ?? e.item.lastWatchedAt,
        ),
        sizeBytes: e.sizeBytes,
        modifiedAt: e.modifiedAt,
        hasCompanionSubtitle: e.hasCompanionSubtitle,
        folderPath: e.folderPath,
        isAudioOnly: e.isAudioOnly,
      );
    });
    final list = merged.where((e) {
      if (q.isNotEmpty && !e.item.title.toLowerCase().contains(q)) {
        return false;
      }
      switch (_activeFilter) {
        case 'continue':
          return e.item.hasStartedWatching;
        case 'new':
          return !e.item.hasStartedWatching;
        case 'favorites':
          return e.item.isFavorite;
        case 'anime':
          return e.item.type == MediaType.anime;
        case 'audio':
          return e.isAudioOnly;
        default:
          return true;
      }
    }).toList();

    list.sort((a, b) {
      int cmp;
      switch (s.mxSortField) {
        case 'date':
          cmp = a.modifiedAt.compareTo(b.modifiedAt);
          break;
        case 'size':
          cmp = a.sizeBytes.compareTo(b.sizeBytes);
          break;
        case 'duration':
          cmp = a.item.durationMs.compareTo(b.item.durationMs);
          break;
        case 'name':
        default:
          cmp = a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
      }
      return s.mxSortAscending ? cmp : -cmp;
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final scanState = ref.watch(localMediaFoldersProvider);
    final settings = ref.watch(appSettingsProvider);
    final library = ref.watch(libraryProvider);
    final rt = ref.watch(realtimeColoringProvider);

    final showFolders = settings.mxViewMode == 'folders' && _activeFilter == 'all';
    final isGrid = settings.mxLayoutMode == 'grid';

    final folders = _sortedFolders(scanState.folders, settings);
    final allVideos = _filteredVideos(scanState.allVideos, library, settings);
    final playlist = allVideos.map((e) => e.item).toList();

    // Find most recently watched item for MX Resume FAB
    final resumeCandidate = library
        .where((m) => m.hasStartedWatching && !m.isCompleted)
        .toList()
      ..sort((a, b) => (b.lastWatchedAt ?? b.addedAt)
          .compareTo(a.lastWatchedAt ?? a.addedAt));
    final fabItem = resumeCandidate.firstOrNull ?? library.firstOrNull;

    return Scaffold(
      drawer: const MxNavigationDrawer(),
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'ابحث في المجلدات والفيديوهات...',
                  border: InputBorder.none,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/branding/vela_logo.png',
                      width: 26,
                      height: 26,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.play_circle_filled_rounded,
                        color: AppColors.accent,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Vela Player',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                ],
              ),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'إغلاق البحث' : 'بحث',
            icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
          IconButton(
            tooltip: 'العرض والترتيب',
            icon: Icon(
              isGrid ? Icons.grid_view_rounded : Icons.view_list_rounded,
            ),
            onPressed: _showViewSortSheet,
          ),
          IconButton(
            tooltip: 'إعادة فحص الذاكرة',
            icon: scanState.isScanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            onPressed: scanState.isScanning
                ? null
                : () => ref
                    .read(localMediaFoldersProvider.notifier)
                    .scan(requestPermission: true),
          ),
          IconButton(
            tooltip: 'فتح ملف فيديو',
            icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.accent),
            onPressed: _openLocalFile,
          ),
        ],
      ),
      floatingActionButton: fabItem == null
          ? null
          : FloatingActionButton(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              tooltip: 'استئناف آخر فيديو',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VideoPlayerScreen(
                    videoPath: fabItem.filePathOrUrl,
                    videoTitle: fabItem.title,
                  ),
                ),
              ),
              child: const Icon(Icons.play_arrow_rounded, size: 32),
            ),
      body: Column(
        children: [
          // Compact Live AI Auto-Coloring Status & Demo Launcher Strip
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _launchLiveAiDemo,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1E1B4B), Color(0xFF0C4A6E)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: AppColors.accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rt.config.enabled
                                ? 'التلوين اللحظي التلقائي AI نشط (شعر/عين)'
                                : 'التلوين اللحظي AI متوقف — اضغط للتجربة',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'نموذج VelaColorNet v${rt.modelVersion} • ${rt.corpusCount} نمط ترجمة ملونة • اضغط لتشغيل العرض التجريبي',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إعدادات التلوين اللحظي',
                      icon: const Icon(Icons.tune_rounded, color: AppColors.accent, size: 20),
                      onPressed: () => RealtimeAiColoringSheet.show(context),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // MX Filter Chips Row
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              children: [
                _filterChip('all', 'المجلدات', selectedOverride: showFolders),
                _filterChip(
                  'allVideos',
                  'الكل',
                  selectedOverride: _activeFilter == 'allVideos' ||
                      (_activeFilter == 'all' &&
                          settings.mxViewMode == 'allFiles'),
                ),
                _filterChip('continue', 'متابعة المشاهدة'),
                _filterChip('new', 'جديد'),
                _filterChip('favorites', 'المفضلة'),
                _filterChip('anime', 'الأنمي'),
                _filterChip('audio', 'صوتيات'),
              ],
            ),
          ),

          if (scanState.permissionDenied)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Material(
                color: AppColors.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.folder_off_rounded, color: AppColors.warning),
                  title: const Text(
                    'صلاحية قراءة الفيديوهات غير مفعّلة',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  trailing: TextButton(
                    onPressed: () => ref
                        .read(localMediaFoldersProvider.notifier)
                        .scan(requestPermission: true),
                    child: const Text('السماح'),
                  ),
                ),
              ),
            ),

          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref
                  .read(localMediaFoldersProvider.notifier)
                  .scan(requestPermission: true),
              child: showFolders
                  ? _buildFoldersBody(folders, isGrid)
                  : _buildVideosBody(allVideos, playlist, isGrid),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String id, String label, {bool? selectedOverride}) {
    final selected = selectedOverride ?? (_activeFilter == id);
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: selected
                ? Colors.white
                : (isLight ? const Color(0xFF0F172A) : Colors.white70),
          ),
        ),
        selected: selected,
        selectedColor: AppColors.primary,
        backgroundColor: isLight
            ? const Color(0xFFE2E8F0)
            : AppColors.surfaceVariant,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          if (id == 'all') {
            ref.read(appSettingsProvider.notifier).setMxViewMode('folders');
          } else if (id == 'allVideos') {
            ref.read(appSettingsProvider.notifier).setMxViewMode('allFiles');
          }
          setState(() => _activeFilter = id);
        },
      ),
    );
  }

  Widget _buildFoldersBody(List<MediaFolder> folders, bool isGrid) {
    if (folders.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.folder_open_rounded, size: 58, color: AppColors.textMuted),
          const SizedBox(height: 12),
          const Text(
            'لم يُعثر على مجلدات فيديو بعد',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          Center(
            child: FilledButton.icon(
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('إضافة مجلد يدوياً'),
              onPressed: () async {
                final dir = await FilePicker.getDirectoryPath();
                if (dir != null && dir.isNotEmpty) {
                  ref.read(appSettingsProvider.notifier).addCustomScanFolder(dir);
                  ref.read(localMediaFoldersProvider.notifier).scan();
                }
              },
            ),
          ),
        ],
      );
    }

    if (isGrid) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 88),
        itemCount: folders.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.18,
        ),
        itemBuilder: (_, i) => _buildFolderTile(folders[i], isGrid: true),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 88),
      itemCount: folders.length,
      itemBuilder: (_, i) => _buildFolderTile(folders[i], isGrid: false),
    );
  }

  Widget _buildFolderTile(MediaFolder folder, {required bool isGrid}) {
    void openFolder() {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MxFolderVideosScreen(folder: folder),
        ),
      );
    }

    final iconStack = Stack(
      alignment: Alignment.center,
      children: [
        Icon(
          folder.isVirtual ? Icons.smart_display_rounded : Icons.folder_rounded,
          color: folder.isVirtual ? AppColors.accent : AppColors.primaryLight,
          size: isGrid ? 52 : 46,
        ),
        if (!folder.isVirtual)
          Positioned(
            bottom: 7,
            child: Text(
              '${folder.videos.length}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0A0D16),
              ),
            ),
          ),
      ],
    );

    if (isGrid) {
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: openFolder,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    iconStack,
                    const Spacer(),
                    if (folder.unwatchedCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${folder.unwatchedCount} جديد',
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: AppColors.accent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                Text(
                  folder.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  '${folder.videos.length} فيديو'
                  '${folder.totalSizeBytes > 0 ? ' • ${folder.formattedSize}' : ''}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
        leading: iconStack,
        title: Row(
          children: [
            Flexible(
              child: Text(
                folder.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
            if (folder.unwatchedCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${folder.unwatchedCount} جديد',
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.primaryLight,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          '${folder.videos.length} فيديو'
          '${folder.totalSizeBytes > 0 ? ' • ${folder.formattedSize}' : ''}',
          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'playAll' && folder.videos.isNotEmpty) {
              final pl = folder.videos.map((e) => e.item).toList();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VideoPlayerScreen(
                    videoPath: pl.first.filePathOrUrl,
                    videoTitle: pl.first.title,
                    playlist: pl,
                    initialIndex: 0,
                  ),
                ),
              );
            } else if (v == 'remove') {
              ref
                  .read(appSettingsProvider.notifier)
                  .removeCustomScanFolder(folder.path);
              ref.read(localMediaFoldersProvider.notifier).scan();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'playAll', child: Text('تشغيل الكل')),
            if (!folder.isVirtual)
              const PopupMenuItem(
                value: 'remove',
                child: Text('إزالة من المجلدات المخصصة'),
              ),
          ],
        ),
        onTap: openFolder,
      ),
    );
  }

  Widget _buildVideosBody(
    List<ScannedVideoEntry> list,
    List<MediaItem> playlist,
    bool isGrid,
  ) {
    if (list.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد فيديوهات في هذا التصنيف',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    if (isGrid) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 88),
        itemCount: list.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.92,
        ),
        itemBuilder: (_, i) => RepaintBoundary(
          child: MxVideoTile(
            entry: list[i],
            playlist: playlist,
            indexInPlaylist: i,
            isGrid: true,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 88),
      itemCount: list.length,
      itemBuilder: (_, i) => RepaintBoundary(
        child: MxVideoTile(
          entry: list[i],
          playlist: playlist,
          indexInPlaylist: i,
        ),
      ),
    );
  }
}
