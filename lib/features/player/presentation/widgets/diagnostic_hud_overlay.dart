import 'package:flutter/material.dart';
import 'package:player/player.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/player/player_service.dart';

/// Honest real-time Developer Diagnostic HUD showing actual player stream telemetry.
class DiagnosticHudOverlay extends StatelessWidget {
  final PlayerService playerService;
  final int subtitleCueCount;
  final int subtitleOffsetMs;
  final String? subtitleEncoding;
  final VoidCallback onClose;

  const DiagnosticHudOverlay({
    super.key,
    required this.playerService,
    required this.subtitleCueCount,
    required this.subtitleOffsetMs,
    this.subtitleEncoding,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        playerService,
        playerService.positionNotifier,
        playerService.bufferNotifier,
      ]),
      builder: (context, _) {
        final s = playerService.state;
        final decoderText = switch (s.decoderMode) {
          DecoderMode.hw => 'Hardware (auto-safe)',
          DecoderMode.hwPlus => 'Hardware Copy (auto-copy)',
          DecoderMode.sw => 'Software (CPU)',
        };
        final bufferAheadSec =
            ((s.buffer - s.position).inMilliseconds / 1000.0).clamp(0.0, 999.0);

        return Align(
          alignment: Alignment.topLeft,
          child: Container(
            margin: const EdgeInsets.only(top: 56, left: 16),
            width: 310,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.86),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.accentNeon.withValues(alpha: 0.6),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.terminal_rounded,
                      color: AppColors.accentNeon,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'VELA REAL TELEMETRY',
                        style: TextStyle(
                          color: AppColors.accentNeon,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onClose,
                      child: const Icon(
                        Icons.close,
                        color: Colors.white70,
                        size: 17,
                      ),
                    ),
                  ],
                ),
                const Divider(color: Colors.white24, height: 14),
                _row('Engine', 'media_kit / libmpv'),
                _row('Decoder', decoderText),
                _row('Resolution', s.resolutionLabel),
                _row('Video Codec', s.videoCodec ?? '—'),
                _row('Audio Codec', s.audioCodec ?? '—'),
                _row(
                  'Audio Bitrate',
                  s.audioBitrate != null
                      ? '${(s.audioBitrate! / 1000).toStringAsFixed(0)} kbps'
                      : '—',
                ),
                _row('Volume', '${s.volume.toInt()}%'),
                _row('Rate', '${s.playbackRate.toStringAsFixed(2)}x'),
                _row('Buffer Ahead', '${bufferAheadSec.toStringAsFixed(1)} s'),
                _row('Audio Delay', '${s.audioDelayMs} ms'),
                _row('Sub Cues', '$subtitleCueCount (${subtitleEncoding ?? '—'})'),
                _row('Sub Offset', '${subtitleOffsetMs >= 0 ? '+' : ''}$subtitleOffsetMs ms'),
                _row('State', s.isBuffering ? 'BUFFERING' : (s.isPlaying ? 'PLAYING' : 'PAUSED')),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _row(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              k,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 10.5,
                fontFamily: 'monospace',
              ),
            ),
          ),
          Expanded(
            child: Text(
              v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
