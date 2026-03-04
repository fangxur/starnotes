// AppColors — 极光笔记双主题色彩系统
//
// 两套主题：
//   AppColors.dark  宇宙深空  (默认)
//   AppColors.light 极光黎明
//
// 用法：final c = AppColors.of(context);
import 'package:flutter/material.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  // ── 背景层级 ─────────────────────────────────────────────────────────────
  /// Scaffold / 整体背景
  final Color scaffold;
  /// 侧边栏 / 面板背景
  final Color panel;
  /// 卡片 / 容器背景
  final Color card;
  /// 悬停 / 叠加层背景
  final Color overlay;

  // ── 边框 ─────────────────────────────────────────────────────────────────
  final Color border;
  final Color borderSubtle;

  // ── 文字 ─────────────────────────────────────────────────────────────────
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  // ── 蓝色强调（主交互） ───────────────────────────────────────────────────
  final Color accent;
  final Color accentDim;
  final Color accentGlow;

  // ── 紫色强调（AI 功能） ──────────────────────────────────────────────────
  final Color aiAccent;
  final Color aiAccentLight;

  // ── 状态色 ───────────────────────────────────────────────────────────────
  final Color error;

  /// 是否为深色主题（用于分支逻辑）
  final bool isDark;

  const AppColors._({
    required this.scaffold,
    required this.panel,
    required this.card,
    required this.overlay,
    required this.border,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentDim,
    required this.accentGlow,
    required this.aiAccent,
    required this.aiAccentLight,
    required this.error,
    required this.isDark,
  });

  // ─── 宇宙深空（深色） ────────────────────────────────────────────────────
  static const dark = AppColors._(
    scaffold:      Color(0xFF080F1C),
    panel:         Color(0xFF0F1A28),
    card:          Color(0xFF162030),
    overlay:       Color(0xFF1E3048),
    border:        Color(0xFF2A3F55),
    borderSubtle:  Color(0xFF1E2A3A),
    textPrimary:   Color(0xFFD0E6F8),
    textSecondary: Color(0xFF8AB8D8),
    textMuted:     Color(0xFF5A7A9A),
    accent:        Color(0xFF6C9EC8),
    accentDim:     Color(0xFF1A3048),
    accentGlow:    Color(0xFF3A6FA0),
    aiAccent:      Color(0xFFB08DE8),
    aiAccentLight: Color(0xFFD0B8F8),
    error:         Color(0xFFE85555),
    isDark:        true,
  );

  // ─── 极光黎明（浅色） ────────────────────────────────────────────────────
  static const light = AppColors._(
    scaffold:      Color(0xFFEDE8FF),
    panel:         Color(0xFFF8F5FF),
    card:          Color(0xFFEFEBFF),
    overlay:       Color(0xFFE4DDFF),
    border:        Color(0xFFC0A8F0),
    borderSubtle:  Color(0xFFD8D0FF),
    textPrimary:   Color(0xFF180838),
    textSecondary: Color(0xFF4A2880),
    textMuted:     Color(0xFF7860A8),
    accent:        Color(0xFF5838B0),
    accentDim:     Color(0xFFD8CCFF),
    accentGlow:    Color(0xFF8870C8),
    aiAccent:      Color(0xFF7040C8),
    aiAccentLight: Color(0xFFA870E8),
    error:         Color(0xFFCC2020),
    isDark:        false,
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith({
    Color? scaffold, Color? panel, Color? card, Color? overlay,
    Color? border, Color? borderSubtle,
    Color? textPrimary, Color? textSecondary, Color? textMuted,
    Color? accent, Color? accentDim, Color? accentGlow,
    Color? aiAccent, Color? aiAccentLight,
    Color? error, bool? isDark,
  }) {
    return AppColors._(
      scaffold:      scaffold      ?? this.scaffold,
      panel:         panel         ?? this.panel,
      card:          card          ?? this.card,
      overlay:       overlay       ?? this.overlay,
      border:        border        ?? this.border,
      borderSubtle:  borderSubtle  ?? this.borderSubtle,
      textPrimary:   textPrimary   ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted:     textMuted     ?? this.textMuted,
      accent:        accent        ?? this.accent,
      accentDim:     accentDim     ?? this.accentDim,
      accentGlow:    accentGlow    ?? this.accentGlow,
      aiAccent:      aiAccent      ?? this.aiAccent,
      aiAccentLight: aiAccentLight ?? this.aiAccentLight,
      error:         error         ?? this.error,
      isDark:        isDark        ?? this.isDark,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors._(
      scaffold:      Color.lerp(scaffold,      other.scaffold,      t)!,
      panel:         Color.lerp(panel,         other.panel,         t)!,
      card:          Color.lerp(card,          other.card,          t)!,
      overlay:       Color.lerp(overlay,       other.overlay,       t)!,
      border:        Color.lerp(border,        other.border,        t)!,
      borderSubtle:  Color.lerp(borderSubtle,  other.borderSubtle,  t)!,
      textPrimary:   Color.lerp(textPrimary,   other.textPrimary,   t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted:     Color.lerp(textMuted,     other.textMuted,     t)!,
      accent:        Color.lerp(accent,        other.accent,        t)!,
      accentDim:     Color.lerp(accentDim,     other.accentDim,     t)!,
      accentGlow:    Color.lerp(accentGlow,    other.accentGlow,    t)!,
      aiAccent:      Color.lerp(aiAccent,      other.aiAccent,      t)!,
      aiAccentLight: Color.lerp(aiAccentLight, other.aiAccentLight, t)!,
      error:         Color.lerp(error,         other.error,         t)!,
      isDark:        t < 0.5 ? isDark : other.isDark,
    );
  }
}
