import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:player/player.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/library/library_repository.dart';
import '../../../core/player/player_service.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/preferences/settings_provider.dart';
import '../../../core/subtitles/subtitle_file_io.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import '../../subtitles/presentation/subtitle_overlay.dart';
import '../../subtitles/presentation/subtitle_studio_sheet.dart';
import '../../subtitles/presentation/subtitle_timeline_panel.dart';
import 'widgets/audio_enhancement_sheet.dart';
import 'widgets/diagnostic_hud_overlay.dart';
import 'widgets/player_settings_sheet.dart';
import 'widgets/subtitle_quick_offset_dialog.dart';
import 'widgets/subtitle_timeline_scrubber_bar.dart';

class VideoPlayerScreen extends ConsumerStatefulWidget {
  final String videoPath;
  final String? videoTitle;
  final String? initialSubtitlePath;

  const VideoPlayerScreen({
    super.key,
    required this.videoPath,
    this.videoTitle,
    this.initialSubtitlePath,
  });

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  late final PlayerService _playerService;
  final FocusNode _focusNode = FocusNode();
  bool _showControls = true;
  bool _showDiagnosticHud = false;
  bool _showSubtitleTimeline = false;
  Timer? _controlsTimer;
  Timer? _progressSaveTimer;
  Timer? _indicatorDismissTimer;

  double? _volumeIndicator;
  double? _brightnessIndicator;
  Duration? _seekIndicator;
  int _quarterTurns = 0;
  bool _loopEnabled = false;
  Timer? _sleepTimer;
  DateTime? _sleepDeadline;
  int _kidsLockTapCount = 0;
  Timer? _kidsLockResetTimer;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(appSettingsProvider);
    _showDiagnosticHud = settings.showDiagnosticHud;
    final initialDecoder =
        settings.hardwareDecoding ? DecoderMode.hw : DecoderMode.sw;
    _playerService = PlayerService(initialDecoder: initialDecoder);
    _playerService.setSoftLimiter(settings.softKneeLimiter);
    if (settings.nightModeDrc) _playerService.toggleNightMode();
    _playerService.addListener(_onPlayerStateChanged);
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final settings = ref.read(appSettingsProvider);
    Duration? resumeAt;
    try {
      final prefs = ref.read(appPreferencesProvider);
      if (settings.autoResume) {
        resumeAt = prefs.getResumePosition(widget.videoPath);
      }
      final savedRate = prefs.lastPlaybackRate;
      if (savedRate != 1.0) {
        await _playerService.setPlaybackRate(savedRate);
      }
    } catch (_) {}

    final title =
        widget.videoTitle ?? widget.videoPath.split(RegExp(r'[/\\]')).last;
    ref.read(libraryProvider.notifier).addOrPlay(
          pathOrUrl: widget.videoPath,
          title: title,
        );

    await _playerService.openFile(
      widget.videoPath,
      title: title,
      startAt: resumeAt,
    );

    if (widget.initialSubtitlePath != null) {
      await _loadSubtitleFile(widget.initialSubtitlePath!);
    } else if (settings.autoLoadCompanionSub) {
      final companions =
          await SubtitleFileIo.findCompanionSubtitles(widget.videoPath);
      if (companions.isNotEmpty && mounted) {
        await _loadSubtitleFile(companions.first.path, silent: false);
      }
    }

    _progressSaveTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _persistPlaybackProgress(),
    );
    _startControlsTimer();
  }

  void _persistPlaybackProgress() {
    final s = _playerService.state;
    if (s.position.inSeconds <= 0) return;
    try {
      ref
          .read(appPreferencesProvider)
          .setResumePosition(widget.videoPath, s.position);
    } catch (_) {}
    ref.read(libraryProvider.notifier).updateProgress(
          widget.videoPath,
          s.position.inMilliseconds,
          s.duration.inMilliseconds,
        );
  }

  void _onPlayerStateChanged() {
    if (!mounted) return;
    final s = _playerService.state;
    if (_loopEnabled && s.isCompleted) {
      _playerService.seek(Duration.zero);
      _playerService.play();
    }
    ref.read(subtitleWorkspaceProvider.notifier).updatePosition(s.position);
    setState(() {});
  }

  Future<void> _loadSubtitleFile(String path, {bool silent = false}) async {
    final ok = await ref
        .read(subtitleWorkspaceProvider.notifier)
        .loadFromFilePath(path);
    if (!mounted || silent) return;
    final ws = ref.read(subtitleWorkspaceProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'تم تحميل ${ws.fileName} (${ws.cues.length} سطر • ${ws.encodingName})'
              : (ws.lastError ?? 'تعذّر تحميل ملف الترجمة'),
        ),
        backgroundColor: ok ? AppColors.surfaceElevated : AppColors.error,
      ),
    );
  }

  Future<void> _pickExternalSubtitle({bool asSecondary = false}) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: SubtitleFileIo.supportedExtensions,
    );
    if (files.isEmpty || files.first.path == null) return;
    if (asSecondary) {
      final loaded = await SubtitleFileIo.readSubtitleFile(files.first.path!);
      if (loaded != null && mounted) {
        ref
            .read(subtitleWorkspaceProvider.notifier)
            .loadSecondaryContent(loaded.content, fileName: loaded.fileName);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم تحميل الترجمة الثانوية: ${loaded.fileName}')),
        );
      }
      return;
    }
    await _loadSubtitleFile(files.first.path!);
  }

  void _showTrackAndSubtitleMenu() {
    final s = _playerService.state;
    final ws = ref.read(subtitleWorkspaceProvider);

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'الترجمة والأسطر والمسارات',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.upload_file_rounded, size: 17),
                  label: const Text('تحميل ملف ترجمة'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _pickExternalSubtitle();
                  },
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.layers_outlined, size: 17),
                  label: const Text('ترجمة ثانوية (مزدوجة)'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _pickExternalSubtitle(asSecondary: true);
                  },
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.palette_outlined, size: 17),
                  label: const Text('تلوين وخطوط'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    SubtitleStudioSheet.show(
                      context,
                      onCaptureCurrentFrame: _captureLiveFrame,
                    );
                  },
                ),
              ],
            ),
            if (ws.hasCues) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    'الملف: ${ws.fileName ?? ''} (${ws.cues.length} سطر)',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  if (ws.secondaryCues.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        ref
                            .read(subtitleWorkspaceProvider.notifier)
                            .clearSecondarySubtitles();
                        Navigator.pop(ctx);
                      },
                      child: const Text('إزالة الثانوية'),
                    ),
                ],
              ),
              SizedBox(
                height: 240,
                child: SubtitleTimelinePanel(
                  onSeekToCue: (pos) {
                    _playerService.seek(pos);
                    Navigator.pop(ctx);
                  },
                ),
              ),
            ],
            if (s.internalSubtitleTracks.isNotEmpty) ...[
              const Divider(height: 24),
              const Text(
                'ترجمات مدمجة داخل الفيديو',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              for (final t in s.internalSubtitleTracks)
                ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.closed_caption,
                    color: s.selectedSubtitleTrack == t
                        ? AppColors.accent
                        : AppColors.textMuted,
                  ),
                  title: Text(t.title ?? t.language ?? t.id),
                  trailing: s.selectedSubtitleTrack == t
                      ? const Icon(Icons.check, color: AppColors.accent)
                      : null,
                  onTap: () {
                    _playerService.setSubtitleTrack(t);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  void _startControlsTimer() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _playerService.state.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    if (_playerService.state.isKidsLocked) return;
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _startControlsTimer();
    } else {
      _controlsTimer?.cancel();
    }
  }

  void _resetIndicatorTimer() {
    _indicatorDismissTimer?.cancel();
    _indicatorDismissTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) {
        setState(() {
          _volumeIndicator = null;
          _brightnessIndicator = null;
          _seekIndicator = null;
        });
      }
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      _playerService.playOrPause();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _playerService.seekRelative(const Duration(seconds: 10));
      setState(() => _seekIndicator = _playerService.state.position);
      _resetIndicatorTimer();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _playerService.seekRelative(const Duration(seconds: -10));
      setState(() => _seekIndicator = _playerService.state.position);
      _resetIndicatorTimer();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _playerService.setVolume(_playerService.state.volume + 10);
      setState(() => _volumeIndicator = _playerService.state.volume);
      _resetIndicatorTimer();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _playerService.setVolume(_playerService.state.volume - 10);
      setState(() => _volumeIndicator = _playerService.state.volume);
      _resetIndicatorTimer();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyC) {
      ref.read(subtitleWorkspaceProvider.notifier).toggleVisibility();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyG) {
      ref
          .read(subtitleWorkspaceProvider.notifier)
          .adjustOffset(const Duration(milliseconds: -100));
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyH) {
      ref
          .read(subtitleWorkspaceProvider.notifier)
          .adjustOffset(const Duration(milliseconds: 100));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _persistPlaybackProgress();
    _controlsTimer?.cancel();
    _progressSaveTimer?.cancel();
    _indicatorDismissTimer?.cancel();
    _kidsLockResetTimer?.cancel();
    _sleepTimer?.cancel();
    _focusNode.dispose();
    _playerService.removeListener(_onPlayerStateChanged);
    _playerService.dispose();
    super.dispose();
  }

  Future<Uint8List?> _captureLiveFrame() async {
    try {
      return await _playerService.player.screenshot();
    } catch (_) {
      return null;
    }
  }

  void _setSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    if (minutes <= 0) {
      setState(() => _sleepDeadline = null);
      return;
    }
    setState(() {
      _sleepDeadline = DateTime.now().add(Duration(minutes: minutes));
    });
    _sleepTimer = Timer(Duration(minutes: minutes), () {
      if (mounted) {
        _playerService.pause();
        setState(() => _sleepDeadline = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('مؤقّت النوم: تم إيقاف التشغيل تلقائياً.')),
        );
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم ضبط مؤقّت النوم على $minutes دقيقة.')),
    );
  }

  void _showMorePlayerActions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'أدوات المشغل المتقدمة',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.screen_rotation_rounded, color: AppColors.accent),
                title: Text('تدوير الفيديو (الحالي: ${_quarterTurns * 90}°)'),
                onTap: () {
                  setState(() => _quarterTurns = (_quarterTurns + 1) % 4);
                  Navigator.pop(ctx);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.loop_rounded, color: AppColors.accent),
                title: const Text('تكرار المقطع تلقائياً (Loop)'),
                value: _loopEnabled,
                onChanged: (v) {
                  setState(() => _loopEnabled = v);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bedtime_outlined, color: AppColors.amberHighlight),
                title: Text(
                  _sleepDeadline == null
                      ? 'مؤقّت النوم'
                      : 'مؤقّت النوم (${_sleepDeadline!.difference(DateTime.now()).inMinutes + 1} د متبقية)',
                ),
                trailing: Wrap(
                  spacing: 6,
                  children: [
                    for (final m in [0, 15, 30, 60])
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(m == 0 ? 'إيقاف' : '${m}m'),
                        onPressed: () {
                          _setSleepTimer(m);
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.tune_rounded, color: AppColors.primaryLight),
                title: const Text('إعدادات فك التشفير والأبعاد وقفل الأطفال'),
                onTap: () {
                  Navigator.pop(ctx);
                  PlayerSettingsSheet.show(context, _playerService);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
  }

  BoxFit _fitFor(VideoAspectMode mode) {
    switch (mode) {
      case VideoAspectMode.fit:
        return BoxFit.contain;
      case VideoAspectMode.fill:
        return BoxFit.cover;
      case VideoAspectMode.original:
        return BoxFit.none;
      case VideoAspectMode.ratio16x9:
      case VideoAspectMode.ratio21x9:
        return BoxFit.fill;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pState = _playerService.state;
    final ws = ref.watch(subtitleWorkspaceProvider);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Video surface with real dynamic rotation support
            Center(
              child: RotatedBox(
                quarterTurns: _quarterTurns,
                child: Video(
                  controller: _playerService.controller,
                  controls: NoVideoControls,
                  fit: _fitFor(pState.aspectMode),
                ),
              ),
            ),

            // 2. Gesture layer (behind interactive draggable subtitle!)
            if (!pState.isKidsLocked) _buildGestureLayer(pState),

            // 3. Soft brightness dimming simulation layer
            if (_brightnessIndicator != null && _brightnessIndicator! < 0.5)
              IgnorePointer(
                child: Container(
                  color: Colors.black.withValues(
                    alpha: (0.5 - _brightnessIndicator!) * 1.2,
                  ),
                ),
              ),

            // 4. Flagship Smart Subtitle Overlay (draggable + HUD dodging)
            SubtitleOverlay(
              enableDrag: !pState.isKidsLocked,
              hudVisible: _showControls || _showSubtitleTimeline,
            ),

            // 5. Buffering spinner
            if (pState.isBuffering)
              const IgnorePointer(
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              ),

            // 6. Real error state overlay with retry
            if (pState.errorMessage != null)
              Center(
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.6)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.error,
                        size: 40,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'تعذّر تشغيل هذا المقطع',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        pState.errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('رجوع'),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('إعادة المحاولة'),
                            onPressed: () => _playerService.openFile(
                              widget.videoPath,
                              title: widget.videoTitle,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // 7. Gesture Indicators
            _buildGestureIndicators(pState),

            // 8. Controls HUD
            if (!pState.isKidsLocked)
              AnimatedOpacity(
                opacity: _showControls ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: _buildControlsOverlay(pState, ws),
                ),
              ),

            // 9. Kids Lock badge
            if (pState.isKidsLocked) _buildKidsLockBadge(),

            // 10. Real Telemetry HUD
            if (_showDiagnosticHud)
              DiagnosticHudOverlay(
                playerService: _playerService,
                subtitleCueCount: ws.cues.length,
                subtitleOffsetMs: ws.offset.inMilliseconds,
                subtitleEncoding: ws.encodingName,
                onClose: () => setState(() => _showDiagnosticHud = false),
              ),

            // 11. Live Subtitle Timeline Sync Scrubber
            if (_showSubtitleTimeline)
              Positioned(
                left: 16,
                right: 16,
                bottom: _showControls ? 108 : 24,
                child: SubtitleTimelineScrubberBar(
                  onClose: () => setState(() => _showSubtitleTimeline = false),
                  onOpenAutoSync: () => SubtitleQuickOffsetDialog.show(context),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGestureLayer(PlayerStateData pState) {
    final settings = ref.read(appSettingsProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          onLongPressStart: (_) => _playerService.startSpeedBoost(),
          onLongPressEnd: (_) => _playerService.endSpeedBoost(),
          onDoubleTapDown: (details) {
            final x = details.localPosition.dx;
            if (x < w * 0.35) {
              _playerService.seekRelative(const Duration(seconds: -10));
              setState(() => _seekIndicator = _playerService.state.position);
              _resetIndicatorTimer();
            } else if (x > w * 0.65) {
              _playerService.seekRelative(const Duration(seconds: 10));
              setState(() => _seekIndicator = _playerService.state.position);
              _resetIndicatorTimer();
            } else {
              _playerService.playOrPause();
            }
          },
          onHorizontalDragUpdate: settings.gestureSeekEnabled
              ? (details) {
                  final deltaMs = (details.primaryDelta ?? 0) * 140;
                  _playerService.seekRelative(Duration(milliseconds: deltaMs.round()));
                  setState(() => _seekIndicator = _playerService.state.position);
                  _resetIndicatorTimer();
                }
              : null,
          onVerticalDragUpdate: (details) {
            final x = details.localPosition.dx;
            final delta = -(details.primaryDelta ?? 0) / h;
            if (x < w * 0.5 && settings.gestureBrightnessEnabled) {
              setState(() {
                _brightnessIndicator =
                    ((_brightnessIndicator ?? 0.5) + delta).clamp(0.05, 1.0);
              });
              _resetIndicatorTimer();
            } else if (x >= w * 0.5 && settings.gestureVolumeEnabled) {
              final nextVol = (pState.volume + delta * 180).clamp(0.0, 200.0);
              _playerService.setVolume(nextVol);
              setState(() => _volumeIndicator = nextVol);
              _resetIndicatorTimer();
            }
          },
          child: const SizedBox.expand(),
        );
      },
    );
  }

  Widget _buildGestureIndicators(PlayerStateData pState) {
    return Stack(
      children: [
        if (pState.isSpeedBoosted)
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              margin: const EdgeInsets.only(top: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bolt_rounded, color: Colors.black, size: 18),
                  SizedBox(width: 4),
                  Text(
                    '2.0× تسريع فوري',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_volumeIndicator != null ||
            _brightnessIndicator != null ||
            _seekIndicator != null)
          IgnorePointer(
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_volumeIndicator != null) ...[
                      Icon(
                        _volumeIndicator! == 0
                            ? Icons.volume_off_rounded
                            : (_volumeIndicator! > 100
                                ? Icons.offline_bolt_rounded
                                : Icons.volume_up_rounded),
                        color: _volumeIndicator! > 100
                            ? AppColors.accent
                            : AppColors.primaryLight,
                        size: 34,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_volumeIndicator!.toInt()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                    if (_brightnessIndicator != null) ...[
                      const Icon(
                        Icons.brightness_6_rounded,
                        color: AppColors.amberHighlight,
                        size: 34,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${(_brightnessIndicator! * 100).round()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                    if (_seekIndicator != null) ...[
                      const Icon(
                        Icons.fast_forward_rounded,
                        color: AppColors.accent,
                        size: 34,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatDuration(_seekIndicator!),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildKidsLockBadge() {
    return Positioned(
      top: 44,
      right: 16,
      child: GestureDetector(
        onTap: () {
          _kidsLockTapCount++;
          _kidsLockResetTimer?.cancel();
          _kidsLockResetTimer = Timer(const Duration(seconds: 2), () {
            _kidsLockTapCount = 0;
          });
          if (_kidsLockTapCount >= 2) {
            _playerService.setKidsLocked(false);
            _kidsLockTapCount = 0;
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.amberHighlight),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_rounded, color: AppColors.amberHighlight, size: 17),
              SizedBox(width: 6),
              Text(
                'قفل الأطفال (انقر مرتين للإلغاء)',
                style: TextStyle(color: AppColors.amberHighlight, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControlsOverlay(
    PlayerStateData pState,
    SubtitleWorkspaceState ws,
  ) {
    final maxMs = pState.duration.inMilliseconds.toDouble();
    final curMs = pState.position.inMilliseconds.toDouble();

    return SafeArea(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Top Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pState.currentMediaTitle ?? 'Vela Player',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                        ),
                      ),
                      if (ws.fileName != null)
                        Text(
                          'ترجمة: ${ws.fileName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.accent,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'التلوين وهويات الشخصيات والتقاط الإطار',
                  icon: const Icon(Icons.palette_rounded, color: AppColors.accent),
                  onPressed: () => SubtitleStudioSheet.show(
                    context,
                    onCaptureCurrentFrame: _captureLiveFrame,
                  ),
                ),
                IconButton(
                  tooltip: 'مزامنة الترجمة',
                  icon: const Icon(Icons.sync_rounded, color: AppColors.amberHighlight),
                  onPressed: () => setState(
                    () => _showSubtitleTimeline = !_showSubtitleTimeline,
                  ),
                ),
                IconButton(
                  tooltip: 'الصوت والمعادل 200%',
                  icon: Icon(
                    Icons.graphic_eq_rounded,
                    color: pState.isAudioBoosted
                        ? AppColors.accent
                        : Colors.white,
                  ),
                  onPressed: () =>
                      AudioEnhancementSheet.show(context, _playerService),
                ),
                IconButton(
                  tooltip: 'المزيد (تدوير، نوم، تكرار، قفل)',
                  icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                  onPressed: _showMorePlayerActions,
                ),
                IconButton(
                  tooltip: 'بيانات البث الحقيقية',
                  icon: Icon(
                    Icons.terminal_rounded,
                    color: _showDiagnosticHud
                        ? AppColors.accentNeon
                        : Colors.white70,
                  ),
                  onPressed: () =>
                      setState(() => _showDiagnosticHud = !_showDiagnosticHud),
                ),
              ],
            ),
          ),

          // Bottom Transport Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      _formatDuration(pState.position),
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: maxMs > 0 ? curMs.clamp(0.0, maxMs) : 0.0,
                        max: maxMs > 0 ? maxMs : 1.0,
                        onChanged: (v) {
                          _playerService
                              .seek(Duration(milliseconds: v.toInt()));
                        },
                      ),
                    ),
                    Text(
                      _formatDuration(pState.duration),
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.replay_10_rounded, size: 26),
                      onPressed: () => _playerService
                          .seekRelative(const Duration(seconds: -10)),
                    ),
                    IconButton(
                      iconSize: 42,
                      color: AppColors.accent,
                      icon: Icon(
                        pState.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                      ),
                      onPressed: () => _playerService.playOrPause(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.forward_10_rounded, size: 26),
                      onPressed: () => _playerService
                          .seekRelative(const Duration(seconds: 10)),
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<double>(
                      tooltip: 'سرعة التشغيل',
                      onSelected: (rate) {
                        _playerService.setPlaybackRate(rate);
                        try {
                          ref
                              .read(appPreferencesProvider)
                              .setLastPlaybackRate(rate);
                        } catch (_) {}
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${pState.playbackRate}x',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      itemBuilder: (_) => [
                        0.5,
                        0.75,
                        1.0,
                        1.25,
                        1.5,
                        1.75,
                        2.0,
                        2.5,
                        3.0,
                      ]
                          .map((r) => PopupMenuItem(value: r, child: Text('${r}x')))
                          .toList(),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'قائمة الأسطر والمسارات',
                      icon: const Icon(Icons.subtitles_outlined),
                      onPressed: _showTrackAndSubtitleMenu,
                    ),
                    IconButton(
                      tooltip: ws.isVisible ? 'إخفاء الترجمة' : 'إظهار الترجمة',
                      icon: Icon(
                        ws.isVisible
                            ? Icons.closed_caption_rounded
                            : Icons.closed_caption_disabled_rounded,
                        color: ws.isVisible ? AppColors.accent : Colors.white38,
                      ),
                      onPressed: () => ref
                          .read(subtitleWorkspaceProvider.notifier)
                          .toggleVisibility(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
