import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/library/library_repository.dart';
import '../../../network/presentation/screens/network_hub_screen.dart';
import '../../../player/presentation/video_player_screen.dart';
import '../../domain/models/media_category.dart';
import '../../domain/models/media_item.dart';

/// Persisted, searchable, filterable Media Library Screen.
class NetflixStyleLibraryScreen extends ConsumerStatefulWidget {
  const NetflixStyleLibraryScreen({super.key});

  @override
  ConsumerState<NetflixStyleLibraryScreen> createState() =>
      _NetflixStyleLibraryScreenState();
}

class _NetflixStyleLibraryScreenState
    extends ConsumerState<NetflixStyleLibraryScreen> {
  MediaCategory _selectedCategory = MediaCategory.home;
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndPlayLocalVideo() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp4', 'mkv', 'avi', 'mov', 'webm', 'flv', 'ts', 'm4v'],
    );
    if (result.isNotEmpty && result.first.path != null && mounted) {
      final file = result.first;
      ref.read(libraryProvider.notifier).addOrPlay(
            pathOrUrl: file.path!,
            title: file.name,
          );
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            videoPath: file.path!,
            videoTitle: file.name,
          ),
        ),
      );
    }
  }

  List<MediaItem> _filterItems(List<MediaItem> all) {
    Iterable<MediaItem> filtered = all;
    switch (_selectedCategory) {
      case MediaCategory.continueWatching:
        filtered = filtered.where((m) => m.hasStartedWatching);
        break;
      case MediaCategory.unwatched:
        filtered = filtered.where((m) => !m.hasStartedWatching);
        break;
      case MediaCategory.anime:
        filtered = filtered.where((m) => m.type == MediaType.anime);
        break;
      case MediaCategory.movies:
        filtered = filtered.where((m) => m.type == MediaType.movie);
        break;
      case MediaCategory.tvShows:
        filtered = filtered.where((m) => m.type == MediaType.tvShow);
        break;
      case MediaCategory.audio:
        filtered = filtered.where((m) => m.type == MediaType.music);
        break;
      case MediaCategory.favorites:
        filtered = filtered.where((m) => m.isFavorite);
        break;
      default:
        break;
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered.where(
        (m) =>
            m.title.toLowerCase().contains(q) ||
            m.videoCodec.toLowerCase().contains(q) ||
            m.resolution.toLowerCase().contains(q),
      );
    }

    return filtered.toList();
  }

  void _play(MediaItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          videoPath: item.filePathOrUrl,
          videoTitle: item.title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allItems = ref.watch(libraryProvider);
    final items = _filterItems(allItems);

    final categories = const [
      MediaCategory.home,
      MediaCategory.continueWatching,
      MediaCategory.favorites,
      MediaCategory.anime,
      MediaCategory.movies,
      MediaCategory.tvShows,
      MediaCategory.unwatched,
      MediaCategory.audio,
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'ابحث في المكتبة...',
                  border: InputBorder.none,
                ),
              )
            : const Text(
                'مكتبة الوسائط',
                style: TextStyle(fontWeight: FontWeight.bold),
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
            tooltip: 'مركز الشبكات والتنزيلات',
            icon: const Icon(Icons.hub_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NetworkHubScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'إضافة فيديو محلي',
            icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.accent),
            onPressed: _pickAndPlayLocalVideo,
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter chips
          SizedBox(
            height: 46,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = categories[i];
                final selected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat.label.split('(').first.trim()),
                  selected: selected,
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.surfaceVariant,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                );
              },
            ),
          ),

          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.video_library_outlined,
                          size: 56,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'لا توجد وسائط في هذا التصنيف',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          children: [
                            FilledButton.icon(
                              icon: const Icon(Icons.folder_open_rounded),
                              label: const Text('فتح فيديو محلي'),
                              onPressed: _pickAndPlayLocalVideo,
                            ),
                            if (allItems.isEmpty)
                              OutlinedButton(
                                onPressed: () => ref
                                    .read(libraryProvider.notifier)
                                    .restoreDemoItems(),
                                child: const Text('استعادة النماذج التجريبية'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final item = items[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _play(item),
                          child: Column(
                            children: [
                              ListTile(
                                leading: Container(
                                  width: 56,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: item.backdropPath != null
                                      ? ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: Image.network(
                                            item.backdropPath!,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => const Icon(
                                              Icons.movie_rounded,
                                              color: AppColors.accent,
                                            ),
                                          ),
                                        )
                                      : const Icon(
                                          Icons.movie_rounded,
                                          color: AppColors.accent,
                                        ),
                                ),
                                title: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  '${item.resolution} • ${item.videoCodec}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'مفضلة',
                                      icon: Icon(
                                        item.isFavorite
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: item.isFavorite
                                            ? AppColors.rose
                                            : AppColors.textMuted,
                                      ),
                                      onPressed: () => ref
                                          .read(libraryProvider.notifier)
                                          .toggleFavorite(item.id),
                                    ),
                                    IconButton(
                                      tooltip: 'حذف من المكتبة',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 20,
                                        color: AppColors.textMuted,
                                      ),
                                      onPressed: () => ref
                                          .read(libraryProvider.notifier)
                                          .removeItem(item.id),
                                    ),
                                  ],
                                ),
                              ),
                              if (item.hasStartedWatching)
                                LinearProgressIndicator(
                                  value: item.watchProgressFraction,
                                  minHeight: 3,
                                  backgroundColor: Colors.white10,
                                  color: AppColors.accent,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
