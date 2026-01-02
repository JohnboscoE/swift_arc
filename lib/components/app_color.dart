import 'package:flutter/material.dart';

class AppColors {
  // Brand Colors
  static const Color background = Color(0xFF0D0D12);
  static const Color surface = Color(0xFF1C1C26);
  static const Color accent = Color(0xFF4D7CFF);
  static const Color highlight = Color(0xFF9D50FF);

  // Text Colors
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0xFF8E8E93);

  // Utility
  static const Color glassWhite = Color(0x1AFFFFFF); // 10% opacity
  static const Color glassBorder = Color(0x33FFFFFF); // 20% opacity
// Status Colors (optional - add when needed)
  static const Color success = Color(0xFF34C759);  // iOS Green
  static const Color error = Color(0xFFFF453A);    // iOS Red
  static const Color warning = Color(0xFFFFCC00);  // iOS Yellow
  static const Color info = accent;                // Use existing accent

// Additional Surfaces (if needed)
  static const Color cardSurface = Color(0xFF232330);  // Slightly lighter than surface
  static const Color inputBackground = Color(0xFF1A1A24); // Between background and surface
}