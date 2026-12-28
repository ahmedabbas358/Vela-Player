import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:ai/ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../core/ai/realtime_coloring_provider.dart';
import '../../../core/characters/character_repository.dart';
import '../../../core/preferences/settings_provider.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import 'widgets/subtitle_font_helper.dart';

/// Flagship Real-Time AI Character-Adaptive Subtitle Overlay:
/// - Automatically colors subtitles in real time based on the speaking character's
///   exact hair/eye pigment via trained VelaColorNet (zero manual image upload!)
/// - Respects user-locked CharacterProfile overrides first
/// - Passes REAL live video scene background color to ReadabilityGuard (WCAG AA/AAA)
/// - Silky 140ms animated color transitions without jarring flicker
/// - MX Player Subtitle Gestures: vertical drag, horizontal swipe cue-jump, pinch resize!
class SubtitleOverlay extends ConsumerStatefulWidget {
  final bool enableDrag;
  final bool hudVisible;
  final void Function(int cueStep)? onSeekSubtitleDelta;

  const SubtitleOverlay({
    super.key,
    this.enableDrag = true,
    this.hudVisible = false,
    this.onSeekSubtitleDelta,
  });

  @override
  ConsumerState<SubtitleOverlay> createState() => _SubtitleOverlayState();
}

class _SubtitleOverlayState extends ConsumerState<SubtitleOverlay> {
  double? _pinchStartFontSize;
  double? _sizeToastValue;
  double _dragAccumDx = 0.0;
  double _dragAccumDy = 0.0;
  Timer? _sizeToastTimer;

  @override
  void dispose() {
    _sizeToastTimer?.cancel();
    super.dispose();
  }

  void _flashSizeToast(double size) {
    _sizeToastTimer?.cancel();
    setState(() => _sizeToastValue = size);
    _sizeToastTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _sizeToastValue = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final subState = ref.watch(subtitleWorkspaceProvider);
    final characters = ref.watch(characterRepositoryProvider);
    final settings = ref.watch(appSettingsProvider);
    final rtState = ref.watch(realtimeColoringProvider);
    final cue = subState.activeCue;
    final style = subState.style;

    if (!subState.isVisible || cue == null || cue.text.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    // 1. Match explicit / user-locked CharacterProfile first
    CharacterProfile? matchedChar;
    if (style.enableSpeakerAutoColor && cue.speakerName != null) {
      final candidate = ref
          .read(characterRepositoryProvider.notifier)
          .findBySpeaker(cue.speakerName, mediaKey: subState.fileName);
      if (candidate != null &&
          (candidate.isLocked ||
              candidate.confidence >= settings.aiConfidenceThreshold)) {
        matchedChar = candidate;
      }
      if (characters.isEmpty) matchedChar = null;
    }

    // Also respect a user-locked auto-discovered visual character ID
    if (matchedChar == null &&
        rtState.matchedCharacterId != null &&
        rtState.config.enabled) {
      for (final c in characters) {
        if (c.characterId == rtState.matchedCharacterId && c.isLocked) {
          matchedChar = c;
          break;
        }
      }
    }

    // 2. Apply Real-Time ML prediction automatically when no locked manual profile overrides it
    final useLiveMl = rtState.config.enabled &&
        rtState.hasLivePrediction &&
        rtState.confidence >= rtState.config.minConfidence &&
        !(matchedChar?.isLocked ?? false) &&
        !cue.isSfxOrMusic;

    final secondaryText = _resolveSecondaryText(
      primaryCue: cue,
      secondaryCue: subState.activeSecondaryCue,
      style: style,
    );

    final liveSceneBg = useLiveMl || rtState.hasLivePrediction
        ? Color(rtState.liveSceneBgArgb)
        : const Color(0xFF141821);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        final scale = style.adaptiveScreenScale
            ? (math.min(w, h * 1.4) / 420.0).clamp(0.82, 1.45)
            : 1.0;

        final isTopAligned = cue.alignment != null && cue.alignment! >= 7;
        double yRatio = style.customDragYRatio ??
            (isTopAligned ? 0.14 : style.verticalPosition);
        if (style.safeAreaHudDodge && widget.hudVisible && !isTopAligned) {
          yRatio = math.min(yRatio, 0.70);
        }
        final xRatio = style.customDragXRatio ?? 0.5;

        final alignment = Alignment(
          ((xRatio * 2.0) - 1.0).clamp(-0.85, 0.85),
          ((yRatio * 2.0) - 1.0).clamp(-0.92, 0.94),
        );

        final targetPrimaryColor =
            useLiveMl ? Color(rtState.livePrimaryArgb) : null;
        final targetOutlineColor =
            useLiveMl && rtState.config.coloredOutlineEnabled
                ? Color(rtState.liveOutlineArgb)
                : null;
        final targetGlowColor =
            useLiveMl ? Color(rtState.liveGlowArgb) : null;

        final visual = TweenAnimationBuilder<Color?>(
          duration: const Duration(milliseconds: 140),
          tween: ColorTween(
            begin: targetPrimaryColor ?? Color(style.textColorArgb),
            end: targetPrimaryColor ?? Color(style.textColorArgb),
          ),
          builder: (context, animatedPrimary, _) {
            return SubtitleCueVisual(
              primaryText: cue.text,
              rawFormatting:
                  style.preserveAssInlineStyles ? cue.rawFormatting : null,
              secondaryText: secondaryText,
              speakerName: matchedChar?.name ??
                  (useLiveMl ? (cue.speakerName ?? rtState.matchedCharacterName) : cue.speakerName),
              characterProfile: matchedChar,
              explicitColorHex: cue.characterColorHex ?? cue.styleColorHex,
              liveMlPrimaryColor: useLiveMl ? (animatedPrimary ?? targetPrimaryColor) : null,
              liveMlOutlineColor: targetOutlineColor,
              liveMlGlowColor: targetGlowColor,
              liveMlOutlineWidth: useLiveMl ? rtState.liveOutlineWidth : null,
              liveMlGradientEndColor:
                  useLiveMl && rtState.liveSecondaryGradientArgb != null
                      ? Color(rtState.liveSecondaryGradientArgb!)
                      : null,
              liveHairColor: useLiveMl
                  ? Color(rtState.liveHairArgb)
                  : _parseOptionalHex(matchedChar?.hairColorHex),
              liveEyeColor: useLiveMl
                  ? Color(rtState.liveEyeArgb)
                  : _parseOptionalHex(matchedChar?.eyeColorHex),
              isSfxOrMusic: cue.isSfxOrMusic,
              style: style,
              scaleFactor: scale,
              maxWidth: w * style.maxWidthRatio,
              estimatedSceneBg: liveSceneBg,
            );
          },
        );

        final animStyle = matchedChar?.animationStyle ??
            (style.smoothFadeTransition
                ? CharacterAnimationStyle.fade
                : CharacterAnimationStyle.none);

        final Widget animated = animStyle == CharacterAnimationStyle.none
            ? visual
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 170),
                transitionBuilder: (child, animation) {
                  switch (animStyle) {
                    case CharacterAnimationStyle.pop:
                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.94, end: 1.0)
                              .animate(animation),
                          child: child,
                        ),
                      );
                    case CharacterAnimationStyle.slide:
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.12),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    case CharacterAnimationStyle.fade:
                    case CharacterAnimationStyle.none:
                      return FadeTransition(opacity: animation, child: child);
                  }
                },
                child: KeyedSubtree(
                  key: ValueKey('${cue.id}_${cue.text}_${matchedChar?.characterId ?? ''}'),
                  child: visual,
                ),
              );

        return Stack(
          fit: StackFit.expand,
          children: [
            AnimatedAlign(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: alignment,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: RepaintBoundary(
                  child: widget.enableDrag
                      ? GestureDetector(
                          behavior: HitTestBehavior.translucent,
                        onScaleStart: (_) {
                          _pinchStartFontSize = style.fontSize;
                          _dragAccumDx = 0.0;
                          _dragAccumDy = 0.0;
                        },
                        onScaleUpdate: (details) {
                          if (details.pointerCount >= 2 &&
                              settings.subtitleGesturesEnabled &&
                              _pinchStartFontSize != null) {
                            final nextSize =
                                (_pinchStartFontSize! * details.scale)
                                    .clamp(12.0, 52.0);
                            ref
                                .read(subtitleWorkspaceProvider.notifier)
                                .updateStyle(style.copyWith(fontSize: nextSize));
                            _flashSizeToast(nextSize);
                          } else if (details.pointerCount == 1) {
                            _dragAccumDx += details.focalPointDelta.dx;
                            _dragAccumDy += details.focalPointDelta.dy;
                            if (_dragAccumDy.abs() >= _dragAccumDx.abs() * 0.8 ||
                                !settings.subtitleGesturesEnabled ||
                                widget.onSeekSubtitleDelta == null) {
                              final nextX =
                                  (xRatio + (details.focalPointDelta.dx / w))
                                      .clamp(0.1, 0.9);
                              final nextY =
                                  (yRatio + (details.focalPointDelta.dy / h))
                                      .clamp(0.08, 0.94);
                              ref
                                  .read(subtitleWorkspaceProvider.notifier)
                                  .updateStyle(
                                    style.copyWith(
                                      customDragXRatio: nextX,
                                      customDragYRatio: nextY,
                                    ),
                                  );
                            }
                          }
                        },
                        onScaleEnd: (details) {
                          if (settings.subtitleGesturesEnabled &&
                              widget.onSeekSubtitleDelta != null &&
                              _dragAccumDx.abs() > 42 &&
                              _dragAccumDx.abs() > _dragAccumDy.abs() * 1.4) {
                            // Classic MX Player horizontal swipe on subtitle -> next/prev cue
                            final step = _dragAccumDx < 0 ? 1 : -1;
                            widget.onSeekSubtitleDelta!(step);
                          }
                          _pinchStartFontSize = null;
                          _dragAccumDx = 0.0;
                          _dragAccumDy = 0.0;
                        },
                        onDoubleTap: () {
                          ref
                              .read(subtitleWorkspaceProvider.notifier)
                              .resetDragPosition();
                        },
                        child: animated,
                      )
                    : IgnorePointer(child: animated),
                ),
              ),
            ),
            if (_sizeToastValue != null)
              IgnorePointer(
                child: Align(
                  alignment: Alignment.center,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      'حجم الخط: ${_sizeToastValue!.round()}pt',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  String? _resolveSecondaryText({
    required UnifiedSubtitleCue primaryCue,
    required UnifiedSubtitleCue? secondaryCue,
    required SubtitleStyleConfig style,
  }) {
    if (!style.showDualSubtitles) return null;
    if (secondaryCue != null && secondaryCue.text.trim().isNotEmpty) {
      return secondaryCue.text;
    }
    if (primaryCue.originalText != null &&
        primaryCue.originalText!.trim().isNotEmpty &&
        primaryCue.originalText!.trim() != primaryCue.text.trim()) {
      return primaryCue.originalText;
    }
    return null;
  }

  Color? _parseOptionalHex(String? hex) {
    if (hex == null || hex.trim().isEmpty) return null;
    final parsed = RichTextParser.parseCssColor(hex);
    return parsed != null ? Color(parsed) : null;
  }
}

/// Reusable pixel-accurate subtitle cue renderer shared by VideoPlayerScreen & Styling Studio Preview.
class SubtitleCueVisual extends StatelessWidget {
  final String primaryText;
  final String? rawFormatting;
  final String? secondaryText;
  final String? speakerName;
  final CharacterProfile? characterProfile;
  final String? explicitColorHex;
  final Color? liveMlPrimaryColor;
  final Color? liveMlOutlineColor;
  final Color? liveMlGlowColor;
  final double? liveMlOutlineWidth;
  final Color? liveMlGradientEndColor;
  final Color? liveHairColor;
  final Color? liveEyeColor;
  final bool isSfxOrMusic;
  final SubtitleStyleConfig style;
  final double scaleFactor;
  final double maxWidth;
  final Color estimatedSceneBg;

  const SubtitleCueVisual({
    super.key,
    required this.primaryText,
    this.rawFormatting,
    this.secondaryText,
    this.speakerName,
    this.characterProfile,
    this.explicitColorHex,
    this.liveMlPrimaryColor,
    this.liveMlOutlineColor,
    this.liveMlGlowColor,
    this.liveMlOutlineWidth,
    this.liveMlGradientEndColor,
    this.liveHairColor,
    this.liveEyeColor,
    this.isSfxOrMusic = false,
    required this.style,
    this.scaleFactor = 1.0,
    this.maxWidth = 520,
    this.estimatedSceneBg = const Color(0xFF141821),
  });

  @override
  Widget build(BuildContext context) {
    final preparedText = style.autoLineBalance
        ? BidiAndLineBalancer.balanceLines(
            primaryText,
            maxCharsPerLine: style.maxCharsPerLine,
          )
        : primaryText;

    // 1. Resolve character-specific opacity, font, outline & color overrides
    final effectiveOpacity =
        characterProfile?.textOpacity ?? style.textOpacity;
    final effectiveFontFamily =
        characterProfile?.fontFamily ?? style.fontFamily;
    final effectiveFontWeight =
        characterProfile?.fontWeight ?? style.fontWeight;
    final effectiveItalic = characterProfile?.isItalic ?? style.isItalic;

    Color baseColor =
        Color(style.textColorArgb).withValues(alpha: effectiveOpacity);
    if (style.dimSfxCues && isSfxOrMusic) {
      baseColor = Color(style.sfxColorArgb).withValues(alpha: 0.90);
    } else if (characterProfile != null &&
        characterProfile!.isLocked &&
        style.enableSpeakerAutoColor) {
      final parsedChar = RichTextParser.parseCssColor(
        characterProfile!.assignedSubtitleColorHex,
      );
      if (parsedChar != null) {
        baseColor = Color(parsedChar).withValues(alpha: effectiveOpacity);
      }
    } else if (liveMlPrimaryColor != null) {
      baseColor = liveMlPrimaryColor!.withValues(alpha: effectiveOpacity);
    } else if (characterProfile != null && style.enableSpeakerAutoColor) {
      final parsedChar = RichTextParser.parseCssColor(
        characterProfile!.assignedSubtitleColorHex,
      );
      if (parsedChar != null) {
        baseColor = Color(parsedChar).withValues(alpha: effectiveOpacity);
      }
    } else if (speakerName != null &&
        speakerName!.isNotEmpty &&
        style.enableSpeakerAutoColor &&
        style.speakerColors.containsKey(speakerName!.trim())) {
      baseColor = Color(style.speakerColors[speakerName!.trim()]!)
          .withValues(alpha: effectiveOpacity);
    } else if (explicitColorHex != null && style.preserveAssInlineStyles) {
      final parsed = RichTextParser.parseCssColor(explicitColorHex!);
      if (parsed != null) {
        baseColor = Color(parsed).withValues(alpha: effectiveOpacity);
      }
    }

    // 2. Smart Readability Guard (WCAG contrast protection against REAL live scene bg!)
    final guardSpec = style.enableReadabilityGuard
        ? ReadabilityGuard.enforceReadability(
            candidateColorArgb: baseColor.toARGB32(),
            estimatedBackgroundArgb: estimatedSceneBg.toARGB32(),
            targetRatio: style.targetContrastRatio,
          )
        : null;

    final customOutline = characterProfile?.outlineColorHex != null
        ? RichTextParser.parseCssColor(characterProfile!.outlineColorHex!)
        : null;
    final effectiveOutlineColor = liveMlOutlineColor != null
        ? liveMlOutlineColor!.withValues(alpha: style.outlineOpacity)
        : (style.enableReadabilityGuard &&
                guardSpec != null &&
                guardSpec.needsAdaptiveScrim
            ? Color(guardSpec.outlineColorArgb)
            : Color(customOutline ?? style.outlineColorArgb)
                .withValues(alpha: style.outlineOpacity));

    final baseOutlineW =
        liveMlOutlineWidth ?? characterProfile?.outlineWidth ?? style.outlineWidth;
    final effectiveOutlineWidth = style.enableReadabilityGuard &&
            guardSpec != null &&
            guardSpec.needsAdaptiveScrim
        ? math.max(baseOutlineW, guardSpec.outlineWidth)
        : baseOutlineW;

    final effectiveBgMode = (style.backgroundMode == SubtitleBackgroundMode.none &&
            style.autoAdaptiveScrim &&
            guardSpec != null &&
            guardSpec.needsAdaptiveScrim)
        ? SubtitleBackgroundMode.box
        : style.backgroundMode;

    final charBg = characterProfile?.backgroundColorHex != null
        ? RichTextParser.parseCssColor(characterProfile!.backgroundColorHex!)
        : null;
    final effectiveBgColor = (style.backgroundMode == SubtitleBackgroundMode.none &&
            guardSpec != null &&
            guardSpec.needsAdaptiveScrim)
        ? Color(guardSpec.recommendedScrimArgb)
        : Color(charBg ?? style.backgroundColorArgb).withValues(
            alpha: characterProfile?.backgroundOpacity ?? style.backgroundOpacity,
          );

    final effectiveFontSize = style.fontSize *
        (characterProfile?.fontSizeScale ?? 1.0) *
        scaleFactor *
        (style.dimSfxCues && isSfxOrMusic ? style.sfxScale : 1.0);

    final isRtl = style.autoBidiDirection
        ? BidiAndLineBalancer.isRtlDominant(preparedText)
        : true;

    final textAlign = switch (style.textAlign) {
      SubtitleTextAlignMode.center => TextAlign.center,
      SubtitleTextAlignMode.start => TextAlign.start,
      SubtitleTextAlignMode.end => TextAlign.end,
    };

    final displayRaw = (rawFormatting != null && rawFormatting!.isNotEmpty)
        ? rawFormatting!
        : preparedText;

    // Optional heterochromia dual-accent gradient when a character has two distinct eye colors!
    final heteroSecondary = liveMlGradientEndColor ??
        (characterProfile?.hasHeterochromia == true &&
                characterProfile?.colorStrategy == CharacterColorStrategy.eye
            ? Color(RichTextParser.parseCssColor(
                    characterProfile!.secondaryEyeColorHex!) ??
                baseColor.toARGB32())
            : null);

    final glowColor = liveMlGlowColor ?? Color(style.glowColorArgb);

    final badge = _buildSpeakerBadge(
      baseColor: baseColor,
      outlineColor: effectiveOutlineColor,
      effectiveFontFamily: effectiveFontFamily,
      effectiveFontSize: effectiveFontSize,
    );

    final primaryRich = Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: _buildRichLine(
        rawText: displayRaw,
        fontFamily: effectiveFontFamily,
        fontWeight: effectiveFontWeight,
        isItalic: effectiveItalic,
        fontSize: effectiveFontSize,
        fillColor: baseColor,
        outlineColor: effectiveOutlineColor,
        outlineWidth: effectiveOutlineWidth * scaleFactor,
        glowColor: glowColor,
        textAlign: textAlign,
        gradientEndColor: heteroSecondary ??
            (style.enableGradientText && !isSfxOrMusic
                ? Color(style.gradientEndColorArgb)
                : null),
      ),
    );

    final Widget primaryRow = (badge != null &&
            style.speakerBadgePlacement == SubtitleBadgePlacement.inlineStart)
        ? Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              badge,
              const SizedBox(width: 6),
              Flexible(child: primaryRich),
            ],
          )
        : primaryRich;

    final contentColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: switch (style.textAlign) {
        SubtitleTextAlignMode.center => CrossAxisAlignment.center,
        SubtitleTextAlignMode.start => CrossAxisAlignment.start,
        SubtitleTextAlignMode.end => CrossAxisAlignment.end,
      },
      children: [
        if (badge != null &&
            style.speakerBadgePlacement == SubtitleBadgePlacement.above)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: badge,
          ),

        primaryRow,

        if (secondaryText != null && secondaryText!.trim().isNotEmpty) ...[
          SizedBox(height: style.dualSpacing * scaleFactor),
          Directionality(
            textDirection: BidiAndLineBalancer.isRtlDominant(secondaryText!)
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: _buildRichLine(
              rawText: secondaryText!.trim(),
              fontFamily: effectiveFontFamily,
              fontWeight: effectiveFontWeight,
              isItalic: false,
              fontSize: effectiveFontSize * style.secondaryScale,
              fillColor: Color(style.secondaryTextColorArgb),
              outlineColor: effectiveOutlineColor,
              outlineWidth:
                  math.max(1.2, effectiveOutlineWidth * 0.72) * scaleFactor,
              glowColor: glowColor,
              textAlign: textAlign,
              gradientEndColor: null,
            ),
          ),
        ],
      ],
    );

    final constrained = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: contentColumn,
    );

    return _wrapBackground(constrained, effectiveBgMode, effectiveBgColor);
  }

  Widget? _buildSpeakerBadge({
    required Color baseColor,
    required Color outlineColor,
    required String effectiveFontFamily,
    required double effectiveFontSize,
  }) {
    if (!style.showSpeakerBadge ||
        style.speakerBadgePlacement == SubtitleBadgePlacement.hidden ||
        isSfxOrMusic) {
      return null;
    }

    final cleanName = speakerName?.trim() ?? '';
    final hasName = cleanName.isNotEmpty;
    final hasLiveIcon = liveMlPrimaryColor != null &&
        style.speakerBadgeIconStyle != SubtitleBadgeIconStyle.none;
    if (!hasName && !hasLiveIcon) return null;

    final badgeScale = style.speakerBadgeScale.clamp(0.6, 1.6);
    final iconSize = (12.0 * badgeScale * scaleFactor).clamp(8.0, 26.0);
    final labelSize = (effectiveFontSize * 0.54 * badgeScale).clamp(9.0, 22.0);
    final opacity = style.speakerBadgeOpacity.clamp(0.2, 1.0);

    Widget? iconWidget;
    switch (style.speakerBadgeIconStyle) {
      case SubtitleBadgeIconStyle.none:
        if (!hasName) return null;
        iconWidget = null;
        break;
      case SubtitleBadgeIconStyle.colorDot:
        iconWidget = Container(
          width: iconSize * 0.85,
          height: iconSize * 0.85,
          decoration: BoxDecoration(
            color: baseColor,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: baseColor.withValues(alpha: 0.55),
                blurRadius: 4,
              ),
            ],
            border: Border.all(color: Colors.white54, width: 0.7),
          ),
        );
        break;
      case SubtitleBadgeIconStyle.hairEyeDual:
        final hairDot = liveHairColor ?? baseColor;
        final eyeDot = liveEyeColor ?? outlineColor;
        final dot = iconSize * 0.82;
        iconWidget = SizedBox(
          width: dot * 1.55,
          height: dot,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: hairDot,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white70, width: 0.7),
                  ),
                ),
              ),
              Positioned(
                left: dot * 0.55,
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: eyeDot,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white70, width: 0.7),
                  ),
                ),
              ),
            ],
          ),
        );
        break;
      case SubtitleBadgeIconStyle.person:
        iconWidget = Icon(Icons.person_rounded, size: iconSize, color: baseColor);
        break;
      case SubtitleBadgeIconStyle.sparkle:
        iconWidget = Icon(
          Icons.auto_awesome_rounded,
          size: iconSize,
          color: baseColor,
        );
        break;
      case SubtitleBadgeIconStyle.mic:
        iconWidget = Icon(
          Icons.record_voice_over_rounded,
          size: iconSize,
          color: baseColor,
        );
        break;
      case SubtitleBadgeIconStyle.avatarLetter:
        iconWidget = hasName
            ? Container(
                width: iconSize * 1.25,
                height: iconSize * 1.25,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: baseColor,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  cleanName.characters.first,
                  style: TextStyle(
                    fontSize: (iconSize * 0.72).clamp(7.0, 16.0),
                    fontWeight: FontWeight.w800,
                    color: Color(
                      ReadabilityGuard.bestForegroundFor(baseColor.toARGB32()),
                    ),
                    height: 1.0,
                  ),
                ),
              )
            : Icon(
                Icons.face_retouching_natural_rounded,
                size: iconSize,
                color: baseColor,
              );
        break;
    }

    return Opacity(
      opacity: opacity,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: (hasName ? 8.0 : 6.0) * badgeScale,
          vertical: (hasName ? 2.2 : 3.0) * badgeScale,
        ),
        decoration: BoxDecoration(
          color: baseColor.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: baseColor.withValues(alpha: 0.65),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ?iconWidget,
            if (iconWidget != null && hasName)
              SizedBox(width: 4.5 * badgeScale),
            if (hasName)
              Text(
                cleanName,
                style: SubtitleFontHelper.resolve(
                  effectiveFontFamily,
                  baseStyle: TextStyle(
                    fontSize: labelSize,
                    fontWeight: FontWeight.w700,
                    color: baseColor,
                    height: 1.1,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRichLine({
    required String rawText,
    required String fontFamily,
    required int fontWeight,
    required bool isItalic,
    required double fontSize,
    required Color fillColor,
    required Color outlineColor,
    required double outlineWidth,
    required Color glowColor,
    required TextAlign textAlign,
    required Color? gradientEndColor,
  }) {
    final normalizedText = style.uppercaseLatin &&
            !BidiAndLineBalancer.isRtlDominant(rawText)
        ? rawText.toUpperCase()
        : rawText;

    final parsedSpans = RichTextParser.parse(normalizedText);
    final baseFont = SubtitleFontHelper.resolve(
      fontFamily,
      baseStyle: TextStyle(
        fontSize: fontSize,
        fontWeight: SubtitleFontHelper.weightFromInt(fontWeight),
        fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
        letterSpacing: style.letterSpacing,
        height: style.lineHeight,
      ),
    );

    InlineSpan buildSpans({required bool isStrokeLayer}) {
      final children = <TextSpan>[];
      for (final sp in parsedSpans) {
        final spanBaseStyle = baseFont.copyWith(
          fontWeight: sp.isBold
              ? FontWeight.w800
              : SubtitleFontHelper.weightFromInt(fontWeight),
          fontStyle: (sp.isItalic || isItalic)
              ? FontStyle.italic
              : FontStyle.normal,
          decoration:
              sp.isUnderline ? TextDecoration.underline : TextDecoration.none,
        );

        final effectiveColor =
            sp.colorArgb != null && style.preserveAssInlineStyles
                ? Color(sp.colorArgb!)
                : fillColor;

        if (!isStrokeLayer &&
            style.enableKeywordHighlight &&
            style.highlightKeywords.isNotEmpty) {
          children.addAll(
            _splitWithKeywords(
              sp.text,
              spanBaseStyle,
              effectiveColor,
              Color(style.keywordHighlightColorArgb),
            ),
          );
        } else {
          children.add(
            TextSpan(
              text: sp.text,
              style: isStrokeLayer
                  ? spanBaseStyle.copyWith(
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = outlineWidth * 1.8
                        ..strokeCap = StrokeCap.round
                        ..strokeJoin = StrokeJoin.round
                        ..color = outlineColor,
                    )
                  : spanBaseStyle.copyWith(
                      color:
                          gradientEndColor != null ? Colors.white : effectiveColor,
                      shadows: style.glowRadius > 0
                          ? [
                              Shadow(
                                color: glowColor.withValues(alpha: 0.85),
                                blurRadius: style.glowRadius,
                                offset: Offset(
                                  style.shadowOffsetX,
                                  style.shadowOffsetY,
                                ),
                              ),
                            ]
                          : null,
                    ),
            ),
          );
        }
      }
      return TextSpan(children: children);
    }

    Widget fillWidget = Text.rich(
      buildSpans(isStrokeLayer: false),
      textAlign: textAlign,
    );

    if (gradientEndColor != null) {
      final rad = style.gradientAngleDeg * math.pi / 180.0;
      final dx = math.cos(rad);
      final dy = math.sin(rad);
      fillWidget = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment(-dx, -dy),
          end: Alignment(dx, dy),
          colors: [fillColor, gradientEndColor],
        ).createShader(bounds),
        child: fillWidget,
      );
    }

    if (outlineWidth <= 0.1) return fillWidget;

    return Stack(
      alignment: Alignment.center,
      children: [
        Text.rich(
          buildSpans(isStrokeLayer: true),
          textAlign: textAlign,
        ),
        fillWidget,
      ],
    );
  }

  List<TextSpan> _splitWithKeywords(
    String text,
    TextStyle baseStyle,
    Color normalColor,
    Color highlightColor,
  ) {
    final activeKeywords = style.highlightKeywords
        .where((k) => k.trim().isNotEmpty)
        .map((k) => RegExp.escape(k.trim()))
        .toList();
    if (activeKeywords.isEmpty) {
      return [
        TextSpan(text: text, style: baseStyle.copyWith(color: normalColor)),
      ];
    }

    final pattern = RegExp('(${activeKeywords.join('|')})', caseSensitive: false);
    final spans = <TextSpan>[];
    int cursor = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, m.start),
            style: baseStyle.copyWith(color: normalColor),
          ),
        );
      }
      spans.add(
        TextSpan(
          text: m.group(0),
          style: baseStyle.copyWith(
            color: highlightColor,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
      cursor = m.end;
    }
    if (cursor < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(cursor),
          style: baseStyle.copyWith(color: normalColor),
        ),
      );
    }
    return spans;
  }

  Widget _wrapBackground(
    Widget child,
    SubtitleBackgroundMode mode,
    Color bgColor,
  ) {
    if (mode == SubtitleBackgroundMode.none) return child;

    final padding = EdgeInsets.symmetric(
      horizontal: style.boxPaddingHorizontal * scaleFactor,
      vertical: style.boxPaddingVertical * scaleFactor,
    );

    final radius = switch (mode) {
      SubtitleBackgroundMode.pill => BorderRadius.circular(999),
      SubtitleBackgroundMode.cinemaBar => BorderRadius.circular(4),
      _ => BorderRadius.circular(style.borderRadius),
    };

    if (mode == SubtitleBackgroundMode.glassBlur) {
      return ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: style.glassBlurSigma,
            sigmaY: style.glassBlurSigma,
          ),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: radius,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 0.8,
              ),
            ),
            child: child,
          ),
        ),
      );
    }

    return Container(
      width: mode == SubtitleBackgroundMode.cinemaBar ? double.infinity : null,
      padding: padding,
      decoration: BoxDecoration(color: bgColor, borderRadius: radius),
      child: child,
    );
  }
}
