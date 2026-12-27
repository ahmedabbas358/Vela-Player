import 'package:flutter/material.dart';

/// Unified Vela Player Cinema Obsidian Design Tokens.
/// Single visual palette ensuring crisp contrast, hierarchy, and zero visual inconsistency.
class AppColors {
  AppColors._();

  // Deep Cinema Obsidian Surfaces
  static const Color background = Color(0xFF07090F);
  static const Color surface = Color(0xFF10131C);
  static const Color surfaceVariant = Color(0xFF171C28);
  static const Color surfaceElevated = Color(0xFF1F2536);

  // Brand Accents
  static const Color primary = Color(0xFF6366F1); // Electric Indigo
  static const Color primaryLight = Color(0xFF818CF8);
  static const Color accent = Color(0xFF22D3EE); // Bright Cyan
  static const Color accentNeon = Color(0xFF34D399); // Emerald
  static const Color amberHighlight = Color(0xFFFBBF24); // Cinema Gold
  static const Color rose = Color(0xFFF43F5E); // Sakura Rose
  static const Color violet = Color(0xFFA78BFA); // Soft Violet

  // Typography
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  // Status
  static const Color success = Color(0xFF10B981);
  static const Color error = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);
  static const Color info = Color(0xFF38BDF8);

  // Glass & Hairline Borders
  static const Color glassBackground = Color(0xCC10131C);
  static const Color glassBorder = Color(0x26FFFFFF);
  static const Color hairline = Color(0x18FFFFFF);

  // Shared Gradients
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [primary, accent],
  );

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF1E1B4B), Color(0xFF0D1426), background],
  );
}
