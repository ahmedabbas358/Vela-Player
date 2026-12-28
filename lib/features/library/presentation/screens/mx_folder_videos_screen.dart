import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/library/library_repository.dart';
import '../../../../core/library/local_media_scanner.dart';
import '../../../../core/preferences/app_preferences.dart';
import '../../../../core/preferences/settings_provider.dart';
import '../../../player/presentation/video_player_screen.dart';
import '../../domain/models/media_item.dart';

/// Shared MX Player-style video card / row tile used inside both MxFoldersScreen ("All")
/// and MxFolderVideosScreen (single folder drill-down).
class MxVideoTile extends ConsumerWidget {
  final ScannedVideoEntry entry;
  final List<MediaItem> playlist;
  final int indexInPlaylist;
  final bool isGrid;
  final VoidCallback? onPlayFromStart;

  const MxVideoTile({
    super.key,
    required this.entry,
    required this.playlist,
    required this.indexInPlaylist,
    this.isGrid = false,
    this.onPlayFromStart,
  });

  String _formatDuration(int ms) {
    if (ms <= 0) return '';
    final d = Duration(milliseconds: ms);
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  void _open(BuildContext context, {bool fromStart = false}) {
    if (fromStart && onPlayFromStart != null) {
      onPlayFromStart!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          videoPath: entry.item.filePathOrUrl,
          videoTitle: entry.item.title,
          playlist: playlist,
          initialIndex: indexInPlaylist,
        ),
      ),
    );
  }

  void _showProperties(BuildContext context) {
    final item = entry.item;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('خصائص الملف (Properties)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _propRow('الاسم', item.title),
            _propRow('المسار', item.filePathOrUrl),
            _propRow('الحجم', entry.formattedSize),
            _propRow('الدقة', item.resolution),
            _propRow('الترميز', item.videoCodec),
            if (item.durationMs > 0)
              _propRow('المدة', _formatDuration(item.durationMs)),
            _propRow(
              'ترجمة مجاورة',
              entry.hasCompanionSubtitle ? 'موجودة (تُحمّل تلقائياً)' : 'غير موجودة',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Widget _propRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
          children: [
            TextSpan(
              text: '$k: ',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.accent,
              ),
            ),
            TextSpan(
              text: v,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final live = library
        .where((m) => m.filePathOrUrl == entry.item.filePathOrUrl)
        .firstOrNull;
    final item = live != null
        ? entry.item.copyWith(
            isFavorite: live.isFavorite,
            lastPositionMs: live.lastPositionMs,
            durationMs:
                live.durationMs > 0 ? live.durationMs : entry.item.durationMs,
            lastWatchedAt: live.lastWatchedAt ?? entry.item.lastWatchedAt,
          )
        : entry.item;
    final isNew = !item.hasStartedWatching;
    final ext = item.filePathOrUrl.contains('.')
        ? item.filePathOrUrl.split('.').last.toUpperCase().split('?').first
        : item.videoCodec;
    final shortExt = ext.length <= 5 ? ext : 'VID';
    final durLabel = _formatDuration(item.durationMs);

    final thumbnail = AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF141824),
          borderRadius: BorderRadius.circular(10),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (entry.isAudioOnly)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      const Color(0xFF312E81),
                      AppColors.accent.withValues(alpha: 0.35),
                      const Color(0xFF0C111E),
                    ],
                  ),
                ),
                child: const Center(
                  child: Icon(
                    Icons.music_note_rounded,
                    color: AppColors.accentNeon,
                    size: 30,
                  ),
                ),
              )
            else if (item.backdropPath != null &&
                item.backdropPath!.startsWith('http'))
              Image.network(
                item.backdropPath!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: AppColors.accent,
                    size: 30,
                  ),
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.28),
                      const Color(0xFF0C111E),
                    ],
                  ),
                ),
                child: const Center(
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: AppColors.accent,
                    size: 28,
                  ),
                ),
              ),
            PositionedDirectional(
              top: 5,
              start: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  shortExt,
                  style: const TextStyle(
                    fontSize: 9,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            if (entry.hasCompanionSubtitle)
              PositionedDirectional(
                top: 5,
                end: 5,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'SUB',
                    style: TextStyle(
                      fontSize: 8.5,
                      color: Colors.black,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            if (durLabel.isNotEmpty)
              PositionedDirectional(
                bottom: item.hasStartedWatching ? 6 : 4,
                end: 4,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    durLabel,
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: Colors.white,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
            if (item.hasStartedWatching)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(
                  value: item.watchProgressFraction,
                  minHeight: 3.2,
                  backgroundColor: Colors.black54,
                  color: AppColors.accent,
                ),
              ),
          ],
        ),
      ),
    );

    if (isGrid) {
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                thumbnail,
                const SizedBox(height: 6),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    if (isNew)
                      Container(
                        margin: const EdgeInsetsDirectional.only(end: 5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'جديد',
                          style: TextStyle(
                            fontSize: 9,
                            color: AppColors.primaryLight,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        entry.sizeBytes > 0
                            ? entry.formattedSize
                            : item.resolution,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    _moreMenu(context, ref),
                  ],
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
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              SizedBox(width: 112, child: thumbnail),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (isNew)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'جديد',
                              style: TextStyle(
                                fontSize: 9.5,
                                color: AppColors.primaryLight,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        Text(
                          [
                            if (entry.sizeBytes > 0) entry.formattedSize,
                            item.resolution,
                            item.videoCodec,
                          ].join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'مفضلة',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  item.isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 19,
                  color: item.isFavorite ? AppColors.rose : AppColors.textMuted,
                ),
                onPressed: () =>
                    ref.read(libraryProvider.notifier).toggleFavoriteItem(item),
              ),
              _moreMenu(context, ref),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moreMenu(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded, size: 19),
      padding: EdgeInsets.zero,
      onSelected: (value) async {
        switch (value) {
          case 'play':
            _open(context);
            break;
          case 'restart':
            try {
              await ref
                  .read(appPreferencesProvider)
                  .setResumePosition(entry.item.filePathOrUrl, Duration.zero);
            } catch (_) {}
            if (context.mounted) _open(context);
            break;
          case 'props':
            _showProperties(context);
            break;
          case 'delete':
            ref.read(libraryProvider.notifier).removeItem(entry.item.id);
            break;
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'play', child: Text('تشغيل')),
        PopupMenuItem(value: 'restart', child: Text('تشغيل من البداية')),
        PopupMenuItem(value: 'props', child: Text('خصائص الملف')),
        PopupMenuItem(
          value: 'delete',
          child: Text('إزالة من القائمة', style: TextStyle(color: AppColors.error)),
        ),
      ],
    );
  }
}

/// MX Player drill-down screen displaying all videos inside a single local folder
/// with full playlist Next/Previous launch, List/Grid toggle, and search.
class MxFolderVideosScreen extends ConsumerStatefulWidget {
  final MediaFolder folder;

  const MxFolderVideosScreen({super.key, required this.folder});

  @override
  ConsumerState<MxFolderVideosScreen> createState() =>
      _MxFolderVideosScreenState();
}

class _MxFolderVideosScreenState extends ConsumerState<MxFolderVideosScreen> {
  bool _searching = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final scanState = ref.watch(localMediaFoldersProvider);
    final activeFolder = scanState.folders
            .where((f) => f.path == widget.folder.path)
            .firstOrNull ??
        widget.folder;
    final isGrid = settings.mxLayoutMode == 'grid';

    final list = activeFolder.videos.where((e) {
      if (_query.isEmpty) return true;
      return e.item.title.toLowerCase().contains(_query.toLowerCase());
    }).toList();

    final playlist = list.map((e) => e.item).toList();

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'ابحث داخل المجلد...',
                  border: InputBorder.none,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.folder.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    '${widget.folder.videos.length} فيديو'
                    '${widget.folder.totalSizeBytes > 0 ? ' • ${widget.folder.formattedSize}' : ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
        actions: [
          IconButton(
            tooltip: 'بحث',
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _searchCtrl.clear();
                  _query = '';
                }
              });
            },
          ),
          IconButton(
            tooltip: isGrid ? 'عرض قائمة' : 'عرض شبكة',
            icon: Icon(
              isGrid ? Icons.view_list_rounded : Icons.grid_view_rounded,
            ),
            onPressed: () => ref
                .read(appSettingsProvider.notifier)
                .setMxLayoutMode(isGrid ? 'list' : 'grid'),
          ),
        ],
      ),
      floatingActionButton: playlist.isEmpty
          ? null
          : FloatingActionButton(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              tooltip: 'تشغيل الكل',
              child: const Icon(Icons.play_arrow_rounded, size: 30),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VideoPlayerScreen(
                    videoPath: playlist.first.filePathOrUrl,
                    videoTitle: playlist.first.title,
                    playlist: playlist,
                    initialIndex: 0,
                  ),
                ),
              ),
            ),
      body: list.isEmpty
          ? const Center(
              child: Text(
                'لا توجد فيديوهات مطابقة',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            )
          : isGrid
              ? GridView.builder(
                  padding: const EdgeInsets.all(12),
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
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
                  itemCount: list.length,
                  itemBuilder: (_, i) => RepaintBoundary(
                    child: MxVideoTile(
                      entry: list[i],
                      playlist: playlist,
                      indexInPlaylist: i,
                    ),
                  ),
                ),
    );
  }
}
