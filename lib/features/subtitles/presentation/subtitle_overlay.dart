import 'dart:math' as math;
import 'dart:ui';

import 'package:ai/ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../../../core/characters/character_repository.dart';
import '../../../core/preferences/settings_provider.dart';
import '../../../core/subtitles/subtitle_providers.dart';
import 'widgets/subtitle_font_helper.dart';

/// Flagship Character-Adaptive Subtitle Overlay:
/// - Resolves matching `CharacterProfile` (eye color, hair color, eye+hair blend, custom color,
///   per-character font family, size scale, weight, italic, outline, background & animation!)
/// - Respects AI confidence threshold before applying an automatic character identity
/// - Normalized drag positioning that persists & never jumps on resize
/// - Per-line auto-BiDi RTL/LTR detection & balanced wrapping
/// - Rich inline tags (`<i>`, `<b>`, `<u>`, `<font color>`, ASS override tags)
/// - Dual subtitles (secondary track OR `originalText` from translation)
/// - Gradient text, crisp multi-layer outline, glow/shadow, 5 background modes incl. Glass Blur
/// - Smart Readability Guard (WCAG AA/AAA adaptive contrast & scrim)
/// - Adaptive screen scaling & safe-area HUD dodging
class SubtitleOverlay extends ConsumerWidget {
  final bool enableDrag;
  final bool hudVisible;

  const SubtitleOverlay({
    super.key,
    this.enableDrag = true,
    this.hudVisible = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subState = ref.watch(subtitleWorkspaceProvider);
    final characters = ref.watch(characterRepositoryProvider);
    final settings = ref.watch(appSettingsProvider);
    final cue = subState.activeCue;
    final style = subState.style;

    if (!subState.isVisible || cue == null || cue.text.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    // Match persistent CharacterProfile by speaker tag (or aliases), respecting confidence threshold.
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
      // Keep reactive dependency on character list updates
      if (characters.isEmpty) matchedChar = null;
    }

    final secondaryText = _resolveSecondaryText(
      primaryCue: cue,
      secondaryCue: subState.activeSecondaryCue,
      style: style,
    );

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
        if (style.safeAreaHudDodge && hudVisible && !isTopAligned) {
          yRatio = math.min(yRatio, 0.70);
        }
        final xRatio = style.customDragXRatio ?? 0.5;

        final alignment = Alignment(
          ((xRatio * 2.0) - 1.0).clamp(-0.85, 0.85),
          ((yRatio * 2.0) - 1.0).clamp(-0.92, 0.94),
        );

        final visual = SubtitleCueVisual(
          primaryText: cue.text,
          rawFormatting:
              style.preserveAssInlineStyles ? cue.rawFormatting : null,
          secondaryText: secondaryText,
          speakerName: matchedChar?.name ?? cue.speakerName,
          characterProfile: matchedChar,
          explicitColorHex: cue.characterColorHex ?? cue.styleColorHex,
          isSfxOrMusic: cue.isSfxOrMusic,
          style: style,
          scaleFactor: scale,
          maxWidth: w * style.maxWidthRatio,
          estimatedSceneBg: const Color(0xFF141821),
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
                child: enableDrag
                    ? GestureDetector(
                        onPanUpdate: (details) {
                          final nextX =
                              (xRatio + (details.delta.dx / w)).clamp(0.1, 0.9);
                          final nextY =
                              (yRatio + (details.delta.dy / h)).clamp(0.08, 0.94);
                          ref
                              .read(subtitleWorkspaceProvider.notifier)
                              .updateStyle(
                                style.copyWith(
                                  customDragXRatio: nextX,
                                  customDragYRatio: nextY,
                                ),
                              );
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
}

/// Reusable pixel-accurate subtitle cue renderer shared by VideoPlayerScreen & Styling Studio Preview.
class SubtitleCueVisual extends StatelessWidget {
  final String primaryText;
  final String? rawFormatting;
  final String? secondaryText;
  final String? speakerName;
  final CharacterProfile? characterProfile;
  final String? explicitColorHex;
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

    // 2. Smart Readability Guard (WCAG contrast protection)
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
    final effectiveOutlineColor = style.enableReadabilityGuard &&
            guardSpec != null &&
            guardSpec.needsAdaptiveScrim
        ? Color(guardSpec.outlineColorArgb)
        : Color(customOutline ?? style.outlineColorArgb)
            .withValues(alpha: style.outlineOpacity);

    final baseOutlineW = characterProfile?.outlineWidth ?? style.outlineWidth;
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
    final heteroSecondary = characterProfile?.hasHeterochromia == true &&
            characterProfile?.colorStrategy == CharacterColorStrategy.eye
        ? RichTextParser.parseCssColor(characterProfile!.secondaryEyeColorHex!)
        : null;

    final contentColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: switch (style.textAlign) {
        SubtitleTextAlignMode.center => CrossAxisAlignment.center,
        SubtitleTextAlignMode.start => CrossAxisAlignment.start,
        SubtitleTextAlignMode.end => CrossAxisAlignment.end,
      },
      children: [
        if (style.showSpeakerBadge &&
            speakerName != null &&
            speakerName!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: baseColor.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: baseColor.withValues(alpha: 0.65),
                  width: 0.8,
                ),
              ),
              child: Text(
                speakerName!.trim(),
                style: SubtitleFontHelper.resolve(
                  effectiveFontFamily,
                  baseStyle: TextStyle(
                    fontSize: (effectiveFontSize * 0.56).clamp(10, 14),
                    fontWeight: FontWeight.w700,
                    color: baseColor,
                  ),
                ),
              ),
            ),
          ),

        Directionality(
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
            textAlign: textAlign,
            gradientEndColor: heteroSecondary != null
                ? Color(heteroSecondary)
                : (style.enableGradientText && !isSfxOrMusic
                    ? Color(style.gradientEndColorArgb)
                    : null),
          ),
        ),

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

  Widget _buildRichLine({
    required String rawText,
    required String fontFamily,
    required int fontWeight,
    required bool isItalic,
    required double fontSize,
    required Color fillColor,
    required Color outlineColor,
    required double outlineWidth,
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
                                color: Color(style.glowColorArgb)
                                    .withValues(alpha: 0.85),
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
