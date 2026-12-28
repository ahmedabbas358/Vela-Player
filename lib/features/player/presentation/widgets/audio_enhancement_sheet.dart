import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:player/player.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/player/player_service.dart';

/// Modal bottom sheet for controlling 10-Band Equalizer, 200% Audio Boost, DSP filters,
/// channel downmix, HDMI passthrough, delay sync, and external audio tracks.
class AudioEnhancementSheet extends StatefulWidget {
  final PlayerService playerService;

  const AudioEnhancementSheet({super.key, required this.playerService});

  static Future<void> show(BuildContext context, PlayerService playerService) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => AudioEnhancementSheet(playerService: playerService),
    );
  }

  @override
  State<AudioEnhancementSheet> createState() => _AudioEnhancementSheetState();
}

class _AudioEnhancementSheetState extends State<AudioEnhancementSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.playerService,
      builder: (context, _) {
        final state = widget.playerService.state;

        return Container(
          height: MediaQuery.of(context).size.height * 0.78,
          decoration: const BoxDecoration(
            color: Color(0xFF0F111A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: Colors.white12, width: 0.5)),
          ),
          child: Column(
            children: [
              // Sheet Header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: Colors.white10, width: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: AppColors.primaryLight,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'استوديو الصوتيات المتقدم (Audio Studio)',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'تضخيم 200% • معادل 10 نطاقات • نقاء الصوت • مسار خارجي',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Tab Bar
              TabBar(
                controller: _tabController,
                indicatorColor: AppColors.primary,
                indicatorWeight: 3,
                labelColor: AppColors.primaryLight,
                unselectedLabelColor: Colors.white54,
                labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                tabs: const [
                  Tab(
                    icon: Icon(Icons.equalizer, size: 18),
                    text: 'المعادل (EQ)',
                  ),
                  Tab(
                    icon: Icon(Icons.volume_up_rounded, size: 18),
                    text: 'تضخيم ومؤثرات',
                  ),
                  Tab(
                    icon: Icon(Icons.audiotrack_rounded, size: 18),
                    text: 'المسارات والصوت الخارجي',
                  ),
                ],
              ),

              // Tab Contents
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: 10-Band Graphic Equalizer
                    _buildEqualizerTab(state),

                    // Tab 2: Audio Boost, DSP, Channels, Passthrough, Delay
                    _buildEnhancementsTab(state),

                    // Tab 3: Internal Tracks & External Audio File Loader
                    _buildTracksTab(state),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEqualizerTab(PlayerStateData state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Presets chips
        const Text(
          'الأنماط الجاهزة (Presets):',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: EqualizerPreset.allPresets.map((preset) {
              final isSelected = state.equalizerPreset.id == preset.id;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(preset.titleAr),
                  selected: isSelected,
                  selectedColor: AppColors.primary,
                  backgroundColor: Colors.white10,
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                  onSelected: (selected) {
                    if (selected) {
                      widget.playerService.setEqualizerPreset(preset);
                    }
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 24),

        // 10 Frequency Band Sliders
        const Text(
          'تعديل النطاقات الترددية (10-Band Gains):',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          height: 180,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(10, (index) {
              final freq = kEqualizerFrequencies[index];
              final gain = state.equalizerGains[index];
              final freqLabel = freq >= 1000 ? '${freq ~/ 1000}k' : '$freq';

              return Column(
                children: [
                  Text(
                    '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(0)}',
                    style: TextStyle(
                      color: gain > 0
                          ? AppColors.accent
                          : (gain < 0 ? Colors.orangeAccent : Colors.white54),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: SliderTheme(
                        data: SliderThemeData(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          activeTrackColor: AppColors.primary,
                          inactiveTrackColor: Colors.white12,
                          thumbColor: Colors.white,
                        ),
                        child: Slider(
                          value: gain,
                          min: -12.0,
                          max: 12.0,
                          onChanged: (val) {
                            widget.playerService.setBandGain(index, val);
                          },
                        ),
                      ),
                    ),
                  ),
                  Text(
                    freqLabel,
                    style: const TextStyle(color: Colors.white54, fontSize: 10),
                  ),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildEnhancementsTab(PlayerStateData state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 200% Audio Boost Slider
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: state.isAudioBoosted
                ? AppColors.primary.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: state.isAudioBoosted
                  ? AppColors.primary.withValues(alpha: 0.4)
                  : Colors.white10,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          state.isAudioBoosted
                              ? Icons.offline_bolt_rounded
                              : Icons.volume_up_rounded,
                          color: state.isAudioBoosted
                              ? AppColors.accent
                              : AppColors.primaryLight,
                        ),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: Text(
                            'مستوى الصوت ومضخم الصوت (Audio Boost)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: state.isAudioBoosted
                          ? AppColors.accent
                          : AppColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${state.volume.toInt()}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Slider(
                value: state.volume,
                min: 0.0,
                max: 200.0,
                activeColor: state.isAudioBoosted
                    ? AppColors.accent
                    : AppColors.primary,
                inactiveColor: Colors.white12,
                onChanged: (val) {
                  widget.playerService.setVolume(val);
                },
              ),
              if (state.isAudioBoosted)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    '⚡ تفعيل التضخيم العالي (+12dB Preamp Boost) مع حماية ضد تشويه الصوت (Soft Limiter).',
                    style: TextStyle(color: AppColors.accent, fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Night Mode Switch
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: SwitchListTile(
            secondary: const Icon(
              Icons.nights_stay_rounded,
              color: Colors.amberAccent,
            ),
            title: const Text(
              'الوضع الليلي (Night Mode)',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
              ),
            ),
            subtitle: const Text(
              'موازنة الصوت: رفع الهمس وخفض الانفجارات المفاجئة',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
            value: state.isNightMode,
            activeTrackColor: Colors.amberAccent,
            activeThumbColor: Colors.white,
            onChanged: (_) => widget.playerService.toggleNightMode(),
          ),
        ),
        const SizedBox(height: 12),

        // Voice Clarity & Loudness Norm
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(
                  Icons.record_voice_over_rounded,
                  color: AppColors.accent,
                ),
                title: const Text(
                  'توضيح الحوار والصوت البشري (Voice Clarity)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: const Text(
                  'رفع ترددات الكلام وخفض ضجيج الخلفية',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                value: state.voiceClarityEnabled,
                onChanged: (_) => widget.playerService.toggleVoiceClarity(),
              ),
              const Divider(height: 1, color: Colors.white10),
              SwitchListTile(
                secondary: const Icon(
                  Icons.auto_graph_rounded,
                  color: AppColors.primaryLight,
                ),
                title: const Text(
                  'توحيد مستوى الصوت (Loudness Norm R128)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: const Text(
                  'ثبات مستوى الصوت بين المقاطع الهادئة والعالية',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                value: state.loudnessNormEnabled,
                onChanged: (_) => widget.playerService.toggleLoudnessNorm(),
              ),
              const Divider(height: 1, color: Colors.white10),
              SwitchListTile(
                secondary: const Icon(
                  Icons.settings_input_hdmi_rounded,
                  color: Colors.tealAccent,
                ),
                title: const Text(
                  'تمرير الصوت الرقمي (HDMI Passthrough)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: const Text(
                  'AC3 / EAC3 / DTS / DTS-HD / TrueHD',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                value: state.audioPassthroughEnabled,
                onChanged: (_) =>
                    widget.playerService.toggleAudioPassthrough(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Audio Channel Routing / Downmix
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'توجيه القنوات الصوتية (Channels):',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: AudioChannelMode.values.map((mode) {
                  final selected = state.audioChannelMode == mode;
                  return ChoiceChip(
                    label: Text(mode.labelAr),
                    selected: selected,
                    selectedColor: AppColors.primary,
                    backgroundColor: Colors.white10,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontSize: 11.5,
                    ),
                    onSelected: (v) {
                      if (v) widget.playerService.setAudioChannelMode(mode);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Audio Delay (Sync) Adjustment
        Container(
          padding: const EdgeInsets.all(16),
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
                  const Text(
                    'تأخير / تقديم الصوت عن الصورة:',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    '${state.audioDelayMs > 0 ? '+' : ''}${state.audioDelayMs} ms',
                    style: const TextStyle(
                      color: AppColors.primaryLight,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white10,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      widget.playerService.setAudioDelay(
                        state.audioDelayMs - 100,
                      );
                    },
                    child: const Text('-100 ms'),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white10,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      widget.playerService.setAudioDelay(0);
                    },
                    child: const Text('إعادة ضبط (0)'),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white10,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      widget.playerService.setAudioDelay(
                        state.audioDelayMs + 100,
                      );
                    },
                    child: const Text('+100 ms'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickExternalAudioTrack() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: PlayerService.audioFileExtensions.toList(),
    );
    if (files.isEmpty || files.first.path == null) return;
    await widget.playerService.addExternalAudioTrack(files.first.path!);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحميل المسار الصوتي الخارجي: ${files.first.name}'),
        ),
      );
    }
  }

  Widget _buildTracksTab(PlayerStateData state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          icon: const Icon(Icons.library_music_rounded),
          label: const Text('تحميل ملف صوتي خارجي (26 صيغة مدعومة)'),
          onPressed: _pickExternalAudioTrack,
        ),
        const SizedBox(height: 16),
        const Text(
          'المسارات الصوتية المدمجة والخارجية:',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (state.audioTracks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'لا توجد مسارات صوتية مكتشفة بعد.',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          )
        else
          ...state.audioTracks.map((track) {
            final isSelected = state.selectedAudioTrack == track;
            final details = [
              if (track.language != null && track.language!.isNotEmpty)
                track.language!.toUpperCase(),
              if (track.codec != null && track.codec!.isNotEmpty)
                track.codec!.toUpperCase(),
            ].join(' • ');
            final trackLabel = switch (track.id) {
              'auto' => 'تلقائي (Auto)',
              'no' => 'بدون صوت (إيقاف)',
              _ => track.title ?? track.language ?? 'مسار ${track.id}',
            };
            return ListTile(
              dense: true,
              leading: Icon(
                track.id == 'no'
                    ? Icons.volume_off_rounded
                    : Icons.audiotrack_rounded,
                color: isSelected ? AppColors.primaryLight : Colors.white54,
              ),
              title: Text(
                trackLabel,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.white70,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              subtitle: details.isNotEmpty
                  ? Text(
                      details,
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    )
                  : null,
              trailing: isSelected
                  ? const Icon(
                      Icons.check_circle,
                      color: AppColors.primaryLight,
                    )
                  : null,
              onTap: () => widget.playerService.setAudioTrack(track),
            );
          }),
      ],
    );
  }
}
