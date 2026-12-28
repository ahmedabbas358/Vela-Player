import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ai/ai.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';
import 'package:player/player.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../core/ai/realtime_coloring_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/library/library_repository.dart';
import '../../../core/player/native_system_controls.dart';
import '../../../core/player/player_service.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/preferences/settings_provider.dart';
import '../../../core/subtitles/subtitle_file_io.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import '../../../main.dart';
import '../../library/domain/models/media_item.dart';
import '../../subtitles/presentation/subtitle_overlay.dart';
import '../../subtitles/presentation/subtitle_studio_sheet.dart';
import '../../subtitles/presentation/subtitle_timeline_panel.dart';
import 'widgets/audio_enhancement_sheet.dart';
import 'widgets/diagnostic_hud_overlay.dart';
import 'widgets/player_settings_sheet.dart';
import 'widgets/realtime_ai_coloring_sheet.dart';
import 'widgets/subtitle_quick_offset_dialog.dart';
import 'widgets/subtitle_timeline_scrubber_bar.dart';

enum _ActiveDragAxis { none, seek, brightness, volume }

enum _LockMode { unlocked, normal, kids }

/// Authentic MX Player-Grade VideoPlayerScreen with Zero-Wait Automatic
/// Speaking-Character Hair/Eye ML Subtitle Coloring (`VelaColorNet`),
/// 60fps ValueNotifier transport scrubbing, live embedded subtitle bridge,
/// Audio-Only Studio backdrop, chapters, and frame stepping.
class VideoPlayerScreen extends ConsumerStatefulWidget {
  final String videoPath;
  final String? videoTitle;
  final String? initialSubtitlePath;
  final List<MediaItem>? playlist;
  final int initialIndex;

  const VideoPlayerScreen({
    super.key,
    required this.videoPath,
    this.videoTitle,
    this.initialSubtitlePath,
    this.playlist,
    this.initialIndex = 0,
  });

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen>
    with WidgetsBindingObserver {
  late final PlayerService _playerService;
  final FocusNode _focusNode = FocusNode();
  final GlobalKey _videoFrameKey = GlobalKey();

  late String _currentPath;
  String? _currentTitle;
  late int _currentIndex;

  bool _showControls = true;
  bool _showDiagnosticHud = false;
  bool _showSubtitleTimeline = false;
  bool _showRemainingDuration = false;
  bool _loopEnabled = false;
  bool _backgroundPlayEnabled = false;
  int _quarterTurns = 0;

  // Lock state (normal lock + MX Kids Lock with playful touch ripples & 4-corner unlock)
  _LockMode _lockMode = _LockMode.unlocked;
  int _kidsCornerStep = 0;
  final List<Offset> _kidsRipplePoints = [];
  Timer? _kidsRippleTimer;

  // Timers
  Timer? _controlsTimer;
  Timer? _progressSaveTimer;
  Timer? _indicatorDismissTimer;
  Timer? _sleepTimer;
  DateTime? _sleepDeadline;

  // Automatic real-time ML frame analysis loop & 3-tier resilient capture
  Timer? _aiSampleTimer;
  Timer? _aiFollowUpTimer;
  bool _isAnalyzingFrame = false;
  int _consecutiveCaptureFailures = 0;
  bool _autoSwitchedToHwPlus = false;
  String? _lastCueIdAnalyzed;
  int _lastSampleIntervalMs = 450;
  int _lastEmbeddedDelaySyncedMs = 0;
  bool _restoredSessionPrefs = false;

  // Auto-next episode countdown
  Timer? _autoNextTimer;
  int? _autoNextCountdownSec;

  // Unified Gesture HUD indicators
  double _brightness = 0.7;
  double? _volumeIndicator;
  double? _brightnessIndicator;
  Duration? _seekPreviewPos;
  Duration? _seekPreviewDelta;
  double? _zoomToastScale;
  String? _centerToast;
  int _doubleTapAccumSec = 0;
  String? _doubleTapSide; // left | right
  Timer? _doubleTapResetTimer;

  // Unified scale/drag state (prevents GestureDetector drag+scale assertion!)
  _ActiveDragAxis _dragAxis = _ActiveDragAxis.none;
  double _dragStartScale = 1.0;
  Offset _dragStartPan = Offset.zero;
  Offset _dragStartFocal = Offset.zero;
  double _dragStartBrightness = 0.7;
  double _dragStartVolume = 100.0;
  Duration _dragStartPos = Duration.zero;
  double _lastScaleFactor = 1.0;

  ProviderSubscription<SubtitleWorkspaceState>? _subOffsetSub;

  bool get _hasPlaylist =>
      widget.playlist != null && widget.playlist!.length > 1;
  bool get _hasNext =>
      _hasPlaylist && _currentIndex + 1 < widget.playlist!.length;
  bool get _hasPrev => _hasPlaylist && _currentIndex > 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentPath = widget.videoPath;
    _currentTitle = widget.videoTitle;
    _currentIndex = widget.initialIndex;

    final settings = ref.read(appSettingsProvider);
    _showDiagnosticHud = settings.showDiagnosticHud;
    _backgroundPlayEnabled =
        settings.backgroundPlayEnabled || PlayerService.isAudioExtension(_currentPath);
    final initialDecoder =
        settings.hardwareDecoding ? DecoderMode.hw : DecoderMode.sw;

    _playerService = PlayerService(initialDecoder: initialDecoder);
    _playerService.setSoftLimiter(settings.softKneeLimiter);
    if (settings.nightModeDrc) _playerService.toggleNightMode();
    _playerService.addListener(_onPlayerStateChanged);
    _playerService.positionNotifier.addListener(_onPositionTick);
    _playerService.embeddedSubtitleNotifier.addListener(_onEmbeddedSubtitleTick);

    _subOffsetSub = ref.listenManual<SubtitleWorkspaceState>(
      subtitleWorkspaceProvider,
      (prev, next) {
        if ((next.usingEmbeddedLiveTrack ||
                _playerService.state.isBitmapSubtitleActive) &&
            next.offset.inMilliseconds != _lastEmbeddedDelaySyncedMs) {
          _lastEmbeddedDelaySyncedMs = next.offset.inMilliseconds;
          unawaited(_playerService.setSubtitleDelay(next.offset.inMilliseconds));
        }
        if (prev?.isVisible != next.isVisible &&
            _playerService.state.isBitmapSubtitleActive) {
          unawaited(_playerService.setBitmapSubtitleVisibility(next.isVisible));
        }
      },
    );

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    NativeSystemControls.setKeepScreenOn(true);
    _initBrightness();
    _initPlayer();
  }

  Future<void> _setPlaybackRateAndPersist(double rate) async {
    final clamped = rate.clamp(0.25, 4.0);
    await _playerService.setPlaybackRate(clamped);
    try {
      await ref.read(appPreferencesProvider).setLastPlaybackRate(clamped);
    } catch (_) {}
  }

  Future<void> _initBrightness() async {
    final settings = ref.read(appSettingsProvider);
    if (settings.rememberBrightness) {
      try {
        final saved = ref.read(appPreferencesProvider).lastBrightness;
        _brightness = saved;
        await NativeSystemControls.setBrightness(saved);
        return;
      } catch (_) {}
    }
    _brightness = await NativeSystemControls.getBrightness();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_backgroundPlayEnabled) {
      _playerService.pause();
    }
  }

  Future<void> _initPlayer() async {
    await _openCurrentMedia(initialSubtitle: widget.initialSubtitlePath);
    _progressSaveTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _persistPlaybackProgress(),
    );
    _restartAiSampleTimer();
    _startControlsTimer();
  }

  Future<void> _openCurrentMedia({String? initialSubtitle}) async {
    _cancelAutoNext();
    _consecutiveCaptureFailures = 0;
    _autoSwitchedToHwPlus = false;
    final settings = ref.read(appSettingsProvider);
    Duration? resumeAt;
    try {
      final prefs = ref.read(appPreferencesProvider);
      if (settings.autoResume) {
        resumeAt = prefs.getResumePosition(_currentPath);
      }
      if (!_restoredSessionPrefs) {
        _restoredSessionPrefs = true;
        final savedRate = prefs.lastPlaybackRate;
        if (savedRate != 1.0) {
          await _playerService.setPlaybackRate(savedRate);
        }
        final savedVol = prefs.lastVolume;
        if (savedVol != 100.0) {
          await _playerService.setVolume(savedVol);
        }
      }
    } catch (_) {}

    final title =
        _currentTitle ?? _currentPath.split(RegExp(r'[/\\]')).last;
    ref.read(libraryProvider.notifier).addOrPlay(
          pathOrUrl: _currentPath,
          title: title,
        );

    ref.read(realtimeColoringProvider.notifier).resetSession();
    _lastCueIdAnalyzed = null;

    await _playerService.openFile(
      _currentPath,
      title: title,
      startAt: resumeAt,
    );

    if (initialSubtitle != null) {
      await _loadSubtitleFile(initialSubtitle);
    } else if (settings.autoLoadCompanionSub) {
      final companions =
          await SubtitleFileIo.findCompanionSubtitles(_currentPath);
      if (companions.isNotEmpty && mounted) {
        await _loadSubtitleFile(companions.first.path, silent: false);
      } else if (mounted) {
        final ws = ref.read(subtitleWorkspaceProvider);
        final isDemoSrt = ws.filePath == null &&
            ws.fileName == 'vela_demo_ar.srt' &&
            _currentPath.contains('BigBuckBunny');
        if (!isDemoSrt && ws.hasCues) {
          ref
              .read(subtitleWorkspaceProvider.notifier)
              .activateEmbeddedSubtitleMode();
        }
      }
    } else if (mounted) {
      final ws = ref.read(subtitleWorkspaceProvider);
      final isDemoSrt = ws.filePath == null &&
          ws.fileName == 'vela_demo_ar.srt' &&
          _currentPath.contains('BigBuckBunny');
      if (!isDemoSrt && ws.hasCues) {
        ref
            .read(subtitleWorkspaceProvider.notifier)
            .activateEmbeddedSubtitleMode();
      }
    }
  }

  void _restartAiSampleTimer() {
    _aiSampleTimer?.cancel();
    final intervalMs =
        ref.read(realtimeColoringProvider).config.sampleIntervalMs.clamp(200, 2000);
    _lastSampleIntervalMs = intervalMs;
    _aiSampleTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) => _runRealtimeAiFrameAnalysis(),
    );
  }

  void _triggerCueChangeAiBurst() {
    _aiFollowUpTimer?.cancel();
    unawaited(_runRealtimeAiFrameAnalysis(forceCueChange: true));
    // Follow-up frame 220ms later lets mouth-motion energy lock onto the active speaker.
    _aiFollowUpTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted) {
        unawaited(_runRealtimeAiFrameAnalysis(forceCueChange: true));
      }
    });
  }

  Future<RgbaFrame?> _captureGpuSurfaceFrame() async {
    try {
      final boundary = _videoFrameKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null || !boundary.hasSize) return null;
      final size = boundary.size;
      if (size.width < 16 || size.height < 16) return null;
      final ratio = (240.0 / size.width).clamp(0.08, 1.0);
      final image = await boundary.toImage(pixelRatio: ratio);
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width;
      final h = image.height;
      image.dispose();
      if (byteData == null) return null;
      final raw = byteData.buffer.asUint8List();
      final compact = RealtimeSpeakerVisionAnalyzer.subsampleRgba(
        rgbaBytes: raw,
        srcWidth: w,
        srcHeight: h,
        targetWidth: 240,
        targetHeight: 135,
      );
      if (!compact.isValid) return null;
      // Android SurfaceView/MediaCodec overlays often read back pure black from Flutter RepaintBoundary.
      if (RealtimeSpeakerVisionAnalyzer.computeMeanLuma(compact) <= 2.5) {
        return null;
      }
      return compact;
    } catch (_) {
      return null;
    }
  }

  Future<void> _runRealtimeAiFrameAnalysis({bool forceCueChange = false}) async {
    if (!mounted || _isAnalyzingFrame) return;
    if (_playerService.state.isAudioOnly) return;
    final rt = ref.read(realtimeColoringProvider);
    if (!rt.config.enabled) return;
    if (!_playerService.state.isPlaying && !forceCueChange) return;
    if (rt.config.sampleIntervalMs != _lastSampleIntervalMs) {
      _restartAiSampleTimer();
    }

    _isAnalyzingFrame = true;
    try {
      final activeCue = ref.read(subtitleWorkspaceProvider).activeCue;
      final notifier = ref.read(realtimeColoringProvider.notifier);

      // Tier 1: GPU RepaintBoundary (fastest, zero BGRA swap & zero isolate copy)
      final gpuFrame = await _captureGpuSurfaceFrame();
      if (gpuFrame != null && mounted) {
        await notifier.processRgbaFrame(
          frame: gpuFrame,
          source: FrameCaptureSource.gpuSurface,
          cueSpeakerName: activeCue?.speakerName,
          mediaKey: _currentTitle,
        );
        _consecutiveCaptureFailures = 0;
        return;
      }

      // Tier 2: libmpv raw BGRA screenshot offloaded via TransferableTypedData
      final rawFrame = await _playerService.captureRawBgraFrame();
      if (rawFrame != null && mounted) {
        final bgraRes = await notifier.processRawBgraFrame(
          bgraBytes: rawFrame.bgraBytes,
          width: rawFrame.width,
          height: rawFrame.height,
          cueSpeakerName: activeCue?.speakerName,
          mediaKey: _currentTitle,
        );
        if (bgraRes != null) {
          _consecutiveCaptureFailures = 0;
          return;
        }
      }

      // Tier 3: Fallback JPEG screenshot + one-time auto-upgrade HW -> HW+ (auto-copy)
      _consecutiveCaptureFailures++;
      if (_consecutiveCaptureFailures >= 2 &&
          !_autoSwitchedToHwPlus &&
          _playerService.state.decoderMode == DecoderMode.hw) {
        _autoSwitchedToHwPlus = true;
        await _playerService.setDecoderMode(DecoderMode.hwPlus);
        if (mounted) {
          _flashCenterToast('تم التبديل تلقائياً إلى HW+ لقراءة الألوان بدقة');
        }
      }
      final jpegBytes = await _playerService.captureJpegFrame();
      if (jpegBytes != null && jpegBytes.isNotEmpty && mounted) {
        final jpgRes = await notifier.processEncodedImageBytes(
          jpegBytes,
          cueSpeakerName: activeCue?.speakerName,
          mediaKey: _currentTitle,
        );
        if (jpgRes != null) {
          _consecutiveCaptureFailures = 0;
        }
      }
    } finally {
      _isAnalyzingFrame = false;
    }
  }

  void _persistPlaybackProgress() {
    final s = _playerService.state;
    try {
      final prefs = ref.read(appPreferencesProvider);
      if (s.position.inSeconds > 0) {
        prefs.setResumePosition(_currentPath, s.position);
      }
      prefs.setLastVolume(s.volume);
    } catch (_) {}
    if (s.position.inSeconds > 0) {
      ref.read(libraryProvider.notifier).updateProgress(
            _currentPath,
            s.position.inMilliseconds,
            s.duration.inMilliseconds,
          );
    }
  }

  void _onPositionTick() {
    if (!mounted) return;
    final pos = _playerService.positionNotifier.value;
    ref.read(subtitleWorkspaceProvider.notifier).updatePosition(pos);
    final activeCue = ref.read(subtitleWorkspaceProvider).activeCue;
    if (activeCue != null && activeCue.id != _lastCueIdAnalyzed) {
      _lastCueIdAnalyzed = activeCue.id;
      _triggerCueChangeAiBurst();
    }
  }

  void _onEmbeddedSubtitleTick() {
    if (!mounted) return;
    final lines = _playerService.embeddedSubtitleNotifier.value;
    final p = lines.isNotEmpty ? lines[0] : '';
    final sec = lines.length > 1 ? lines[1] : '';
    final track = _playerService.state.selectedSubtitleTrack;
    final label = track?.title ?? track?.language;
    final changed = ref
        .read(subtitleWorkspaceProvider.notifier)
        .updateEmbeddedLiveSubtitle(p, sec, trackLabel: label);
    if (changed) {
      final activeCue = ref.read(subtitleWorkspaceProvider).activeCue;
      _lastCueIdAnalyzed = activeCue?.id;
      _triggerCueChangeAiBurst();
    }
  }

  void _onPlayerStateChanged() {
    if (!mounted) return;
    final s = _playerService.state;
    if (s.isKidsLocked && _lockMode == _LockMode.unlocked) {
      _lockMode = _LockMode.kids;
      _showControls = false;
    }
    if (s.isCompleted) {
      if (_loopEnabled) {
        _playerService.seek(Duration.zero);
        _playerService.play();
      } else if (_hasNext &&
          ref.read(appSettingsProvider).autoPlayNextEpisode &&
          _autoNextTimer == null) {
        _startAutoNextCountdown();
      }
    }
    setState(() {});
  }

  void _startAutoNextCountdown() {
    setState(() => _autoNextCountdownSec = 5);
    _autoNextTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = (_autoNextCountdownSec ?? 1) - 1;
      if (next <= 0) {
        timer.cancel();
        _autoNextTimer = null;
        _playPlaylistOffset(1);
      } else {
        setState(() => _autoNextCountdownSec = next);
      }
    });
  }

  void _cancelAutoNext() {
    _autoNextTimer?.cancel();
    _autoNextTimer = null;
    if (_autoNextCountdownSec != null && mounted) {
      setState(() => _autoNextCountdownSec = null);
    }
  }

  Future<void> _playPlaylistOffset(int delta) async {
    if (!_hasPlaylist) return;
    await _playPlaylistIndex(_currentIndex + delta);
  }

  Future<void> _playPlaylistIndex(int nextIdx) async {
    if (!_hasPlaylist) return;
    if (nextIdx < 0 || nextIdx >= widget.playlist!.length) return;
    _persistPlaybackProgress();
    final item = widget.playlist![nextIdx];
    setState(() {
      _currentIndex = nextIdx;
      _currentPath = item.filePathOrUrl;
      _currentTitle = item.title;
      _autoNextCountdownSec = null;
    });
    await _openCurrentMedia();
  }

  void _showPlaylistQueueSheet() {
    if (!_hasPlaylist) return;
    final items = widget.playlist!;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          initialChildSize: 0.62,
          maxChildSize: 0.9,
          minChildSize: 0.35,
          expand: false,
          builder: (_, sc) => ListView.builder(
            controller: sc,
            padding: const EdgeInsets.all(16),
            itemCount: items.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'قائمة التشغيل الحالية (${_currentIndex + 1} / ${items.length})',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }
              final idx = i - 1;
              final item = items[idx];
              final active = idx == _currentIndex;
              return ListTile(
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                tileColor: active
                    ? AppColors.primary.withValues(alpha: 0.18)
                    : null,
                leading: Icon(
                  active
                      ? Icons.play_circle_filled_rounded
                      : Icons.video_file_outlined,
                  color: active ? AppColors.accent : AppColors.textMuted,
                ),
                title: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: active ? FontWeight.bold : FontWeight.normal,
                    color: active ? AppColors.accent : null,
                  ),
                ),
                trailing: Text(
                  '${idx + 1}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  if (!active) _playPlaylistIndex(idx);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _seekBySubtitleCueStep(int step) {
    final ws = ref.read(subtitleWorkspaceProvider);
    if (!ws.hasCues) return;
    final cues = ws.cues;
    final currentPosMs =
        _playerService.state.position.inMilliseconds - ws.offset.inMilliseconds;
    int idx = cues.indexWhere((c) => c.isActiveAt(currentPosMs));
    if (idx == -1) {
      idx = cues.indexWhere((c) => c.startMs > currentPosMs);
      if (idx == -1) idx = cues.length - 1;
    }
    final targetIdx = (idx + step).clamp(0, cues.length - 1);
    final targetCue = cues[targetIdx];
    final targetPos =
        Duration(milliseconds: (targetCue.startMs + ws.offset.inMilliseconds).clamp(0, 0x7FFFFFFF));
    _playerService.seek(targetPos);
    _flashCenterToast(step > 0 ? 'السطر التالي' : 'السطر السابق');
  }

  Future<void> _loadSubtitleFile(String path, {bool silent = false}) async {
    if (SubtitleFileIo.isBitmapSubtitleExtension(path)) {
      ref.read(subtitleWorkspaceProvider.notifier).clearActiveTrack();
      await _playerService.loadExternalBitmapSubtitle(path);
      if (!mounted || silent) return;
      final name = path.split(RegExp(r'[/\\]')).last;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحميل الترجمة الصورية: $name'),
          backgroundColor: AppColors.surfaceElevated,
        ),
      );
      return;
    }

    final ok = await ref
        .read(subtitleWorkspaceProvider.notifier)
        .loadFromFilePath(path);
    if (ok) {
      // Suppress internal libmpv track so there are never double subtitles!
      await _playerService.disableInternalSubtitles();
    }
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

  Future<void> _saveUserScreenshot() async {
    final png = await _playerService.capturePngScreenshot();
    if (png == null) {
      _flashCenterToast('تعذّر التقاط الشاشة');
      return;
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final outPath =
          '${dir.path}${Platform.pathSeparator}vela_shot_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(outPath).writeAsBytes(png);
      _flashCenterToast('تم حفظ لقطة الشاشة');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حُفظت اللقطة في: $outPath')),
        );
      }
    } catch (_) {
      _flashCenterToast('فشل حفظ الصورة');
    }
  }

  Future<void> _enterPiP() async {
    final s = _playerService.state;
    final ok = await NativeSystemControls.enterPiP(
      width: s.videoWidth ?? 16,
      height: s.videoHeight ?? 9,
    );
    if (!ok) {
      _flashCenterToast('وضع نافذة داخل نافذة غير متاح على هذا النظام');
    }
  }

  void _cycleAspectMode() {
    final next = _playerService.state.aspectMode.next;
    _playerService.setAspectMode(next);
    _flashCenterToast(next.labelAr);
  }

  void _cycleRotation() {
    setState(() => _quarterTurns = (_quarterTurns + 1) % 4);
    if (_quarterTurns == 1 || _quarterTurns == 3) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else if (_quarterTurns == 0) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    _flashCenterToast('التدوير: ${_quarterTurns * 90}°');
  }

  void _showDecoderSwitcherDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('اختيار محرك فك التشفير (Decoder)'),
        children: [
          for (final mode in DecoderMode.values)
            ListTile(
              leading: Icon(
                _playerService.state.decoderMode == mode
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: _playerService.state.decoderMode == mode
                    ? AppColors.primary
                    : AppColors.textMuted,
              ),
              title: Text(mode.labelAr, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(mode.descriptionAr, style: const TextStyle(fontSize: 11.5)),
              onTap: () {
                _playerService.setDecoderMode(mode);
                _flashCenterToast(mode.labelAr);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  void _showAudioSheetWithTracks() {
    AudioEnhancementSheet.show(context, _playerService);
  }

  void _showTrackAndSubtitleMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        minChildSize: 0.45,
        expand: false,
        builder: (_, sc) => ListenableBuilder(
          listenable: _playerService,
          builder: (_, _) => Consumer(
            builder: (_, ref, _) {
              final s = _playerService.state;
            final ws = ref.watch(subtitleWorkspaceProvider);
            final wsNotifier = ref.read(subtitleWorkspaceProvider.notifier);
            final rt = ref.watch(realtimeColoringProvider);
            final rtNotifier = ref.read(realtimeColoringProvider.notifier);
            final style = ws.style;

            return ListView(
              controller: sc,
              padding: const EdgeInsets.all(16),
              children: [
                // Header + live master visibility toggle
                Row(
                  children: [
                    const Icon(Icons.subtitles_rounded, color: AppColors.accent),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'مركز التحكم الشامل بالترجمة',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Switch(
                      value: ws.isVisible,
                      onChanged: (_) => wsNotifier.toggleVisibility(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 1. Quick Size & Vertical Position Card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'الحجم والموضع السريع',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'تصغير الخط (-2)',
                            icon: const Icon(Icons.text_decrease_rounded, size: 19),
                            onPressed: () => wsNotifier.updateStyle(
                              style.copyWith(
                                fontSize: (style.fontSize - 2).clamp(12.0, 52.0),
                              ),
                            ),
                          ),
                          Text(
                            '${style.fontSize.round()}pt',
                            style: const TextStyle(
                              color: AppColors.accent,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'تكبير الخط (+2)',
                            icon: const Icon(Icons.text_increase_rounded, size: 19),
                            onPressed: () => wsNotifier.updateStyle(
                              style.copyWith(
                                fontSize: (style.fontSize + 2).clamp(12.0, 52.0),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        min: 12,
                        max: 52,
                        value: style.fontSize.clamp(12.0, 52.0),
                        onChanged: (v) =>
                            wsNotifier.updateStyle(style.copyWith(fontSize: v)),
                      ),
                      Row(
                        children: [
                          const Text(
                            'الموضع الرأسي',
                            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                          ),
                          Expanded(
                            child: Slider(
                              min: 0.08,
                              max: 0.94,
                              value: style.verticalPosition.clamp(0.08, 0.94),
                              onChanged: (v) => wsNotifier.updateStyle(
                                style.copyWith(
                                  verticalPosition: v,
                                  clearCustomDrag: true,
                                ),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: wsNotifier.resetDragPosition,
                            child: const Text('توسيط', style: TextStyle(fontSize: 11.5)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 2. Quick Icon & Badge Controls Card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'أيقونة وشارة المتحدث / AI',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                          Switch(
                            value: style.showSpeakerBadge,
                            onChanged: (v) => wsNotifier.updateStyle(
                              style.copyWith(showSpeakerBadge: v),
                            ),
                          ),
                        ],
                      ),
                      if (style.showSpeakerBadge) ...[
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final opt in const [
                                (SubtitleBadgeIconStyle.hairEyeDual, 'شعر+عين'),
                                (SubtitleBadgeIconStyle.colorDot, 'نقطة'),
                                (SubtitleBadgeIconStyle.person, 'شخصية'),
                                (SubtitleBadgeIconStyle.sparkle, 'AI'),
                                (SubtitleBadgeIconStyle.mic, 'مايك'),
                                (SubtitleBadgeIconStyle.avatarLetter, 'حرف'),
                                (SubtitleBadgeIconStyle.none, 'بدون'),
                              ])
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(end: 6),
                                  child: ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(opt.$2, style: const TextStyle(fontSize: 11)),
                                    selected: style.speakerBadgeIconStyle == opt.$1,
                                    selectedColor: AppColors.primary,
                                    onSelected: (_) => wsNotifier.updateStyle(
                                      style.copyWith(speakerBadgeIconStyle: opt.$1),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              'حجم الشارة: ${(style.speakerBadgeScale * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            Expanded(
                              child: Slider(
                                min: 0.6,
                                max: 1.6,
                                value: style.speakerBadgeScale.clamp(0.6, 1.6),
                                onChanged: (v) => wsNotifier.updateStyle(
                                  style.copyWith(speakerBadgeScale: v),
                                ),
                              ),
                            ),
                          ],
                        ),
                        SegmentedButton<SubtitleBadgePlacement>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: SubtitleBadgePlacement.above,
                              label: Text('فوق', style: TextStyle(fontSize: 11)),
                            ),
                            ButtonSegment(
                              value: SubtitleBadgePlacement.inlineStart,
                              label: Text('بجانب', style: TextStyle(fontSize: 11)),
                            ),
                            ButtonSegment(
                              value: SubtitleBadgePlacement.hidden,
                              label: Text('إخفاء', style: TextStyle(fontSize: 11)),
                            ),
                          ],
                          selected: {style.speakerBadgePlacement},
                          onSelectionChanged: (sel) => wsNotifier.updateStyle(
                            style.copyWith(speakerBadgePlacement: sel.first),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 3. Quick Background & Live AI Coloring Card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'خلفية الترجمة والتلوين اللحظي AI',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final bg in const [
                            (SubtitleBackgroundMode.none, 'بدون'),
                            (SubtitleBackgroundMode.box, 'صندوق'),
                            (SubtitleBackgroundMode.pill, 'كبسولة'),
                            (SubtitleBackgroundMode.glassBlur, 'زجاجي'),
                          ])
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(bg.$2, style: const TextStyle(fontSize: 11)),
                              selected: style.backgroundMode == bg.$1,
                              selectedColor: AppColors.primary,
                              onSelected: (_) => wsNotifier.updateStyle(
                                style.copyWith(backgroundMode: bg.$1),
                              ),
                            ),
                        ],
                      ),
                      const Divider(height: 18),
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome_rounded, color: AppColors.accent, size: 18),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'تلوين تلقائي حسب الشخصية المتحدثة',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Switch(
                            value: rt.config.enabled,
                            onChanged: (v) =>
                                rtNotifier.updateConfig(rt.config.copyWith(enabled: v)),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final m in const [
                            (RealtimeColorMode.autoMl, 'تلقائي AI'),
                            (RealtimeColorMode.exactHair, 'شعر'),
                            (RealtimeColorMode.exactEye, 'عين'),
                            (RealtimeColorMode.fansubDual, 'فانسب'),
                          ])
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(m.$2, style: const TextStyle(fontSize: 11)),
                              selected: rt.config.enabled && rt.config.mode == m.$1,
                              selectedColor: AppColors.accent,
                              labelStyle: TextStyle(
                                color: rt.config.enabled && rt.config.mode == m.$1
                                    ? Colors.black
                                    : null,
                                fontWeight: FontWeight.bold,
                              ),
                              onSelected: (_) => rtNotifier.updateConfig(
                                rt.config.copyWith(enabled: true, mode: m.$1),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              icon: const Icon(Icons.camera_enhance_rounded, size: 16),
                              label: const Text('تحليل الآن', style: TextStyle(fontSize: 12)),
                              onPressed: () =>
                                  _runRealtimeAiFrameAnalysis(forceCueChange: true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.tune_rounded, size: 16),
                              label: const Text('إعدادات AI الكاملة', style: TextStyle(fontSize: 11.5)),
                              onPressed: () {
                                Navigator.pop(ctx);
                                RealtimeAiColoringSheet.show(
                                  context,
                                  onAnalyzeNow: () =>
                                      _runRealtimeAiFrameAnalysis(forceCueChange: true),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Existing action shortcuts
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.upload_file_rounded, size: 17),
                      label: const Text('فتح ملف ترجمة'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _pickExternalSubtitle();
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.layers_outlined, size: 17),
                      label: const Text('ترجمة مزدوجة'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _pickExternalSubtitle(asSecondary: true);
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.palette_outlined, size: 17),
                      label: const Text('خطوط وتنسيق'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        SubtitleStudioSheet.show(
                          context,
                          onCaptureCurrentFrame: _playerService.capturePngScreenshot,
                          onAnalyzeNow: () =>
                              _runRealtimeAiFrameAnalysis(forceCueChange: true),
                        );
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.sync_rounded, size: 17),
                      label: const Text('مزامنة'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _showSubtitleTimeline = true);
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.travel_explore_rounded, size: 17),
                      label: const Text('بحث أونلاين'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        ref.read(studioInitialTabProvider.notifier).state = 2;
                        ref.read(mainShellTabProvider.notifier).state = 2;
                        Navigator.of(context).pop();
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
                            wsNotifier.clearSecondarySubtitles();
                            Navigator.pop(ctx);
                          },
                          child: const Text('إزالة الثانوية'),
                        ),
                    ],
                  ),
                  SizedBox(
                    height: 230,
                    child: SubtitleTimelinePanel(
                      onSeekToCue: (pos) {
                        _playerService.seek(pos);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
                if (s.internalSubtitleTracks.isNotEmpty) ...[
                  const Divider(height: 22),
                  const Text(
                    'ترجمات مدمجة داخل الفيديو (تتلوّن لحظياً عبر VelaColorNet)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  for (final t in s.internalSubtitleTracks)
                    Builder(
                      builder: (_) {
                        final isNo = t.id == 'no';
                        final isAuto = t.id == 'auto';
                        final lowerId = t.id.toLowerCase();
                        final isBitmap =
                            PlayerService.isBitmapSubtitleCodec(t.codec) ||
                                lowerId.endsWith('.sup') ||
                                lowerId.endsWith('.idx');
                        final label = isNo
                            ? 'بدون ترجمة (إيقاف)'
                            : (isAuto
                                ? 'تلقائي (Auto)'
                                : (t.title ?? t.language ?? t.id));
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            isNo
                                ? Icons.subtitles_off_outlined
                                : (isBitmap
                                    ? Icons.image_outlined
                                    : Icons.closed_caption),
                            color: s.selectedSubtitleTrack == t
                                ? AppColors.accent
                                : AppColors.textMuted,
                          ),
                          title: Text(label),
                          subtitle: !isNo && !isAuto && t.codec != null
                              ? Text(
                                  isBitmap
                                      ? '${t.codec} (صورية)'
                                      : '${t.codec} • نصية ذكية',
                                  style: const TextStyle(fontSize: 10.5),
                                )
                              : null,
                          trailing: s.selectedSubtitleTrack == t
                              ? const Icon(Icons.check, color: AppColors.accent)
                              : null,
                          onTap: () {
                            if (isNo) {
                              wsNotifier.clearActiveTrack();
                              _playerService.disableInternalSubtitles();
                            } else if (isBitmap) {
                              wsNotifier.clearActiveTrack();
                              _playerService.setSubtitleTrack(t);
                            } else {
                              wsNotifier.activateEmbeddedSubtitleMode(
                                trackLabel: label,
                              );
                              _playerService.setSubtitleTrack(t);
                            }
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                ],
              ],
            );
          },
          ),
        ),
      ),
    );
  }

  void _showMediaPropertiesDialog() {
    final p = _playerService.state;
    final ws = ref.read(subtitleWorkspaceProvider);
    final rt = ref.read(realtimeColoringProvider);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('خصائص الوسائط والتحليل'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _propLine('العنوان', p.currentMediaTitle ?? '—'),
              _propLine('المسار', _currentPath),
              _propLine('الدقة', p.resolutionLabel),
              _propLine('فيديو كودك', p.videoCodec ?? '—'),
              _propLine('صوت كودك', p.audioCodec ?? '—'),
              _propLine('مفكّك التشفير', p.decoderMode.labelAr),
              _propLine('نسبة العرض', p.aspectMode.labelAr),
              _propLine(
                'الترجمة النشطة',
                ws.fileName ??
                    (ws.usingEmbeddedLiveTrack
                        ? (ws.embeddedTrackLabel ?? 'ترجمة مدمجة')
                        : 'لا توجد'),
              ),
              const Divider(height: 16),
              _propLine('نموذج الذكاء', 'VelaColorNet v${rt.modelVersion}'),
              _propLine('مصدر الالتقاط AI', rt.captureSource.labelAr),
              _propLine('الإطارات المحللة', '${rt.framesAnalyzed} إطار'),
              _propLine('متوسط الكمون', '${rt.lastLatencyMs.toStringAsFixed(1)} ms'),
              _propLine('نسبة التباين', '${rt.contrastRatio.toStringAsFixed(1)}:1'),
            ],
          ),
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

  Widget _propLine(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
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

  void _showMorePlayerActions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => ListenableBuilder(
          listenable: _playerService,
          builder: (ctx, _) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'أدوات MX Player المتقدمة',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    // Speed slider
                    Row(
                      children: [
                        const Icon(Icons.speed_rounded, color: AppColors.accent, size: 20),
                        const SizedBox(width: 8),
                        Text('السرعة: ${_playerService.state.playbackRate.toStringAsFixed(2)}x'),
                        Expanded(
                          child: Slider(
                            min: 0.25,
                            max: 4.0,
                            divisions: 15,
                            value: _playerService.state.playbackRate.clamp(0.25, 4.0),
                            onChanged: (v) {
                              _setPlaybackRateAndPersist(v);
                            },
                          ),
                        ),
                      ],
                    ),
                    ListTile(
                      leading: const Icon(Icons.picture_in_picture_alt_rounded, color: AppColors.accent),
                      title: const Text('نافذة داخل نافذة (PiP)'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _enterPiP();
                      },
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.headphones_rounded, color: AppColors.accent),
                      title: const Text('التشغيل في الخلفية (Background Play)'),
                      value: _backgroundPlayEnabled,
                      onChanged: (v) {
                        setState(() => _backgroundPlayEnabled = v);
                        setSheetState(() {});
                      },
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.loop_rounded, color: AppColors.accent),
                      title: const Text('تكرار الفيديو تلقائياً (Loop)'),
                      value: _loopEnabled,
                      onChanged: (v) {
                        setState(() => _loopEnabled = v);
                        setSheetState(() {});
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.camera_alt_outlined, color: AppColors.accentNeon),
                      title: const Text('حفظ لقطة شاشة (PNG)'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _saveUserScreenshot();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.child_care_rounded, color: AppColors.amberHighlight),
                      title: const Text('تفعيل قفل الأطفال (Kids Lock)'),
                      subtitle: const Text('الفتح بالنقر على الزوايا الأربع بالترتيب'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _setLockMode(_LockMode.kids);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.bedtime_outlined, color: AppColors.amberHighlight),
                      title: Text(
                        _sleepDeadline == null
                            ? 'مؤقّت النوم'
                            : 'مؤقّت النوم (${_sleepDeadline!.difference(DateTime.now()).inMinutes + 1} د)',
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
                                setSheetState(() {});
                              },
                            ),
                        ],
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded, color: AppColors.primaryLight),
                      title: const Text('خصائص الملف والذكاء (Properties)'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _showMediaPropertiesDialog();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.tune_rounded, color: AppColors.primaryLight),
                      title: const Text('الصورة والألوان / A-B Repeat / الأبعاد / فك التشفير'),
                      onTap: () {
                        Navigator.pop(ctx);
                        PlayerSettingsSheet.show(
                          context,
                          _playerService,
                          onEnableKidsLock: () => _setLockMode(_LockMode.kids),
                        );
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.skip_previous_outlined, size: 18),
                              label: const Text('إطار سابق'),
                              onPressed: () {
                                _playerService.stepFrameBackward();
                                _flashCenterToast('إطار سابق (-1)');
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.skip_next_outlined, size: 18),
                              label: const Text('إطار تالٍ'),
                              onPressed: () {
                                _playerService.stepFrameForward();
                                _flashCenterToast('إطار تالٍ (+1)');
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_hasPlaylist)
                      ListTile(
                        leading: const Icon(Icons.queue_music_rounded, color: AppColors.accent),
                        title: Text('قائمة التشغيل (${_currentIndex + 1} / ${widget.playlist!.length})'),
                        onTap: () {
                          Navigator.pop(ctx);
                          _showPlaylistQueueSheet();
                        },
                      ),
                    if (_playerService.state.chapters.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.bookmarks_outlined, color: AppColors.accent),
                        title: Text('الفصول (${_playerService.state.chapters.length})'),
                        onTap: () {
                          Navigator.pop(ctx);
                          _showChaptersSheet();
                        },
                      ),
                    ListTile(
                      leading: const Icon(Icons.terminal_rounded, color: AppColors.accentNeon),
                      title: const Text('تبديل شاشة بيانات البث (Telemetry)'),
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() => _showDiagnosticHud = !_showDiagnosticHud);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _setLockMode(_LockMode mode) {
    setState(() {
      _lockMode = mode;
      _kidsCornerStep = 0;
      _showControls = mode == _LockMode.unlocked;
    });
    _playerService.setKidsLocked(mode != _LockMode.unlocked);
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
  }

  void _flashCenterToast(String message) {
    _indicatorDismissTimer?.cancel();
    setState(() => _centerToast = message);
    _indicatorDismissTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) setState(() => _centerToast = null);
    });
  }

  void _startControlsTimer() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _playerService.state.isPlaying && _lockMode == _LockMode.unlocked) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    if (_lockMode != _LockMode.unlocked) return;
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _startControlsTimer();
    } else {
      _controlsTimer?.cancel();
    }
  }

  void _resetIndicatorTimer() {
    _indicatorDismissTimer?.cancel();
    _indicatorDismissTimer = Timer(const Duration(milliseconds: 950), () {
      if (mounted) {
        setState(() {
          _volumeIndicator = null;
          _brightnessIndicator = null;
          _seekPreviewPos = null;
          _seekPreviewDelta = null;
          _zoomToastScale = null;
          _centerToast = null;
        });
      }
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final stepSec = ref.read(appSettingsProvider).doubleTapSeekSeconds;
    if (key == LogicalKeyboardKey.space) {
      _playerService.playOrPause();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _playerService.seekRelative(Duration(seconds: stepSec));
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _playerService.seekRelative(Duration(seconds: -stepSec));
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
    } else if (key == LogicalKeyboardKey.keyM) {
      _playerService.toggleMute();
      _flashCenterToast(_playerService.state.isMuted ? 'كتم الصوت' : 'إلغاء الكتم');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.bracketRight) {
      final next = (_playerService.state.playbackRate + 0.25).clamp(0.25, 4.0);
      _setPlaybackRateAndPersist(next);
      _flashCenterToast('السرعة: ${next.toStringAsFixed(2)}x');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.bracketLeft) {
      final next = (_playerService.state.playbackRate - 0.25).clamp(0.25, 4.0);
      _setPlaybackRateAndPersist(next);
      _flashCenterToast('السرعة: ${next.toStringAsFixed(2)}x');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.period) {
      _playerService.stepFrameForward();
      _flashCenterToast('إطار تالٍ (+1)');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.comma) {
      _playerService.stepFrameBackward();
      _flashCenterToast('إطار سابق (-1)');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd) {
      final ws = ref.read(subtitleWorkspaceProvider);
      final nextSize = (ws.style.fontSize + 2).clamp(12.0, 52.0);
      ref
          .read(subtitleWorkspaceProvider.notifier)
          .updateStyle(ws.style.copyWith(fontSize: nextSize));
      _flashCenterToast('حجم الترجمة: ${nextSize.round()}pt');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      final ws = ref.read(subtitleWorkspaceProvider);
      final nextSize = (ws.style.fontSize - 2).clamp(12.0, 52.0);
      ref
          .read(subtitleWorkspaceProvider.notifier)
          .updateStyle(ws.style.copyWith(fontSize: nextSize));
      _flashCenterToast('حجم الترجمة: ${nextSize.round()}pt');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyA) {
      ref.read(realtimeColoringProvider.notifier).cycleQuickMode();
      final cfg = ref.read(realtimeColoringProvider).config;
      _flashCenterToast(cfg.enabled ? 'AI: ${cfg.mode.labelAr}' : 'AI: متوقف');
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyS) {
      _cycleAspectMode();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _showChaptersSheet() {
    final chapters = _playerService.state.chapters;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'فصول الفيديو (${chapters.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < chapters.length; i++)
              ListTile(
                dense: true,
                leading: const Icon(Icons.bookmark_outline_rounded, color: AppColors.accent),
                title: Text(chapters[i].title),
                trailing: Text(
                  _formatDuration(chapters[i].start),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                onTap: () {
                  _playerService.seekToChapter(i);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _persistPlaybackProgress();
    _controlsTimer?.cancel();
    _progressSaveTimer?.cancel();
    _indicatorDismissTimer?.cancel();
    _doubleTapResetTimer?.cancel();
    _kidsRippleTimer?.cancel();
    _aiSampleTimer?.cancel();
    _aiFollowUpTimer?.cancel();
    _autoNextTimer?.cancel();
    _sleepTimer?.cancel();
    _subOffsetSub?.close();
    _focusNode.dispose();
    _playerService.removeListener(_onPlayerStateChanged);
    _playerService.positionNotifier.removeListener(_onPositionTick);
    _playerService.embeddedSubtitleNotifier.removeListener(_onEmbeddedSubtitleTick);
    _playerService.dispose();
    NativeSystemControls.setKeepScreenOn(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final neg = d.isNegative;
    final abs = d.abs();
    final h = abs.inHours;
    final m = abs.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = abs.inSeconds.remainder(60).toString().padLeft(2, '0');
    final core = h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
    return neg ? '-$core' : core;
  }

  BoxFit _fitFor(VideoAspectMode mode) {
    switch (mode) {
      case VideoAspectMode.fit:
        return BoxFit.contain;
      case VideoAspectMode.stretch:
      case VideoAspectMode.ratio16x9:
      case VideoAspectMode.ratio21x9:
        return BoxFit.fill;
      case VideoAspectMode.fill:
        return BoxFit.cover;
      case VideoAspectMode.original:
        return BoxFit.none;
    }
  }

  Widget _buildAudioOnlyBackdrop(PlayerStateData pState) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF0B1020),
            Color(0xFF17143A),
            Color(0xFF071B2B),
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 148,
                height: 148,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.brandGradient,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.28),
                      blurRadius: 36,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Icon(
                  pState.isPlaying
                      ? Icons.graphic_eq_rounded
                      : Icons.music_note_rounded,
                  size: 68,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                pState.currentMediaTitle ?? 'ملف صوتي',
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  if (pState.audioCodec != null)
                    _audioMetaChip(pState.audioCodec!.toUpperCase()),
                  if (pState.audioBitrate != null && pState.audioBitrate! > 0)
                    _audioMetaChip('${(pState.audioBitrate! / 1000).round()} kbps'),
                  _audioMetaChip(pState.audioChannelMode.labelAr),
                  if (_backgroundPlayEnabled)
                    _audioMetaChip('تشغيل بالخلفية ✓'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _audioMetaChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white24),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          color: AppColors.accent,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pState = _playerService.state;

    Widget videoContent = RepaintBoundary(
      key: _videoFrameKey,
      child: Video(
        controller: _playerService.controller,
        controls: NoVideoControls,
        fit: _fitFor(pState.aspectMode),
        // Suppress libmpv's default plain-white subtitle view so all text subtitles
        // (external & embedded) render exclusively through VelaColorNet SubtitleOverlay.
        subtitleViewConfiguration: const SubtitleViewConfiguration(
          visible: false,
        ),
      ),
    );
    if (pState.aspectMode == VideoAspectMode.ratio16x9) {
      videoContent = AspectRatio(aspectRatio: 16 / 9, child: videoContent);
    } else if (pState.aspectMode == VideoAspectMode.ratio21x9) {
      videoContent = AspectRatio(aspectRatio: 21 / 9, child: videoContent);
    }

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Video surface (or Audio-Only Studio Backdrop) with rotation & pinch-zoom/pan
            if (pState.isAudioOnly)
              _buildAudioOnlyBackdrop(pState)
            else
              Center(
                child: Transform.translate(
                  offset: pState.panOffset,
                  child: Transform.scale(
                    scale: pState.zoomScale,
                    child: RotatedBox(
                      quarterTurns: _quarterTurns,
                      child: videoContent,
                    ),
                  ),
                ),
              ),

            // 2. Unified MX Gesture Layer (taps, double-taps, long-press, seek, bright, vol, pinch-zoom!)
            if (_lockMode == _LockMode.unlocked)
              _buildUnifiedGestureLayer(pState),

            // 3. Soft brightness dimming fallback (desktop / emulator / extra dim below system min)
            if (_brightness < 0.35)
              IgnorePointer(
                child: Container(
                  color: Colors.black.withValues(
                    alpha: ((0.35 - _brightness) * 1.6).clamp(0.0, 0.72),
                  ),
                ),
              ),

            // 4. Flagship Real-Time AI Character-Adaptive Subtitle Overlay + Subtitle Gestures
            SubtitleOverlay(
              enableDrag: _lockMode == _LockMode.unlocked,
              hudVisible: _showControls || _showSubtitleTimeline,
              onSeekSubtitleDelta: _seekBySubtitleCueStep,
            ),

            // 5. Buffering indicator
            if (pState.isBuffering)
              const IgnorePointer(
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              ),

            // 6. Error overlay
            if (pState.errorMessage != null)
              Center(
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 40),
                      const SizedBox(height: 10),
                      const Text(
                        'تعذّر تشغيل هذا المقطع',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        pState.errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                            onPressed: () => _openCurrentMedia(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // 7. MX Gesture Side Bars & Center HUD Toasts
            _buildMxGestureHuds(pState),

            // 8. Zoom Reset Pill when pinched
            if (_lockMode == _LockMode.unlocked &&
                (pState.zoomScale - 1.0).abs() > 0.05)
              Positioned(
                top: 68,
                left: 0,
                right: 0,
                child: Center(
                  child: ActionChip(
                    backgroundColor: Colors.black87,
                    side: const BorderSide(color: AppColors.accent),
                    label: Text(
                      '${(pState.zoomScale * 100).round()}% • إعادة ضبط',
                      style: const TextStyle(color: Colors.white, fontSize: 11.5),
                    ),
                    onPressed: _playerService.resetZoomPan,
                  ),
                ),
              ),

            // 9. MX Controls Overlay (Top Bar + Left Quick Strip + Bottom Bar)
            if (_lockMode == _LockMode.unlocked)
              AnimatedOpacity(
                opacity: _showControls ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: _buildMxControlsOverlay(pState),
                ),
              ),

            // 10. Lock / Kids Lock Overlay
            if (_lockMode != _LockMode.unlocked) _buildLockOverlay(),

            // 11. Auto-Next Episode Countdown
            if (_autoNextCountdownSec != null && _hasNext)
              PositionedDirectional(
                bottom: 92,
                end: 18,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.accent),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الفيديو التالي خلال $_autoNextCountdownSec ث',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: _cancelAutoNext,
                            child: const Text('إلغاء'),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            onPressed: () => _playPlaylistOffset(1),
                            child: const Text('تشغيل الآن'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // 12. Real Telemetry HUD
            if (_showDiagnosticHud)
              Consumer(
                builder: (_, ref, _) {
                  final ws = ref.watch(subtitleWorkspaceProvider);
                  return DiagnosticHudOverlay(
                    playerService: _playerService,
                    subtitleCueCount: ws.cues.length,
                    subtitleOffsetMs: ws.offset.inMilliseconds,
                    subtitleEncoding: ws.encodingName,
                    onClose: () => setState(() => _showDiagnosticHud = false),
                  );
                },
              ),

            // 13. Live Subtitle Timeline Sync Scrubber
            if (_showSubtitleTimeline)
              Positioned(
                left: 16,
                right: 16,
                bottom: _showControls ? 116 : 24,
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

  /// Unified GestureDetector using ONLY onScaleStart/Update/End (zero drag+scale conflict!).
  Widget _buildUnifiedGestureLayer(PlayerStateData pState) {
    final settings = ref.read(appSettingsProvider);
    final doubleTapSec = settings.doubleTapSeekSeconds;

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
              _playerService.seekRelative(Duration(seconds: -doubleTapSec));
              _doubleTapResetTimer?.cancel();
              setState(() {
                _doubleTapAccumSec =
                    (_doubleTapSide == 'left' ? _doubleTapAccumSec : 0) + doubleTapSec;
                _doubleTapSide = 'left';
              });
              _doubleTapResetTimer = Timer(const Duration(milliseconds: 900), () {
                if (mounted) {
                  setState(() {
                    _doubleTapAccumSec = 0;
                    _doubleTapSide = null;
                  });
                }
              });
            } else if (x > w * 0.65) {
              _playerService.seekRelative(Duration(seconds: doubleTapSec));
              _doubleTapResetTimer?.cancel();
              setState(() {
                _doubleTapAccumSec =
                    (_doubleTapSide == 'right' ? _doubleTapAccumSec : 0) + doubleTapSec;
                _doubleTapSide = 'right';
              });
              _doubleTapResetTimer = Timer(const Duration(milliseconds: 900), () {
                if (mounted) {
                  setState(() {
                    _doubleTapAccumSec = 0;
                    _doubleTapSide = null;
                  });
                }
              });
            } else {
              _playerService.playOrPause();
            }
          },
          onScaleStart: (details) {
            _dragAxis = _ActiveDragAxis.none;
            _dragStartScale = pState.zoomScale;
            _dragStartPan = pState.panOffset;
            _dragStartFocal = details.localFocalPoint;
            _dragStartBrightness = _brightness;
            _dragStartVolume = pState.volume;
            _dragStartPos = _playerService.positionNotifier.value;
            _lastScaleFactor = 1.0;
          },
          onScaleUpdate: (details) {
            if (details.pointerCount >= 2 && settings.pinchZoomEnabled) {
              final nextScale = (_dragStartScale * details.scale).clamp(0.5, 4.0);
              final deltaPan = details.localFocalPoint - _dragStartFocal;
              _lastScaleFactor = details.scale;
              _playerService.setZoomPan(nextScale, _dragStartPan + deltaPan);
              setState(() => _zoomToastScale = nextScale);
              _resetIndicatorTimer();
              return;
            }

            if (details.pointerCount != 1) return;
            final delta = details.localFocalPoint - _dragStartFocal;
            if (_dragAxis == _ActiveDragAxis.none) {
              if (delta.distance < 10) return;
              if (delta.dx.abs() > delta.dy.abs() && settings.gestureSeekEnabled) {
                _dragAxis = _ActiveDragAxis.seek;
              } else if (_dragStartFocal.dx < w * 0.5 &&
                  settings.gestureBrightnessEnabled) {
                _dragAxis = _ActiveDragAxis.brightness;
              } else if (_dragStartFocal.dx >= w * 0.5 &&
                  settings.gestureVolumeEnabled) {
                _dragAxis = _ActiveDragAxis.volume;
              }
            }

            switch (_dragAxis) {
              case _ActiveDragAxis.seek:
                final deltaMs = (delta.dx * 160).round();
                final maxMs = pState.duration.inMilliseconds;
                final targetMs = maxMs > 0
                    ? (_dragStartPos.inMilliseconds + deltaMs).clamp(0, maxMs)
                    : (_dragStartPos.inMilliseconds + deltaMs).clamp(0, 0x7FFFFFFF);
                setState(() {
                  _seekPreviewPos = Duration(milliseconds: targetMs);
                  _seekPreviewDelta =
                      Duration(milliseconds: targetMs - _dragStartPos.inMilliseconds);
                });
                break;
              case _ActiveDragAxis.brightness:
                final nextB = (_dragStartBrightness - (delta.dy / (h * 0.72)))
                    .clamp(0.02, 1.0);
                setState(() {
                  _brightness = nextB;
                  _brightnessIndicator = nextB;
                });
                unawaited(NativeSystemControls.setBrightness(nextB));
                if (settings.rememberBrightness) {
                  try {
                    ref.read(appPreferencesProvider).setLastBrightness(nextB);
                  } catch (_) {}
                }
                _resetIndicatorTimer();
                break;
              case _ActiveDragAxis.volume:
                final nextV =
                    (_dragStartVolume - (delta.dy / (h * 0.65)) * 200.0)
                        .clamp(0.0, 200.0);
                _playerService.setVolume(nextV);
                setState(() => _volumeIndicator = nextV);
                _resetIndicatorTimer();
                break;
              case _ActiveDragAxis.none:
                break;
            }
          },
          onScaleEnd: (_) {
            if (_dragAxis == _ActiveDragAxis.seek && _seekPreviewPos != null) {
              _playerService.seek(_seekPreviewPos!);
              _resetIndicatorTimer();
            } else if ((_lastScaleFactor - 1.0).abs() > 0.05) {
              _resetIndicatorTimer();
            }
            _dragAxis = _ActiveDragAxis.none;
          },
          child: const SizedBox.expand(),
        );
      },
    );
  }

  Widget _buildMxGestureHuds(PlayerStateData pState) {
    return Stack(
      children: [
        if (pState.isSpeedBoosted)
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              margin: const EdgeInsets.only(top: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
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
                    style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),

        // Double-Tap Cumulative Ripple Pill
        if (_doubleTapSide != null && _doubleTapAccumSec > 0)
          Align(
            alignment: _doubleTapSide == 'left'
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 38),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
              ),
              child: Text(
                _doubleTapSide == 'left'
                    ? '⏪ -$_doubleTapAccumSec ث'
                    : '+$_doubleTapAccumSec ث ⏩',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ),

        // MX Side Vertical Bar: Brightness (Left)
        if (_brightnessIndicator != null)
          Positioned(
            left: 24,
            top: 0,
            bottom: 0,
            child: Center(
              child: _verticalHudBar(
                icon: Icons.brightness_6_rounded,
                value: _brightnessIndicator!.clamp(0.0, 1.0),
                label: '${(_brightnessIndicator! * 100).round()}%',
                color: AppColors.amberHighlight,
              ),
            ),
          ),

        // MX Side Vertical Bar: Volume 0..200% (Right)
        if (_volumeIndicator != null)
          Positioned(
            right: 24,
            top: 0,
            bottom: 0,
            child: Center(
              child: _verticalHudBar(
                icon: _volumeIndicator! == 0
                    ? Icons.volume_off_rounded
                    : (_volumeIndicator! > 100
                        ? Icons.offline_bolt_rounded
                        : Icons.volume_up_rounded),
                value: (_volumeIndicator! / 200.0).clamp(0.0, 1.0),
                label: '${_volumeIndicator!.toInt()}%',
                color: _volumeIndicator! > 100
                    ? AppColors.amberHighlight
                    : AppColors.accent,
              ),
            ),
          ),

        // Center Seek / Zoom / Toast Pill
        if (_seekPreviewPos != null || _zoomToastScale != null || _centerToast != null)
          IgnorePointer(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_seekPreviewPos != null) ...[
                      Text(
                        _formatDuration(_seekPreviewPos!),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                          fontFamily: 'monospace',
                          color: Colors.white,
                        ),
                      ),
                      if (_seekPreviewDelta != null)
                        Text(
                          '[${_seekPreviewDelta!.isNegative ? '' : '+'}${_formatDuration(_seekPreviewDelta!)}]',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.accent,
                            fontFamily: 'monospace',
                          ),
                        ),
                    ] else if (_zoomToastScale != null)
                      Text(
                        'التكبير: ${(_zoomToastScale! * 100).round()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: Colors.white,
                        ),
                      )
                    else if (_centerToast != null)
                      Text(
                        _centerToast!,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _verticalHudBar({
    required IconData icon,
    required double value,
    required String label,
    required Color color,
  }) {
    return IgnorePointer(
      child: Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            SizedBox(
              height: 112,
              width: 6,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: RotatedBox(
                  quarterTurns: -1,
                  child: LinearProgressIndicator(
                    value: value,
                    backgroundColor: Colors.white24,
                    color: color,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLockOverlay() {
    if (_lockMode == _LockMode.kids) {
      return Stack(
        fit: StackFit.expand,
        children: [
          // Playful kids touch canvas + 4-corner sequential unlock (TL -> TR -> BR -> BL)
          LayoutBuilder(
            builder: (ctx, c) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                final pos = d.localPosition;
                final isLeft = pos.dx < 90;
                final isRight = pos.dx > c.maxWidth - 90;
                final isTop = pos.dy < 90;
                final isBottom = pos.dy > c.maxHeight - 90;

                if ((_kidsCornerStep == 0 && isLeft && isTop) ||
                    (_kidsCornerStep == 1 && isRight && isTop) ||
                    (_kidsCornerStep == 2 && isRight && isBottom) ||
                    (_kidsCornerStep == 3 && isLeft && isBottom)) {
                  _kidsCornerStep++;
                  if (_kidsCornerStep >= 4) {
                    _setLockMode(_LockMode.unlocked);
                    return;
                  }
                } else {
                  _kidsCornerStep = (isLeft && isTop) ? 1 : 0;
                }

                setState(() {
                  _kidsRipplePoints.add(pos);
                  if (_kidsRipplePoints.length > 6) _kidsRipplePoints.removeAt(0);
                });
                _kidsRippleTimer?.cancel();
                _kidsRippleTimer = Timer(const Duration(milliseconds: 900), () {
                  if (mounted) setState(() => _kidsRipplePoints.clear());
                });
              },
              child: CustomPaint(
                painter: _KidsStarsPainter(List.of(_kidsRipplePoints)),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Positioned(
            top: 24,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.amberHighlight),
                ),
                child: Text(
                  'قفل الأطفال نشط • انقر الزوايا الأربع ($_kidsCornerStep/4)',
                  style: const TextStyle(
                    color: AppColors.amberHighlight,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Normal Screen Lock
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: FloatingActionButton.small(
          heroTag: 'unlock_btn',
          backgroundColor: Colors.black87,
          foregroundColor: AppColors.amberHighlight,
          onPressed: () => _setLockMode(_LockMode.unlocked),
          child: const Icon(Icons.lock_rounded),
        ),
      ),
    );
  }

  Widget _buildMxControlsOverlay(PlayerStateData pState) {
    final maxMs = pState.duration.inMilliseconds.toDouble();
    final decoderBadge = switch (pState.decoderMode) {
      DecoderMode.hw => 'HW',
      DecoderMode.hwPlus => 'HW+',
      DecoderMode.sw => 'SW',
    };

    return SafeArea(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // ── Exact MX Player Top Bar ──
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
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
                              fontSize: 14,
                              color: Colors.white,
                            ),
                          ),
                          Consumer(
                            builder: (_, ref, _) {
                              final ws = ref.watch(subtitleWorkspaceProvider);
                              final subLabel = ws.fileName ??
                                  (ws.usingEmbeddedLiveTrack
                                      ? ws.embeddedTrackLabel ?? 'ترجمة مدمجة'
                                      : null);
                              return Row(
                                children: [
                                  if (_hasPlaylist)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(end: 8),
                                      child: Text(
                                        '${_currentIndex + 1} / ${widget.playlist!.length}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ),
                                  if (subLabel != null)
                                    Flexible(
                                      child: Text(
                                        subLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.accent,
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    // Live AI Character Color Indicator Pill (1-tap controls!)
                    if (!pState.isAudioOnly)
                      Consumer(
                        builder: (_, ref, _) {
                          final rt = ref.watch(realtimeColoringProvider);
                          final aiDotColor = rt.config.enabled
                              ? Color(rt.hasLivePrediction ? rt.livePrimaryArgb : 0xFF22D3EE)
                              : Colors.white38;
                          return InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => RealtimeAiColoringSheet.show(
                              context,
                              onAnalyzeNow: () =>
                                  _runRealtimeAiFrameAnalysis(forceCueChange: true),
                            ),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: rt.config.enabled ? aiDotColor : Colors.white24,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: aiDotColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    'AI',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    // Iconic MX HW/HW+/SW Decoder Badge Button
                    if (!pState.isAudioOnly)
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: _showDecoderSwitcherDialog,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white12,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white30),
                          ),
                          child: Text(
                            decoderBadge,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'الصوت والمعادل 200%',
                      icon: Icon(
                        Icons.music_note_rounded,
                        color: pState.isAudioBoosted ? AppColors.accent : Colors.white,
                      ),
                      onPressed: _showAudioSheetWithTracks,
                    ),
                    if (_hasPlaylist)
                      IconButton(
                        tooltip: 'قائمة التشغيل',
                        icon: const Icon(
                          Icons.queue_music_rounded,
                          color: Colors.white,
                        ),
                        onPressed: _showPlaylistQueueSheet,
                      ),
                    Consumer(
                      builder: (_, ref, _) {
                        final visible = ref.watch(
                          subtitleWorkspaceProvider.select((s) => s.isVisible),
                        );
                        final hasSub = ref.watch(
                          subtitleWorkspaceProvider.select(
                            (s) => s.hasCues || s.usingEmbeddedLiveTrack,
                          ),
                        );
                        return GestureDetector(
                          onLongPress: () {
                            ref
                                .read(subtitleWorkspaceProvider.notifier)
                                .toggleVisibility();
                            final nowVisible =
                                ref.read(subtitleWorkspaceProvider).isVisible;
                            _flashCenterToast(
                              nowVisible ? 'الترجمة: ظاهرة' : 'الترجمة: مخفية',
                            );
                          },
                          child: IconButton(
                            tooltip: 'الترجمة والمسارات (ضغط مطول للإخفاء/الإظهار)',
                            icon: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  visible
                                      ? Icons.closed_caption_rounded
                                      : Icons.closed_caption_outlined,
                                  color: visible ? AppColors.accent : Colors.white,
                                ),
                                if (visible && hasSub)
                                  Positioned(
                                    right: -2,
                                    top: -2,
                                    child: Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: AppColors.accentNeon,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.black,
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            onPressed: _showTrackAndSubtitleMenu,
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'المزيد',
                      icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                      onPressed: _showMorePlayerActions,
                    ),
                  ],
                ),
              ),

              // ── Exact MX Player Bottom Transport Bar (60fps ValueListenableBuilder!) ──
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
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
                    ValueListenableBuilder<Duration>(
                      valueListenable: _playerService.positionNotifier,
                      builder: (_, pos, _) => ValueListenableBuilder<Duration>(
                        valueListenable: _playerService.bufferNotifier,
                        builder: (_, buf, _) {
                          final curMs = pos.inMilliseconds.toDouble();
                          final bufMs = buf.inMilliseconds.toDouble();
                          final remaining = pState.duration - pos;
                          return Row(
                            children: [
                              Text(
                                _formatDuration(pos),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontFamily: 'monospace',
                                  color: Colors.white,
                                ),
                              ),
                              Expanded(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Slider(
                                      value: maxMs > 0 ? curMs.clamp(0.0, maxMs) : 0.0,
                                      secondaryTrackValue:
                                          maxMs > 0 ? bufMs.clamp(0.0, maxMs) : 0.0,
                                      max: maxMs > 0 ? maxMs : 1.0,
                                      onChanged: (v) {
                                        _playerService.seek(
                                          Duration(milliseconds: v.toInt()),
                                        );
                                      },
                                    ),
                                    if (pState.chapters.isNotEmpty && maxMs > 0)
                                      IgnorePointer(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 24),
                                          child: LayoutBuilder(
                                            builder: (_, c) => SizedBox(
                                              width: c.maxWidth,
                                              height: 12,
                                              child: Stack(
                                                children: [
                                                  for (final ch in pState.chapters)
                                                    if (ch.start.inMilliseconds > 0 &&
                                                        ch.start.inMilliseconds < maxMs)
                                                      Positioned(
                                                        left: (ch.start.inMilliseconds / maxMs) *
                                                            c.maxWidth,
                                                        top: 2,
                                                        child: Container(
                                                          width: 2.5,
                                                          height: 8,
                                                          decoration: BoxDecoration(
                                                            color: AppColors.amberHighlight,
                                                            borderRadius:
                                                                BorderRadius.circular(2),
                                                          ),
                                                        ),
                                                      ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: () => setState(
                                  () => _showRemainingDuration = !_showRemainingDuration,
                                ),
                                child: Text(
                                  _showRemainingDuration
                                      ? _formatDuration(-remaining)
                                      : _formatDuration(pState.duration),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontFamily: 'monospace',
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    Row(
                      children: [
                        // Lock (Tap = Normal, Long Press = Kids Lock!)
                        GestureDetector(
                          onLongPress: () => _setLockMode(_LockMode.kids),
                          child: IconButton(
                            tooltip: 'قفل الشاشة (ضغط مطول لقفل الأطفال)',
                            icon: const Icon(Icons.lock_open_rounded, color: Colors.white),
                            onPressed: () => _setLockMode(_LockMode.normal),
                          ),
                        ),
                        const Spacer(),
                        if (_hasPlaylist)
                          IconButton(
                            tooltip: 'الفيديو السابق',
                            icon: Icon(
                              Icons.skip_previous_rounded,
                              size: 28,
                              color: _hasPrev ? Colors.white : Colors.white30,
                            ),
                            onPressed: _hasPrev ? () => _playPlaylistOffset(-1) : null,
                          ),
                        IconButton(
                          tooltip: 'رجوع',
                          icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
                          onPressed: () => _playerService.seekRelative(
                            Duration(
                              seconds: -ref.read(appSettingsProvider).doubleTapSeekSeconds,
                            ),
                          ),
                        ),
                        IconButton(
                          iconSize: 44,
                          color: AppColors.accent,
                          icon: Icon(
                            pState.isPlaying
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_filled_rounded,
                          ),
                          onPressed: _playerService.playOrPause,
                        ),
                        IconButton(
                          tooltip: 'تقديم',
                          icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
                          onPressed: () => _playerService.seekRelative(
                            Duration(
                              seconds: ref.read(appSettingsProvider).doubleTapSeekSeconds,
                            ),
                          ),
                        ),
                        if (_hasPlaylist)
                          IconButton(
                            tooltip: 'الفيديو التالي',
                            icon: Icon(
                              Icons.skip_next_rounded,
                              size: 28,
                              color: _hasNext ? Colors.white : Colors.white30,
                            ),
                            onPressed: _hasNext ? () => _playPlaylistOffset(1) : null,
                          ),
                        const Spacer(),
                        if (pState.chapters.isNotEmpty)
                          IconButton(
                            tooltip: 'الفصول',
                            icon: const Icon(Icons.bookmarks_outlined, color: Colors.white, size: 20),
                            onPressed: _showChaptersSheet,
                          ),
                        if (!pState.isAudioOnly) ...[
                          IconButton(
                            tooltip: 'تدوير الشاشة',
                            icon: const Icon(Icons.screen_rotation_rounded, color: Colors.white, size: 21),
                            onPressed: _cycleRotation,
                          ),
                          IconButton(
                            tooltip: 'نسبة الأبعاد (${pState.aspectMode.shortLabel})',
                            icon: const Icon(Icons.aspect_ratio_rounded, color: Colors.white, size: 21),
                            onPressed: _cycleAspectMode,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          // ── Iconic MX Player Left-Edge Floating Quick-Action Strip ──
          PositionedDirectional(
            start: 8,
            top: 0,
            bottom: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.48),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _stripBtn(
                      label: '${pState.playbackRate}x',
                      icon: Icons.speed_rounded,
                      onTap: () {
                        final rates = const [0.75, 1.0, 1.25, 1.5, 2.0];
                        final idx = rates.indexWhere((r) => (r - pState.playbackRate).abs() < 0.05);
                        final next = rates[(idx + 1) % rates.length];
                        _setPlaybackRateAndPersist(next);
                        _flashCenterToast('السرعة: ${next}x');
                      },
                    ),
                    _stripBtn(
                      icon: Icons.headphones_rounded,
                      active: _backgroundPlayEnabled,
                      onTap: () {
                        setState(() => _backgroundPlayEnabled = !_backgroundPlayEnabled);
                        _flashCenterToast(
                          _backgroundPlayEnabled
                              ? 'التشغيل بالخلفية: مفعّل'
                              : 'التشغيل بالخلفية: متوقف',
                        );
                      },
                    ),
                    if (!pState.isAudioOnly)
                      _stripBtn(
                        icon: Icons.picture_in_picture_alt_rounded,
                        onTap: _enterPiP,
                      ),
                    _stripBtn(
                      icon: pState.isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      active: pState.isMuted,
                      onTap: _playerService.toggleMute,
                    ),
                    _stripBtn(
                      icon: Icons.repeat_one_rounded,
                      active: pState.abRepeat.isActive || pState.abRepeat.pointA != null,
                      onTap: () {
                        if (pState.abRepeat.pointA == null) {
                          _playerService.setAbRepeatPointA();
                          _flashCenterToast('تم تحديد نقطة A');
                        } else if (pState.abRepeat.pointB == null) {
                          _playerService.setAbRepeatPointB();
                          _flashCenterToast('تم تفعيل تكرار A-B');
                        } else {
                          _playerService.clearAbRepeat();
                          _flashCenterToast('تم إلغاء تكرار A-B');
                        }
                      },
                    ),
                    if (!pState.isAudioOnly)
                      _stripBtn(
                        icon: Icons.camera_alt_outlined,
                        onTap: _saveUserScreenshot,
                      ),
                    if (!pState.isAudioOnly)
                      Consumer(
                        builder: (_, ref, _) {
                          final enabled = ref.watch(
                            realtimeColoringProvider.select((s) => s.config.enabled),
                          );
                          return _stripBtn(
                            icon: Icons.auto_awesome_rounded,
                            active: enabled,
                            onTap: () {
                              ref.read(realtimeColoringProvider.notifier).cycleQuickMode();
                              final updated = ref.read(realtimeColoringProvider).config;
                              _flashCenterToast(
                                updated.enabled
                                    ? 'AI: ${updated.mode.labelAr}'
                                    : 'AI: متوقف',
                              );
                            },
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stripBtn({
    required IconData icon,
    String? label,
    bool active = false,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
        child: label != null
            ? Text(
                label,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              )
            : Icon(
                icon,
                size: 18,
                color: active ? AppColors.accent : Colors.white70,
              ),
      ),
    );
  }
}

class _KidsStarsPainter extends CustomPainter {
  final List<Offset> points;
  _KidsStarsPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [
      const Color(0xFF22D3EE),
      const Color(0xFFFBBF24),
      const Color(0xFFF472B6),
      const Color(0xFF4ADE80),
      const Color(0xFFA78BFA),
    ];
    for (int i = 0; i < points.length; i++) {
      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: 0.72)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(points[i], 28.0, paint);
      final ring = Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      canvas.drawCircle(points[i], 38.0, ring);
    }
  }

  @override
  bool shouldRepaint(covariant _KidsStarsPainter oldDelegate) => true;
}
