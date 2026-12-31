import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_cover_color.dart';
import '../session/music_session.dart';

/// 仅给仿汽水音乐播放器 / 「音乐」tab 局部套用封面取色主题。
///
/// 外层根主题保持不变，其它 tab、二级页与全局弹窗仍由用户主题控制；
/// 关闭或切回经典模式时立即回到外层主题。无封面 / 取色失败时回退主题
/// `soda` 配色，并保持透明系统导航栏让页面背景整屏延伸。
class MusicCoverTheme extends StatefulWidget {
  const MusicCoverTheme({
    super.key,
    required this.session,
    required this.enabled,
    required this.child,
    this.applySystemOverlay = true,
  });

  final MusicPlaybackSession session;

  /// true 表示当前处于仿汽水音乐播放器（tab 或全屏页）。
  final bool enabled;

  /// 是否同时覆盖状态栏 / 导航栏样式；嵌在带外层顶部 tab 的页面里时
  /// 由外层主题统一控制系统栏。
  final bool applySystemOverlay;
  final Widget child;

  @override
  State<MusicCoverTheme> createState() => _MusicCoverThemeState();
}

class _MusicCoverThemeState extends State<MusicCoverTheme> {
  MusicCoverProfile? _profile;
  String? _key;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    _sync(notify: false);
  }

  @override
  void didUpdateWidget(covariant MusicCoverTheme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
    }
    if (oldWidget.session != widget.session ||
        oldWidget.enabled != widget.enabled) {
      _sync(notify: false);
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() => _sync(notify: true);

  void _sync({required bool notify}) {
    final track = widget.enabled ? widget.session.currentTrack : null;
    if (track == null || (track.cover?.trim() ?? '').isEmpty) {
      _seq += 1;
      _key = null;
      if (_profile != null) {
        if (notify) {
          setState(() => _profile = null);
        } else {
          _profile = null;
        }
      }
      return;
    }
    final key = '${track.progressKey}|${track.cover ?? ''}';
    if (key == _key) return;
    _key = key;
    final seq = ++_seq;
    if (MusicCoverColorCache.contains(track)) {
      final cached = MusicCoverColorCache.peekProfile(track);
      if (_profile != cached) {
        if (notify) {
          setState(() => _profile = cached);
        } else {
          _profile = cached;
        }
      }
      return;
    }
    // 新曲目取色完成前沿用上一首的配色，避免先闪回主题原色。
    unawaited(
      MusicCoverColorCache.loadProfile(track).then((profile) {
        if (!mounted || seq != _seq) return;
        setState(() => _profile = profile);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final base = AppThemeScope.of(context);
    final profile = _profile;
    final active = profile == null
        ? base
        : coverTintedTheme(base, profile.ambient);
    final themed = Theme(data: buildMaterialTheme(active), child: widget.child);
    return MusicBaseThemeScope(
      theme: base,
      child: AppThemeScope(
        theme: active,
        child: widget.applySystemOverlay
            ? AnnotatedRegion<SystemUiOverlayStyle>(
                value: systemUiOverlayStyleFor(
                  active,
                  transparentNavigationBar: true,
                ),
                child: themed,
              )
            : themed,
      ),
    );
  }
}

/// 封面取色时保留外层 App 主题，供底部面板 / 弹出面板使用与主题一致的配色。
class MusicBaseThemeScope extends InheritedWidget {
  const MusicBaseThemeScope({
    super.key,
    required this.theme,
    required super.child,
  });

  final AppTheme theme;

  static AppTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MusicBaseThemeScope>()?.theme;

  @override
  bool updateShouldNotify(MusicBaseThemeScope oldWidget) =>
      oldWidget.theme != theme;
}
