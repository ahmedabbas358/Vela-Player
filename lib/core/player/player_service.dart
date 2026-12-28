import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:player/player.dart';

/// Supported audio channel routing / downmix modes mapped directly to libmpv `audio-channels`.
enum AudioChannelMode {
  auto('تلقائي', 'auto-safe'),
  stereo('ستيريو 2.0', 'stereo'),
  mono('أحادي Mono', 'mono'),
  leftOnly('القناة اليسرى', 'fl'),
  rightOnly('القناة اليمنى', 'fr');

  final String labelAr;
  final String mpvValue;
  const AudioChannelMode(this.labelAr, this.mpvValue);
}

/// Embedded chapter marker loaded from libmpv `chapter-list`.
class MediaChapter {
  final String title;
  final Duration start;

  const MediaChapter({required this.title, required this.start});
}

/// Raw video frame returned by libmpv `screenshot(format: null)` (BGRA bytes).
class RawVideoFrame {
  final Uint8List bgraBytes;
  final int width;
  final int height;

  const RawVideoFrame({
    required this.bgraBytes,
    required this.width,
    required this.height,
  });
}

class PlayerStateData {
  final bool isPlaying;
  final bool isBuffering;
  final bool isCompleted;
  final String? errorMessage;
  final Duration position;
  final Duration duration;
  final Duration buffer;
  final int? videoWidth;
  final int? videoHeight;
  final double? audioBitrate;
  final String? audioCodec;
  final String? videoCodec;
  final double volume; // 0.0 to 200.0 (values > 100.0 represent Audio Boost)
  final bool isMuted;
  final double playbackRate;
  final bool isSpeedBoosted;
  final String? currentMediaTitle;
  final String? currentMediaPath;
  final bool isAudioOnly;
  final List<AudioTrack> audioTracks;
  final AudioTrack? selectedAudioTrack;
  final List<SubtitleTrack> internalSubtitleTracks;
  final SubtitleTrack? selectedSubtitleTrack;
  final bool isBitmapSubtitleActive;
  final int subtitleDelayMs;
  final DecoderMode decoderMode;
  final VideoAspectMode aspectMode;
  final double zoomScale; // 0.5 .. 4.0 (MX Player pinch-to-zoom)
  final Offset panOffset;
  final EqualizerPreset equalizerPreset;
  final List<double> equalizerGains;
  final bool isNightMode;
  final bool softLimiterEnabled;
  final bool voiceClarityEnabled;
  final bool loudnessNormEnabled;
  final bool audioPassthroughEnabled;
  final AudioChannelMode audioChannelMode;
  final int audioDelayMs;
  final double videoBrightness; // -100 .. 100
  final double videoContrast; // -100 .. 100
  final double videoSaturation; // -100 .. 100
  final double videoGamma; // -100 .. 100
  final double videoHue; // -100 .. 100
  final bool debandEnabled;
  final List<MediaChapter> chapters;
  final AbRepeatState abRepeat;
  final bool isKidsLocked;

  const PlayerStateData({
    this.isPlaying = false,
    this.isBuffering = false,
    this.isCompleted = false,
    this.errorMessage,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffer = Duration.zero,
    this.videoWidth,
    this.videoHeight,
    this.audioBitrate,
    this.audioCodec,
    this.videoCodec,
    this.volume = 100.0,
    this.isMuted = false,
    this.playbackRate = 1.0,
    this.isSpeedBoosted = false,
    this.currentMediaTitle,
    this.currentMediaPath,
    this.isAudioOnly = false,
    this.audioTracks = const [],
    this.selectedAudioTrack,
    this.internalSubtitleTracks = const [],
    this.selectedSubtitleTrack,
    this.isBitmapSubtitleActive = false,
    this.subtitleDelayMs = 0,
    this.decoderMode = DecoderMode.hw,
    this.aspectMode = VideoAspectMode.fit,
    this.zoomScale = 1.0,
    this.panOffset = Offset.zero,
    this.equalizerPreset = EqualizerPreset.flat,
    this.equalizerGains = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.isNightMode = false,
    this.softLimiterEnabled = true,
    this.voiceClarityEnabled = false,
    this.loudnessNormEnabled = false,
    this.audioPassthroughEnabled = false,
    this.audioChannelMode = AudioChannelMode.auto,
    this.audioDelayMs = 0,
    this.videoBrightness = 0,
    this.videoContrast = 0,
    this.videoSaturation = 0,
    this.videoGamma = 0,
    this.videoHue = 0,
    this.debandEnabled = false,
    this.chapters = const [],
    this.abRepeat = const AbRepeatState(),
    this.isKidsLocked = false,
  });

  bool get isAudioBoosted => volume > 100.0;

  bool get hasPictureAdjustments =>
      videoBrightness != 0 ||
      videoContrast != 0 ||
      videoSaturation != 0 ||
      videoGamma != 0 ||
      videoHue != 0 ||
      debandEnabled;

  String get resolutionLabel {
    if (videoWidth == null || videoHeight == null || videoWidth == 0) {
      return isAudioOnly ? 'صوت فقط' : '—';
    }
    return '${videoWidth}x$videoHeight';
  }

  PlayerStateData copyWith({
    bool? isPlaying,
    bool? isBuffering,
    bool? isCompleted,
    String? errorMessage,
    bool clearError = false,
    bool clearMediaMeta = false,
    Duration? position,
    Duration? duration,
    Duration? buffer,
    int? videoWidth,
    int? videoHeight,
    double? audioBitrate,
    String? audioCodec,
    String? videoCodec,
    double? volume,
    bool? isMuted,
    double? playbackRate,
    bool? isSpeedBoosted,
    String? currentMediaTitle,
    String? currentMediaPath,
    bool? isAudioOnly,
    List<AudioTrack>? audioTracks,
    AudioTrack? selectedAudioTrack,
    List<SubtitleTrack>? internalSubtitleTracks,
    SubtitleTrack? selectedSubtitleTrack,
    bool? isBitmapSubtitleActive,
    int? subtitleDelayMs,
    DecoderMode? decoderMode,
    VideoAspectMode? aspectMode,
    double? zoomScale,
    Offset? panOffset,
    EqualizerPreset? equalizerPreset,
    List<double>? equalizerGains,
    bool? isNightMode,
    bool? softLimiterEnabled,
    bool? voiceClarityEnabled,
    bool? loudnessNormEnabled,
    bool? audioPassthroughEnabled,
    AudioChannelMode? audioChannelMode,
    int? audioDelayMs,
    double? videoBrightness,
    double? videoContrast,
    double? videoSaturation,
    double? videoGamma,
    double? videoHue,
    bool? debandEnabled,
    List<MediaChapter>? chapters,
    AbRepeatState? abRepeat,
    bool? isKidsLocked,
  }) {
    return PlayerStateData(
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      isCompleted: isCompleted ?? this.isCompleted,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      position: position ?? this.position,
      duration: duration ?? this.duration,
      buffer: buffer ?? this.buffer,
      videoWidth: clearMediaMeta ? videoWidth : (videoWidth ?? this.videoWidth),
      videoHeight:
          clearMediaMeta ? videoHeight : (videoHeight ?? this.videoHeight),
      audioBitrate:
          clearMediaMeta ? audioBitrate : (audioBitrate ?? this.audioBitrate),
      audioCodec: clearMediaMeta ? audioCodec : (audioCodec ?? this.audioCodec),
      videoCodec: clearMediaMeta ? videoCodec : (videoCodec ?? this.videoCodec),
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      playbackRate: playbackRate ?? this.playbackRate,
      isSpeedBoosted: isSpeedBoosted ?? this.isSpeedBoosted,
      currentMediaTitle: currentMediaTitle ?? this.currentMediaTitle,
      currentMediaPath: currentMediaPath ?? this.currentMediaPath,
      isAudioOnly: isAudioOnly ?? this.isAudioOnly,
      audioTracks: audioTracks ?? this.audioTracks,
      selectedAudioTrack: clearMediaMeta
          ? selectedAudioTrack
          : (selectedAudioTrack ?? this.selectedAudioTrack),
      internalSubtitleTracks:
          internalSubtitleTracks ?? this.internalSubtitleTracks,
      selectedSubtitleTrack: clearMediaMeta
          ? selectedSubtitleTrack
          : (selectedSubtitleTrack ?? this.selectedSubtitleTrack),
      isBitmapSubtitleActive:
          isBitmapSubtitleActive ?? this.isBitmapSubtitleActive,
      subtitleDelayMs: subtitleDelayMs ?? this.subtitleDelayMs,
      decoderMode: decoderMode ?? this.decoderMode,
      aspectMode: aspectMode ?? this.aspectMode,
      zoomScale: zoomScale ?? this.zoomScale,
      panOffset: panOffset ?? this.panOffset,
      equalizerPreset: equalizerPreset ?? this.equalizerPreset,
      equalizerGains: equalizerGains ?? this.equalizerGains,
      isNightMode: isNightMode ?? this.isNightMode,
      softLimiterEnabled: softLimiterEnabled ?? this.softLimiterEnabled,
      voiceClarityEnabled: voiceClarityEnabled ?? this.voiceClarityEnabled,
      loudnessNormEnabled: loudnessNormEnabled ?? this.loudnessNormEnabled,
      audioPassthroughEnabled:
          audioPassthroughEnabled ?? this.audioPassthroughEnabled,
      audioChannelMode: audioChannelMode ?? this.audioChannelMode,
      audioDelayMs: audioDelayMs ?? this.audioDelayMs,
      videoBrightness: videoBrightness ?? this.videoBrightness,
      videoContrast: videoContrast ?? this.videoContrast,
      videoSaturation: videoSaturation ?? this.videoSaturation,
      videoGamma: videoGamma ?? this.videoGamma,
      videoHue: videoHue ?? this.videoHue,
      debandEnabled: debandEnabled ?? this.debandEnabled,
      chapters: chapters ?? this.chapters,
      abRepeat: abRepeat ?? this.abRepeat,
      isKidsLocked: isKidsLocked ?? this.isKidsLocked,
    );
  }
}

/// Real production player controller wrapping `media_kit` (libmpv) with:
/// - Separate 60fps ValueNotifiers for position/buffer/embedded subtitles (zero full-tree jank)
/// - Full embedded text vs bitmap (PGS/VobSub/DVB) subtitle routing
/// - Pro Audio DSP: 200% boost, limiter, 10-band EQ, Night DRC, Voice Clarity, Loudness Norm,
///   channel downmix, HDMI passthrough, external audio loading
/// - Picture controls (Brightness/Contrast/Saturation/Gamma/Hue/Anime Deband), Frame Stepping, Chapters
class PlayerService extends ChangeNotifier {
  late Player player;
  late VideoController controller;

  /// High-frequency notifiers to prevent full-screen rebuilds on every playback tick.
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> bufferNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<List<String>> embeddedSubtitleNotifier =
      ValueNotifier(const ['', '']);

  static const Set<String> audioFileExtensions = {
    'mp3', 'flac', 'aac', 'm4a', 'ogg', 'opus', 'wav', 'wma', 'aiff', 'aif',
    'alac', 'ape', 'wv', 'tta', 'dsf', 'dff', 'ac3', 'eac3', 'dts', 'amr',
    'awb', 'mid', 'midi', 'mka', 'ra', 'mp2',
  };

  static bool isAudioExtension(String path) {
    final clean = path.split('?').first;
    final dot = clean.lastIndexOf('.');
    if (dot == -1 || dot == clean.length - 1) return false;
    return audioFileExtensions.contains(clean.substring(dot + 1).toLowerCase());
  }

  static bool isBitmapSubtitleCodec(String? codec) {
    if (codec == null) return false;
    final c = codec.toLowerCase();
    return c.contains('pgs') ||
        c.contains('dvd_subtitle') ||
        c.contains('vobsub') ||
        c.contains('dvb_subtitle') ||
        c.contains('xsub');
  }

  PlayerStateData _state = const PlayerStateData();
  PlayerStateData get state => _state;

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  double _preBoostPlaybackRate = 1.0;
  double _preMuteVolume = 100.0;

  PlayerService({DecoderMode initialDecoder = DecoderMode.hw}) {
    _state = _state.copyWith(decoderMode: initialDecoder);
    _initPlayerInstance(initialDecoder);
  }

  void _initPlayerInstance(DecoderMode mode) {
    player = Player(
      configuration: const PlayerConfiguration(
        pitch: true,
        bufferSize: 64 * 1024 * 1024,
      ),
    );

    controller = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: mode != DecoderMode.sw,
      ),
    );

    _initListeners();
    unawaited(_configureEngineDefaults());
  }

  Future<void> _configureEngineDefaults() async {
    await _setMpvProperty('cache', 'yes');
    await _setMpvProperty('demuxer-max-bytes', '64MiB');
    await _setMpvProperty('demuxer-max-back-bytes', '32MiB');
    await _setMpvProperty('audio-pitch-correction', 'yes');
    await _setMpvProperty('volume-max', '200');
    // Keep internal text subtitles suppressed in libmpv's renderer so our
    // VelaColorNet SubtitleOverlay draws them with zero double-subtitles.
    await _setMpvProperty('sub-visibility', 'no');
    await _applyDecoderMode();
  }

  Future<void> _applyDecoderMode() async {
    final hwdecValue = switch (_state.decoderMode) {
      DecoderMode.hw => 'auto-safe',
      DecoderMode.hwPlus => 'auto-copy',
      DecoderMode.sw => 'no',
    };
    await _setMpvProperty('hwdec', hwdecValue);
  }

  void _initListeners() {
    _subscriptions.add(
      player.stream.playing.listen((playing) {
        _state = _state.copyWith(isPlaying: playing, clearError: playing);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.buffering.listen((buffering) {
        _state = _state.copyWith(isBuffering: buffering);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.completed.listen((completed) {
        _state = _state.copyWith(isCompleted: completed);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.error.listen((err) {
        if (err.trim().isNotEmpty) {
          _state = _state.copyWith(errorMessage: err);
          notifyListeners();
        }
      }),
    );

    // High-frequency position & buffer ticks go through ValueNotifiers (NO notifyListeners!)
    _subscriptions.add(
      player.stream.position.listen((pos) {
        _state = _state.copyWith(position: pos);
        positionNotifier.value = pos;
        if (_state.abRepeat.isActive &&
            _state.abRepeat.isReady &&
            pos >= _state.abRepeat.pointB!) {
          player.seek(_state.abRepeat.pointA!);
        }
      }),
    );

    _subscriptions.add(
      player.stream.duration.listen((dur) {
        _state = _state.copyWith(duration: dur);
        notifyListeners();
        if (dur > Duration.zero && _state.chapters.isEmpty) {
          unawaited(_loadChapters());
        }
      }),
    );

    _subscriptions.add(
      player.stream.buffer.listen((buf) {
        _state = _state.copyWith(buffer: buf);
        bufferNotifier.value = buf;
      }),
    );

    _subscriptions.add(
      player.stream.subtitle.listen((lines) {
        embeddedSubtitleNotifier.value = List<String>.from(lines);
      }),
    );

    _subscriptions.add(
      player.stream.width.listen((w) {
        final audioOnly = _resolveAudioOnly(w, _state.currentMediaPath);
        _state = _state.copyWith(videoWidth: w, isAudioOnly: audioOnly);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.height.listen((h) {
        _state = _state.copyWith(videoHeight: h);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.audioBitrate.listen((br) {
        _state = _state.copyWith(audioBitrate: br);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.rate.listen((rate) {
        if (!_state.isSpeedBoosted) {
          _state = _state.copyWith(playbackRate: rate);
          notifyListeners();
        }
      }),
    );

    _subscriptions.add(
      player.stream.tracks.listen((tracks) {
        _state = _state.copyWith(
          audioTracks: tracks.audio,
          internalSubtitleTracks: tracks.subtitle,
        );
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.track.listen((track) {
        final isBitmap = isBitmapSubtitleCodec(track.subtitle.codec) ||
            (track.subtitle.id.toLowerCase().endsWith('.sup') ||
                track.subtitle.id.toLowerCase().endsWith('.idx'));
        final noVideo = track.video == VideoTrack.no();
        final audioOnly = noVideo ||
            _resolveAudioOnly(_state.videoWidth, _state.currentMediaPath);

        _state = _state.copyWith(
          selectedAudioTrack: track.audio,
          selectedSubtitleTrack: track.subtitle,
          audioCodec: track.audio.codec,
          videoCodec: track.video.codec,
          isBitmapSubtitleActive: isBitmap,
          isAudioOnly: audioOnly,
        );
        // Only show libmpv's native subtitle surface for bitmap tracks (PGS/VobSub/DVB)
        unawaited(_setMpvProperty('sub-visibility', isBitmap ? 'yes' : 'no'));
        notifyListeners();
      }),
    );
  }

  bool _resolveAudioOnly(int? width, String? path) {
    if (path != null && isAudioExtension(path) && (width == null || width == 0)) {
      return true;
    }
    return false;
  }

  Future<void> openFile(String path, {String? title, Duration? startAt}) async {
    final startPos = startAt ?? Duration.zero;
    _state = _state.copyWith(
      currentMediaPath: path,
      currentMediaTitle: title ?? path.split(RegExp(r'[/\\]')).last,
      isAudioOnly: isAudioExtension(path),
      clearError: true,
      clearMediaMeta: true,
      isCompleted: false,
      position: startPos,
      duration: Duration.zero,
      buffer: Duration.zero,
      audioTracks: const [],
      internalSubtitleTracks: const [],
      chapters: const [],
      abRepeat: const AbRepeatState(),
      isBitmapSubtitleActive: false,
    );
    positionNotifier.value = startPos;
    bufferNotifier.value = Duration.zero;
    embeddedSubtitleNotifier.value = const ['', ''];
    notifyListeners();
    try {
      await player.open(
        Media(path, start: startAt),
        play: true,
      );
      await _configureEngineDefaults();
      await _applyAudioFilters();
      await _applyAudioRouting();
      await _applyPictureControls();
      if (_state.audioDelayMs != 0) {
        await _setMpvProperty(
          'audio-delay',
          (_state.audioDelayMs / 1000.0).toStringAsFixed(3),
        );
      }
      if (_state.subtitleDelayMs != 0) {
        await _setMpvProperty(
          'sub-delay',
          (_state.subtitleDelayMs / 1000.0).toStringAsFixed(3),
        );
      }
      if (_state.playbackRate != 1.0) {
        await player.setRate(_state.playbackRate);
      }
      unawaited(_loadChapters());
    } catch (e) {
      _state = _state.copyWith(errorMessage: 'تعذّر فتح الوسائط: $e');
      notifyListeners();
    }
  }

  Future<void> _loadChapters() async {
    try {
      final platform = player.platform;
      if (platform is! NativePlayer) return;
      final raw = await platform.getProperty('chapter-list');
      if (raw.trim().isEmpty || raw == '[]') return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final list = <MediaChapter>[];
      for (int i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is! Map) continue;
        final timeSec = (item['time'] as num?)?.toDouble() ?? 0.0;
        final title = (item['title'] as String?)?.trim();
        list.add(
          MediaChapter(
            title: (title != null && title.isNotEmpty)
                ? title
                : 'فصل ${i + 1}',
            start: Duration(milliseconds: (timeSec * 1000).round()),
          ),
        );
      }
      if (list.isNotEmpty) {
        _state = _state.copyWith(chapters: list);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> seekToChapter(int index) async {
    if (index < 0 || index >= _state.chapters.length) return;
    await seek(_state.chapters[index].start);
  }

  Future<void> play() async => player.play();
  Future<void> pause() async => player.pause();
  Future<void> playOrPause() async => player.playOrPause();
  Future<void> seek(Duration position) async {
    final maxDur = _state.duration;
    var target = position < Duration.zero ? Duration.zero : position;
    if (maxDur > Duration.zero && target > maxDur) {
      target = maxDur;
    }
    await player.seek(target);
  }

  Future<void> seekRelative(Duration delta) async {
    await seek(_state.position + delta);
  }

  /// Steps precisely one video frame forward (automatically pauses).
  Future<void> stepFrameForward() async {
    await _runMpvCommand(['frame-step']);
  }

  /// Steps precisely one video frame backward (automatically pauses).
  Future<void> stepFrameBackward() async {
    await _runMpvCommand(['frame-back-step']);
  }

  /// Volume control supporting 0% to 200% Audio Boost via mpv soft preamp + limiter.
  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 200.0);
    if (clamped > 0.0) _preMuteVolume = clamped;
    _state = _state.copyWith(volume: clamped, isMuted: clamped == 0.0);
    notifyListeners();

    await player.setVolume(clamped.clamp(0.0, 100.0));
    await _applyAudioFilters();
  }

  Future<void> toggleMute() async {
    if (_state.isMuted || _state.volume == 0.0) {
      await setVolume(_preMuteVolume > 0.0 ? _preMuteVolume : 100.0);
    } else {
      _preMuteVolume = _state.volume;
      _state = _state.copyWith(volume: 0.0, isMuted: true);
      notifyListeners();
      await player.setVolume(0.0);
      await _applyAudioFilters();
    }
  }

  void setZoomPan(double scale, Offset pan) {
    final nextScale = scale.clamp(0.5, 4.0);
    _state = _state.copyWith(
      zoomScale: nextScale,
      panOffset: nextScale <= 1.02 ? Offset.zero : pan,
    );
    notifyListeners();
  }

  void resetZoomPan() {
    if (_state.zoomScale == 1.0 && _state.panOffset == Offset.zero) return;
    _state = _state.copyWith(zoomScale: 1.0, panOffset: Offset.zero);
    notifyListeners();
  }

  /// Captures a raw BGRA video frame from libmpv (zero JPEG encoding overhead)
  /// resiliently handling rotated dimensions and stride padding.
  Future<RawVideoFrame?> captureRawBgraFrame() async {
    try {
      final w = _state.videoWidth;
      final h = _state.videoHeight;
      if (w == null || h == null || w <= 0 || h <= 0) return null;
      final raw = await player.screenshot(
        format: null,
        includeLibassSubtitles: false,
      );
      if (raw == null || raw.isEmpty) return null;
      if (raw.length >= w * h * 4) {
        return RawVideoFrame(bgraBytes: raw, width: w, height: h);
      }
      // Handle rare rotated buffer mismatch gracefully
      if (raw.length >= h * w * 4) {
        return RawVideoFrame(bgraBytes: raw, width: h, height: w);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> captureJpegFrame() async {
    try {
      return await player.screenshot(
        format: 'image/jpeg',
        includeLibassSubtitles: false,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> capturePngScreenshot() async {
    try {
      return await player.screenshot(
        format: 'image/png',
        includeLibassSubtitles: false,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> setPlaybackRate(double rate) async {
    final clamped = rate.clamp(0.25, 4.0);
    _preBoostPlaybackRate = clamped;
    _state = _state.copyWith(playbackRate: clamped);
    notifyListeners();
    await player.setRate(clamped);
  }

  Future<void> startSpeedBoost() async {
    if (_state.isSpeedBoosted) return;
    _preBoostPlaybackRate = _state.playbackRate;
    _state = _state.copyWith(isSpeedBoosted: true);
    notifyListeners();
    await player.setRate(2.0);
  }

  Future<void> endSpeedBoost() async {
    if (!_state.isSpeedBoosted) return;
    _state = _state.copyWith(isSpeedBoosted: false);
    notifyListeners();
    await player.setRate(_preBoostPlaybackRate);
  }

  /// Switch decoder mode (HW / HW+ / SW) dynamically via mpv `hwdec` property.
  Future<void> setDecoderMode(DecoderMode mode) async {
    if (_state.decoderMode == mode) return;
    _state = _state.copyWith(decoderMode: mode);
    notifyListeners();
    await _applyDecoderMode();
  }

  void setAspectMode(VideoAspectMode mode) {
    _state = _state.copyWith(
      aspectMode: mode,
      zoomScale: 1.0,
      panOffset: Offset.zero,
    );
    notifyListeners();
  }

  void setKidsLocked(bool locked) {
    _state = _state.copyWith(isKidsLocked: locked);
    notifyListeners();
  }

  // ─── Pro Audio Controls ───

  void setSoftLimiter(bool enabled) {
    _state = _state.copyWith(softLimiterEnabled: enabled);
    notifyListeners();
    _applyAudioFilters();
  }

  void setEqualizerPreset(EqualizerPreset preset) {
    _state = _state.copyWith(
      equalizerPreset: preset,
      equalizerGains: List<double>.from(preset.bandGainsDb),
    );
    notifyListeners();
    _applyAudioFilters();
  }

  void setBandGain(int bandIndex, double gainDb) {
    if (bandIndex < 0 || bandIndex >= 10) return;
    final newGains = List<double>.from(_state.equalizerGains);
    newGains[bandIndex] = gainDb.clamp(-12.0, 12.0);
    _state = _state.copyWith(equalizerGains: newGains);
    notifyListeners();
    _applyAudioFilters();
  }

  void toggleNightMode() {
    _state = _state.copyWith(isNightMode: !_state.isNightMode);
    notifyListeners();
    _applyAudioFilters();
  }

  void toggleVoiceClarity() {
    _state = _state.copyWith(voiceClarityEnabled: !_state.voiceClarityEnabled);
    notifyListeners();
    _applyAudioFilters();
  }

  void toggleLoudnessNorm() {
    _state = _state.copyWith(loudnessNormEnabled: !_state.loudnessNormEnabled);
    notifyListeners();
    _applyAudioFilters();
  }

  Future<void> toggleAudioPassthrough() async {
    final next = !_state.audioPassthroughEnabled;
    _state = _state.copyWith(audioPassthroughEnabled: next);
    notifyListeners();
    await _applyAudioRouting();
  }

  Future<void> setAudioChannelMode(AudioChannelMode mode) async {
    _state = _state.copyWith(audioChannelMode: mode);
    notifyListeners();
    await _applyAudioRouting();
  }

  Future<void> addExternalAudioTrack(String path) async {
    await _runMpvCommand(['audio-add', path, 'select']);
  }

  /// Adjusts audio delay relative to video directly in mpv (`audio-delay` in seconds).
  Future<void> setAudioDelay(int delayMs) async {
    final clamped = delayMs.clamp(-5000, 5000);
    _state = _state.copyWith(audioDelayMs: clamped);
    notifyListeners();
    await _setMpvProperty('audio-delay', (clamped / 1000.0).toStringAsFixed(3));
  }

  // ─── Subtitle Routing & Sync ───

  Future<void> setSubtitleDelay(int delayMs) async {
    final clamped = delayMs.clamp(-30000, 30000);
    _state = _state.copyWith(subtitleDelayMs: clamped);
    notifyListeners();
    await _setMpvProperty('sub-delay', (clamped / 1000.0).toStringAsFixed(3));
  }

  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    final lowerId = track.id.toLowerCase();
    final isBitmap = isBitmapSubtitleCodec(track.codec) ||
        lowerId.endsWith('.sup') ||
        lowerId.endsWith('.idx');
    _state = _state.copyWith(
      selectedSubtitleTrack: track,
      isBitmapSubtitleActive: isBitmap,
    );
    notifyListeners();
    await player.setSubtitleTrack(track);
    await _setMpvProperty('sub-visibility', isBitmap ? 'yes' : 'no');
  }

  /// Syncs libmpv native subtitle visibility when a bitmap (PGS/VobSub/DVB) track is active.
  Future<void> setBitmapSubtitleVisibility(bool visible) async {
    if (!_state.isBitmapSubtitleActive) return;
    await _setMpvProperty('sub-visibility', visible ? 'yes' : 'no');
  }

  Future<void> loadExternalBitmapSubtitle(String path) async {
    _state = _state.copyWith(isBitmapSubtitleActive: true);
    notifyListeners();
    await player.setSubtitleTrack(SubtitleTrack.uri(path));
    await _setMpvProperty('sub-visibility', 'yes');
  }

  Future<void> disableInternalSubtitles() async {
    _state = _state.copyWith(isBitmapSubtitleActive: false);
    embeddedSubtitleNotifier.value = const ['', ''];
    notifyListeners();
    await player.setSubtitleTrack(SubtitleTrack.no());
    await _setMpvProperty('sub-visibility', 'no');
  }

  // ─── Video Picture & Color Controls ───

  Future<void> setVideoBrightness(double value) async {
    final v = value.clamp(-100.0, 100.0);
    _state = _state.copyWith(videoBrightness: v);
    notifyListeners();
    await _setMpvProperty('brightness', v.round().toString());
  }

  Future<void> setVideoContrast(double value) async {
    final v = value.clamp(-100.0, 100.0);
    _state = _state.copyWith(videoContrast: v);
    notifyListeners();
    await _setMpvProperty('contrast', v.round().toString());
  }

  Future<void> setVideoSaturation(double value) async {
    final v = value.clamp(-100.0, 100.0);
    _state = _state.copyWith(videoSaturation: v);
    notifyListeners();
    await _setMpvProperty('saturation', v.round().toString());
  }

  Future<void> setVideoGamma(double value) async {
    final v = value.clamp(-100.0, 100.0);
    _state = _state.copyWith(videoGamma: v);
    notifyListeners();
    await _setMpvProperty('gamma', v.round().toString());
  }

  Future<void> setVideoHue(double value) async {
    final v = value.clamp(-100.0, 100.0);
    _state = _state.copyWith(videoHue: v);
    notifyListeners();
    await _setMpvProperty('hue', v.round().toString());
  }

  Future<void> toggleDeband() async {
    final next = !_state.debandEnabled;
    _state = _state.copyWith(debandEnabled: next);
    notifyListeners();
    await _setMpvProperty('deband', next ? 'yes' : 'no');
  }

  Future<void> resetVideoPictureControls() async {
    _state = _state.copyWith(
      videoBrightness: 0,
      videoContrast: 0,
      videoSaturation: 0,
      videoGamma: 0,
      videoHue: 0,
      debandEnabled: false,
    );
    notifyListeners();
    await _applyPictureControls();
  }

  Future<void> _applyPictureControls() async {
    await _setMpvProperty('brightness', _state.videoBrightness.round().toString());
    await _setMpvProperty('contrast', _state.videoContrast.round().toString());
    await _setMpvProperty('saturation', _state.videoSaturation.round().toString());
    await _setMpvProperty('gamma', _state.videoGamma.round().toString());
    await _setMpvProperty('hue', _state.videoHue.round().toString());
    await _setMpvProperty('deband', _state.debandEnabled ? 'yes' : 'no');
  }

  // ─── A-B Repeat ───

  void setAbRepeatPointA() {
    _state = _state.copyWith(
      abRepeat: _state.abRepeat.copyWith(pointA: () => _state.position),
    );
    notifyListeners();
  }

  void setAbRepeatPointB() {
    if (_state.abRepeat.pointA != null &&
        _state.position > _state.abRepeat.pointA!) {
      _state = _state.copyWith(
        abRepeat: _state.abRepeat.copyWith(
          pointB: () => _state.position,
          isActive: true,
        ),
      );
      notifyListeners();
    }
  }

  void clearAbRepeat() {
    _state = _state.copyWith(abRepeat: const AbRepeatState());
    notifyListeners();
  }

  Future<void> _applyAudioRouting() async {
    await _setMpvProperty('audio-channels', _state.audioChannelMode.mpvValue);
    await _setMpvProperty(
      'audio-spdif',
      _state.audioPassthroughEnabled ? 'ac3,eac3,dts,dts-hd,truehd' : '',
    );
  }

  /// Compiles real mpv audio filter chain (`af`) for 200% boost preamp, soft limiter,
  /// Voice Clarity, EBU R128 Loudness Norm, Night Mode DRC, and 10-band parametric EQ.
  Future<void> _applyAudioFilters() async {
    final filters = <String>[];

    // 1. Preamp boost when volume > 100%
    if (_state.volume > 100.0) {
      final gainFactor = _state.volume / 100.0;
      filters.add('volume=volume=${gainFactor.toStringAsFixed(2)}');
      if (_state.softLimiterEnabled) {
        filters.add('alimiter=limit=0.95:attack=5:release=50');
      }
    }

    // 2. Voice Clarity (speech band boost + rumble cut + light vocal compression)
    if (_state.voiceClarityEnabled) {
      filters.add(
        'highpass=f=120,equalizer=f=2800:width_type=o:width=1.5:g=5,acompressor=threshold=-20dB:ratio=3:makeup=4',
      );
    }

    // 3. EBU R128 Loudness Normalization
    if (_state.loudnessNormEnabled) {
      filters.add('loudnorm=I=-16:TP=-1.5:LRA=11');
    }

    // 4. Night Mode DRC (boost quiet dialogue, tame loud explosions)
    if (_state.isNightMode) {
      filters.add('dynaudnorm=f=150:g=15:p=0.9:m=10.0');
    }

    // 5. 10-band EQ using mpv/FFmpeg equalizer filters (only non-zero bands)
    for (int i = 0; i < 10 && i < _state.equalizerGains.length; i++) {
      final g = _state.equalizerGains[i];
      if (g.abs() >= 0.25) {
        final freq = kEqualizerFrequencies[i];
        filters.add(
          'equalizer=f=$freq:width_type=o:width=1.0:g=${g.toStringAsFixed(1)}',
        );
      }
    }

    await _setMpvProperty(
      'af',
      filters.isEmpty ? '' : 'lavfi=[${filters.join(',')}]',
    );
  }

  Future<void> _setMpvProperty(String name, String value) async {
    try {
      final platform = player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty(name, value);
      }
    } catch (e) {
      debugPrint('mpv property "$name=$value" skipped: $e');
    }
  }

  Future<void> _runMpvCommand(List<String> command) async {
    try {
      final platform = player.platform;
      if (platform is NativePlayer) {
        await platform.command(command);
      }
    } catch (e) {
      debugPrint('mpv command "$command" skipped: $e');
    }
  }

  Future<void> setAudioTrack(AudioTrack track) async {
    await player.setAudioTrack(track);
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    positionNotifier.dispose();
    bufferNotifier.dispose();
    embeddedSubtitleNotifier.dispose();
    player.dispose();
    super.dispose();
  }
}
