import 'package:flutter/material.dart';

/// Taper color palette — dark-first.
class AppColors {
  AppColors._();

  // Brand
  static const Color primary = Color(0xFF6C63FF);
  static const Color primaryLight = Color(0xFF8B85FF);
  static const Color secondary = Color(0xFF00D9A5);
  static const Color accent = Color(0xFFFF6B6B);

  // Dark theme
  static const Color darkBackground = Color(0xFF0D0D12);
  static const Color darkSurface = Color(0xFF1A1A24);
  static const Color darkCard = Color(0xFF22222F);
  static const Color darkBorder = Color(0xFF2E2E3E);

  // Light theme
  static const Color lightBackground = Color(0xFFF8F9FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFF0F1F8);

  // Semantic
  static const Color success = Color(0xFF00D9A5);
  static const Color warning = Color(0xFFFFB84D);
  static const Color error = Color(0xFFFF6B6B);
  static const Color info = Color(0xFF6C63FF);

  // Streak / XP
  static const Color streakFire = Color(0xFFFF9500);
  static const Color xpGold = Color(0xFFFFD700);

  // Glassmorphism
  static const Color glassLight = Color(0x33FFFFFF);
  static const Color glassDark = Color(0x1AFFFFFF);
}
