import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Resolves curated Arabic & Latin subtitle fonts safely with graceful offline fallback.
class SubtitleFontHelper {
  SubtitleFontHelper._();

  static TextStyle resolve(
    String family, {
    required TextStyle baseStyle,
  }) {
    try {
      switch (family.toLowerCase()) {
        case 'cairo':
          return GoogleFonts.cairo(textStyle: baseStyle);
        case 'tajawal':
          return GoogleFonts.tajawal(textStyle: baseStyle);
        case 'readex pro':
          return GoogleFonts.readexPro(textStyle: baseStyle);
        case 'ibm plex sans arabic':
          return GoogleFonts.ibmPlexSansArabic(textStyle: baseStyle);
        case 'noto sans arabic':
          return GoogleFonts.notoSansArabic(textStyle: baseStyle);
        case 'almarai':
          return GoogleFonts.almarai(textStyle: baseStyle);
        case 'alexandria':
          return GoogleFonts.alexandria(textStyle: baseStyle);
        case 'changa':
          return GoogleFonts.changa(textStyle: baseStyle);
        case 'el messiri':
          return GoogleFonts.elMessiri(textStyle: baseStyle);
        case 'amiri':
          return GoogleFonts.amiri(textStyle: baseStyle);
        case 'rubik':
          return GoogleFonts.rubik(textStyle: baseStyle);
        case 'inter':
          return GoogleFonts.inter(textStyle: baseStyle);
        case 'outfit':
          return GoogleFonts.outfit(textStyle: baseStyle);
        case 'roboto':
          return GoogleFonts.roboto(textStyle: baseStyle);
        case 'montserrat':
          return GoogleFonts.montserrat(textStyle: baseStyle);
        case 'poppins':
          return GoogleFonts.poppins(textStyle: baseStyle);
        case 'noto sans':
          return GoogleFonts.notoSans(textStyle: baseStyle);
        case 'open sans':
          return GoogleFonts.openSans(textStyle: baseStyle);
        case 'lato':
          return GoogleFonts.lato(textStyle: baseStyle);
        default:
          return GoogleFonts.cairo(textStyle: baseStyle);
      }
    } catch (_) {
      return baseStyle.copyWith(fontFamily: family);
    }
  }

  static FontWeight weightFromInt(int weight) {
    if (weight <= 300) return FontWeight.w300;
    if (weight <= 400) return FontWeight.w400;
    if (weight <= 500) return FontWeight.w500;
    if (weight <= 600) return FontWeight.w600;
    if (weight <= 700) return FontWeight.w700;
    return FontWeight.w800;
  }
}
