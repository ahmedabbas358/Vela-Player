import 'dart:async';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:player/player.dart';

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
  final List<AudioTrack> audioTracks;
  final AudioTrack? selectedAudioTrack;
  final List<SubtitleTrack> internalSubtitleTracks;
  final SubtitleTrack? selectedSubtitleTrack;
  final DecoderMode decoderMode;
  final VideoAspectMode aspectMode;
  final double zoomScale; // 0.5 .. 4.0 (MX Player pinch-to-zoom)
  final Offset panOffset;
  final EqualizerPreset equalizerPreset;
  final List<double> equalizerGains;
  final bool isNightMode;
  final bool softLimiterEnabled;
  final int audioDelayMs;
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
    this.audioTracks = const [],
    this.selectedAudioTrack,
    this.internalSubtitleTracks = const [],
    this.selectedSubtitleTrack,
    this.decoderMode = DecoderMode.hw,
    this.aspectMode = VideoAspectMode.fit,
    this.zoomScale = 1.0,
    this.panOffset = Offset.zero,
    this.equalizerPreset = EqualizerPreset.flat,
    this.equalizerGains = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.isNightMode = false,
    this.softLimiterEnabled = true,
    this.audioDelayMs = 0,
    this.abRepeat = const AbRepeatState(),
    this.isKidsLocked = false,
  });

  bool get isAudioBoosted => volume > 100.0;

  String get resolutionLabel {
    if (videoWidth == null || videoHeight == null || videoWidth == 0) {
      return '—';
    }
    return '${videoWidth}x$videoHeight';
  }

  PlayerStateData copyWith({
    bool? isPlaying,
    bool? isBuffering,
    bool? isCompleted,
    String? errorMessage,
    bool clearError = false,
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
    List<AudioTrack>? audioTracks,
    AudioTrack? selectedAudioTrack,
    List<SubtitleTrack>? internalSubtitleTracks,
    SubtitleTrack? selectedSubtitleTrack,
    DecoderMode? decoderMode,
    VideoAspectMode? aspectMode,
    double? zoomScale,
    Offset? panOffset,
    EqualizerPreset? equalizerPreset,
    List<double>? equalizerGains,
    bool? isNightMode,
    bool? softLimiterEnabled,
    int? audioDelayMs,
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
      videoWidth: videoWidth ?? this.videoWidth,
      videoHeight: videoHeight ?? this.videoHeight,
      audioBitrate: audioBitrate ?? this.audioBitrate,
      audioCodec: audioCodec ?? this.audioCodec,
      videoCodec: videoCodec ?? this.videoCodec,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      playbackRate: playbackRate ?? this.playbackRate,
      isSpeedBoosted: isSpeedBoosted ?? this.isSpeedBoosted,
      currentMediaTitle: currentMediaTitle ?? this.currentMediaTitle,
      currentMediaPath: currentMediaPath ?? this.currentMediaPath,
      audioTracks: audioTracks ?? this.audioTracks,
      selectedAudioTrack: selectedAudioTrack ?? this.selectedAudioTrack,
      internalSubtitleTracks:
          internalSubtitleTracks ?? this.internalSubtitleTracks,
      selectedSubtitleTrack:
          selectedSubtitleTrack ?? this.selectedSubtitleTrack,
      decoderMode: decoderMode ?? this.decoderMode,
      aspectMode: aspectMode ?? this.aspectMode,
      zoomScale: zoomScale ?? this.zoomScale,
      panOffset: panOffset ?? this.panOffset,
      equalizerPreset: equalizerPreset ?? this.equalizerPreset,
      equalizerGains: equalizerGains ?? this.equalizerGains,
      isNightMode: isNightMode ?? this.isNightMode,
      softLimiterEnabled: softLimiterEnabled ?? this.softLimiterEnabled,
      audioDelayMs: audioDelayMs ?? this.audioDelayMs,
      abRepeat: abRepeat ?? this.abRepeat,
      isKidsLocked: isKidsLocked ?? this.isKidsLocked,
    );
  }
}

/// Real production player controller wrapping `media_kit` (libmpv) with real mpv audio filters,
/// real audio delay, real hwdec switching, real stream diagnostics, and clean error reporting.
class PlayerService extends ChangeNotifier {
  late Player player;
  late VideoController controller;

  PlayerStateData _state = const PlayerStateData();
  PlayerStateData get state => _state;

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  double _preBoostPlaybackRate = 1.0;

  PlayerService({DecoderMode initialDecoder = DecoderMode.hw}) {
    _state = _state.copyWith(decoderMode: initialDecoder);
    _initPlayerInstance(initialDecoder);
  }

  void _initPlayerInstance(DecoderMode mode) {
    player = Player(
      configuration: const PlayerConfiguration(
        pitch: true,
        bufferSize: 32 * 1024 * 1024,
      ),
    );

    controller = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: mode != DecoderMode.sw,
      ),
    );

    _initListeners();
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

    _subscriptions.add(
      player.stream.position.listen((pos) {
        _state = _state.copyWith(position: pos);
        if (_state.abRepeat.isActive &&
            _state.abRepeat.isReady &&
            pos >= _state.abRepeat.pointB!) {
          player.seek(_state.abRepeat.pointA!);
        }
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.duration.listen((dur) {
        _state = _state.copyWith(duration: dur);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.buffer.listen((buf) {
        _state = _state.copyWith(buffer: buf);
        notifyListeners();
      }),
    );

    _subscriptions.add(
      player.stream.width.listen((w) {
        _state = _state.copyWith(videoWidth: w);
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
        _state = _state.copyWith(
          selectedAudioTrack: track.audio,
          selectedSubtitleTrack: track.subtitle,
          audioCodec: track.audio.codec,
          videoCodec: track.video.codec,
        );
        notifyListeners();
      }),
    );
  }

  Future<void> openFile(String path, {String? title, Duration? startAt}) async {
    _state = _state.copyWith(
      currentMediaPath: path,
      currentMediaTitle: title ?? path.split(RegExp(r'[/\\]')).last,
      clearError: true,
      isCompleted: false,
    );
    notifyListeners();
    try {
      await player.open(
        Media(path, start: startAt),
        play: true,
      );
      await _applyAudioFilters();
    } catch (e) {
      _state = _state.copyWith(errorMessage: 'تعذّر فتح الوسائط: $e');
      notifyListeners();
    }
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

  double _preMuteVolume = 100.0;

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
  /// for real-time speaking-character hair/eye ML analysis.
  Future<RawVideoFrame?> captureRawBgraFrame() async {
    try {
      final w = _state.videoWidth;
      final h = _state.videoHeight;
      if (w == null || h == null || w <= 0 || h <= 0) return null;
      final raw = await player.screenshot(
        format: null,
        includeLibassSubtitles: false,
      );
      if (raw == null || raw.length < w * h * 4) return null;
      return RawVideoFrame(bgraBytes: raw, width: w, height: h);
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

    final hwdecValue = switch (mode) {
      DecoderMode.hw => 'auto-safe',
      DecoderMode.hwPlus => 'auto-copy',
      DecoderMode.sw => 'no',
    };
    await _setMpvProperty('hwdec', hwdecValue);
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

  void setSoftLimiter(bool enabled) {
    _state = _state.copyWith(softLimiterEnabled: enabled);
    notifyListeners();
    _applyAudioFilters();
  }

  void setEqualizerPreset(EqualizerPreset preset) {
    _state = _state.copyWith(
      equalizerPreset: preset,
      equalizerGains: List.from(preset.bandGainsDb),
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

  /// Adjusts audio delay relative to video directly in mpv (`audio-delay` in seconds).
  Future<void> setAudioDelay(int delayMs) async {
    final clamped = delayMs.clamp(-5000, 5000);
    _state = _state.copyWith(audioDelayMs: clamped);
    notifyListeners();
    await _setMpvProperty('audio-delay', (clamped / 1000.0).toStringAsFixed(3));
  }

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

  /// Compiles real mpv audio filter chain (`af`) for 200% boost preamp, soft limiter,
  /// Night Mode dynamic range normalization, and 10-band parametric EQ.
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

    // 2. Night Mode DRC (boost quiet dialogue, tame loud explosions)
    if (_state.isNightMode) {
      filters.add('dynaudnorm=f=150:g=15:p=0.9:m=10.0');
    }

    // 3. 10-band EQ using mpv/FFmpeg equalizer filters (only non-zero bands)
    for (int i = 0; i < 10 && i < _state.equalizerGains.length; i++) {
      final g = _state.equalizerGains[i];
      if (g.abs() >= 0.25) {
        final freq = kEqualizerFrequencies[i];
        filters.add(
          'equalizer=f=$freq:width_type=o:width=1.0:g=${g.toStringAsFixed(1)}',
        );
      }
    }

    await _setMpvProperty('af', filters.join(','));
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

  Future<void> setAudioTrack(AudioTrack track) async {
    await player.setAudioTrack(track);
  }

  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    await player.setSubtitleTrack(track);
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    player.dispose();
    super.dispose();
  }
}
