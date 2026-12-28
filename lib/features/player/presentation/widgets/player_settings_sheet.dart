import 'package:flutter/material.dart';
import 'package:player/player.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/player/player_service.dart';

/// Bottom sheet for Decoder switching, Aspect Ratio, A-B Repeat, and Kids Lock.
class PlayerSettingsSheet extends StatelessWidget {
  final PlayerService playerService;
  final VoidCallback? onEnableKidsLock;

  const PlayerSettingsSheet({
    super.key,
    required this.playerService,
    this.onEnableKidsLock,
  });

  static Future<void> show(
    BuildContext context,
    PlayerService playerService, {
    VoidCallback? onEnableKidsLock,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => PlayerSettingsSheet(
        playerService: playerService,
        onEnableKidsLock: onEnableKidsLock,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: playerService,
      builder: (context, _) {
        final state = playerService.state;

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          decoration: const BoxDecoration(
            color: Color(0xFF0F111A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: Colors.white12, width: 0.5)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.tune_rounded, color: AppColors.primaryLight),
                      SizedBox(width: 8),
                      Text(
                        'إعدادات المشغل المتقدمة',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(color: Colors.white10),

              // 1. Decoder Engine Mode (HW / HW+ / SW)
              const Text(
                'محرك فك الترميز (Decoder Engine):',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: DecoderMode.values.map((mode) {
                  final isSelected = state.decoderMode == mode;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: isSelected
                              ? AppColors.primary.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.04),
                          side: BorderSide(
                            color: isSelected
                                ? AppColors.primary
                                : Colors.white10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => playerService.setDecoderMode(mode),
                        child: Text(
                          mode.labelAr,
                          style: TextStyle(
                            color: isSelected ? Colors.white : Colors.white60,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // 2. Aspect Ratio Mode
              const Text(
                'نسبة أبعاد الشاشة (Aspect Ratio):',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final mode in VideoAspectMode.values)
                      _buildAspectChip(
                        mode.labelAr,
                        mode,
                        state.aspectMode,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 3. A-B Repeat Loop
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.repeat_one_rounded,
                              color: AppColors.accent,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'تكرار مقطع (A-B Repeat) لتعلم اللغات',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        if (state.abRepeat.isActive)
                          TextButton(
                            onPressed: playerService.clearAbRepeat,
                            child: const Text(
                              'إلغاء التكرار',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: state.abRepeat.pointA != null
                                  ? AppColors.primary
                                  : Colors.white12,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.flag_outlined, size: 16),
                            label: Text(
                              state.abRepeat.pointA != null
                                  ? 'نقطة A: ${_formatDuration(state.abRepeat.pointA!)}'
                                  : 'تحديد نقطة A',
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: playerService.setAbRepeatPointA,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: state.abRepeat.pointB != null
                                  ? AppColors.accent
                                  : Colors.white12,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(
                              Icons.sports_score_outlined,
                              size: 16,
                            ),
                            label: Text(
                              state.abRepeat.pointB != null
                                  ? 'نقطة B: ${_formatDuration(state.abRepeat.pointB!)}'
                                  : 'تحديد نقطة B',
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: state.abRepeat.pointA != null
                                ? playerService.setAbRepeatPointB
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Frame Step (-1 / +1)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.burst_mode_rounded,
                      color: AppColors.primaryLight,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'تخطي إطار بإطار (Frame Step):',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.skip_previous_rounded, size: 16),
                      label: const Text('-1', style: TextStyle(fontSize: 12)),
                      onPressed: playerService.stepFrameBackward,
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.skip_next_rounded, size: 16),
                      label: const Text('+1', style: TextStyle(fontSize: 12)),
                      onPressed: playerService.stepFrameForward,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 5. Picture & Color Controls
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.display_settings_rounded,
                              color: AppColors.accent,
                              size: 19,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'ضبط الصورة والألوان (Picture)',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        if (state.hasPictureAdjustments)
                          TextButton(
                            onPressed: playerService.resetVideoPictureControls,
                            child: const Text(
                              'إعادة ضبط',
                              style: TextStyle(
                                color: AppColors.accent,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    _pictureSlider(
                      label: 'السطوع',
                      value: state.videoBrightness,
                      onChanged: playerService.setVideoBrightness,
                    ),
                    _pictureSlider(
                      label: 'التباين',
                      value: state.videoContrast,
                      onChanged: playerService.setVideoContrast,
                    ),
                    _pictureSlider(
                      label: 'التشبع',
                      value: state.videoSaturation,
                      onChanged: playerService.setVideoSaturation,
                    ),
                    _pictureSlider(
                      label: 'غاما (Gamma)',
                      value: state.videoGamma,
                      onChanged: playerService.setVideoGamma,
                    ),
                    _pictureSlider(
                      label: 'درجة اللون (Hue)',
                      value: state.videoHue,
                      onChanged: playerService.setVideoHue,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'تنعيم التدرجات للأنمي (Anime Deband)',
                        style: TextStyle(color: Colors.white, fontSize: 12.5),
                      ),
                      value: state.debandEnabled,
                      onChanged: (_) => playerService.toggleDeband(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 6. Embedded Chapters List
              if (state.chapters.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.bookmarks_rounded,
                            color: AppColors.primaryLight,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'فصول الفيديو (Chapters)',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (int i = 0; i < state.chapters.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Text(
                            _formatDuration(state.chapters[i].start),
                            style: const TextStyle(
                              color: AppColors.accent,
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          title: Text(
                            state.chapters[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                            ),
                          ),
                          onTap: () => playerService.seekToChapter(i),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // 7. Kids Lock Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber.shade900.withValues(
                      alpha: 0.3,
                    ),
                    foregroundColor: Colors.amberAccent,
                    side: const BorderSide(color: Colors.amberAccent),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.lock_outline_rounded),
                  label: const Text(
                    'قفل الأطفال (تجميد اللمس على الشاشة)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    if (onEnableKidsLock != null) {
                      onEnableKidsLock!();
                    } else {
                      playerService.setKidsLocked(true);
                    }
                  },
                ),
              ),
              const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _pictureSlider({
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 2.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              activeTrackColor: AppColors.accent,
              inactiveTrackColor: Colors.white12,
              thumbColor: Colors.white,
            ),
            child: Slider(
              min: -100,
              max: 100,
              value: value.clamp(-100.0, 100.0),
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            value.round().toString(),
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontFamily: 'monospace',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAspectChip(
    String label,
    VideoAspectMode mode,
    VideoAspectMode current,
  ) {
    final isSelected = current == mode;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        selectedColor: AppColors.primary,
        backgroundColor: Colors.white10,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : Colors.white70,
          fontSize: 12,
        ),
        onSelected: (selected) {
          if (selected) {
            playerService.setAspectMode(mode);
          }
        },
      ),
    );
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
