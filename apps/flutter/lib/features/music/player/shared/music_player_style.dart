import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';

/// 两套播放器皮肤共用的颜色视图：经典模式取 `ThemeTokens.music`，
/// 仿汽水音乐取 `ThemeTokens.soda`，共享组件只读这一层，不直接选 token。
class MusicPlayerPalette {
  const MusicPlayerPalette({
    required this.background,
    required this.backgroundTop,
    required this.backgroundMiddle,
    required this.backgroundBottom,
    required this.glow,
    required this.surface,
    required this.surfaceAlt,
    required this.sheet,
    required this.outline,
    required this.foreground,
    required this.muted,
    required this.track,
    required this.played,
    required this.progressTrack,
    required this.progressPlayed,
    required this.progressThumb,
    required this.progressThumbGlow,
    required this.accentSoft,
    required this.thumb,
    required this.playForeground,
    required this.playGlow,
    required this.noticeBackground,
    required this.noticeForeground,
    required this.error,
    required this.shadow,
  });

  factory MusicPlayerPalette.fromMusic(AppMusicPlayerTokens m) =>
      MusicPlayerPalette(
        background: m.background,
        backgroundTop: m.backgroundTop,
        backgroundMiddle: m.backgroundMiddle,
        backgroundBottom: m.backgroundBottom,
        glow: m.glow,
        surface: m.surface,
        surfaceAlt: m.surfaceAlt,
        sheet: m.sheet,
        outline: m.outline,
        foreground: m.foreground,
        muted: m.muted,
        track: m.track,
        played: m.played,
        progressTrack: m.track,
        progressPlayed: m.played,
        progressThumb: m.thumb,
        progressThumbGlow: m.playGlow,
        accentSoft: m.accentSoft,
        thumb: m.thumb,
        playForeground: m.playForeground,
        playGlow: m.playGlow,
        noticeBackground: m.noticeBackground,
        noticeForeground: m.noticeForeground,
        error: m.error,
        shadow: m.shadow,
      );

  factory MusicPlayerPalette.fromSoda(AppSodaPlayerTokens s) =>
      MusicPlayerPalette(
        background: s.background,
        backgroundTop: s.backgroundTop,
        backgroundMiddle: s.backgroundMiddle,
        backgroundBottom: s.backgroundBottom,
        glow: s.glow,
        surface: s.surface,
        surfaceAlt: s.surfaceAlt,
        sheet: s.sheet,
        outline: s.outline,
        foreground: s.foreground,
        muted: s.muted,
        track: s.track,
        played: s.played,
        progressTrack: s.progressTrack,
        progressPlayed: s.progressPlayed,
        progressThumb: s.progressThumb,
        progressThumbGlow: s.progressThumbGlow,
        accentSoft: s.accentSoft,
        thumb: s.thumb,
        playForeground: s.playForeground,
        playGlow: s.playGlow,
        noticeBackground: s.noticeBackground,
        noticeForeground: s.noticeForeground,
        error: s.error,
        shadow: s.shadow,
      );

  final Color background;
  final Color backgroundTop;
  final Color backgroundMiddle;
  final Color backgroundBottom;
  final Color glow;
  final Color surface;
  final Color surfaceAlt;
  final Color sheet;
  final Color outline;
  final Color foreground;
  final Color muted;
  final Color track;
  final Color played;
  final Color progressTrack;
  final Color progressPlayed;
  final Color progressThumb;
  final Color progressThumbGlow;
  final Color accentSoft;
  final Color thumb;
  final Color playForeground;
  final Color playGlow;
  final Color noticeBackground;
  final Color noticeForeground;
  final Color error;
  final Color shadow;
}

/// 当前皮肤对应的调色板。
MusicPlayerPalette musicPlayerPaletteFor(ThemeTokens t, {required bool soda}) =>
    soda
    ? MusicPlayerPalette.fromSoda(t.soda)
    : MusicPlayerPalette.fromMusic(t.music);
