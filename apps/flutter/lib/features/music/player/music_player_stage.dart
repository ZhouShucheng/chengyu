import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_player_mode.dart';
import '../session/music_session.dart';
import 'classic/classic_music_player.dart';
import 'shared/music_player_panel.dart';
import 'shared/music_player_style.dart';
import 'shared/music_player_widgets.dart';
import 'soda/soda_music_player.dart';

/// 两种听歌模式共用的舞台：按当前模式渲染经典 / 仿汽水主体，
/// 统一管理底部面板（队列 / 更多）与轻提示浮层。
class MusicPlayerStage extends StatefulWidget {
  const MusicPlayerStage({
    super.key,
    required this.session,
    this.modeController,
    this.embedded = false,
    required this.onCollapse,
    this.onOpenSearch,
    this.onOpenLibrary,
    this.onOpenLocal,
    this.onOpenDownloaded,
  });

  final MusicPlaybackSession session;
  final MusicPlayerModeController? modeController;

  /// true 表示嵌在底部「音乐」tab 里；false 表示独立全屏路由。
  final bool embedded;
  final VoidCallback onCollapse;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenLibrary;
  final VoidCallback? onOpenLocal;
  final VoidCallback? onOpenDownloaded;

  @override
  State<MusicPlayerStage> createState() => _MusicPlayerStageState();
}

class _MusicPlayerStageState extends State<MusicPlayerStage> {
  MusicPlaybackSession get session => widget.session;

  MusicPlayerPanelKind? _panel;
  String? _localNotice;
  Timer? _localNoticeTimer;
  MusicPlayerModeController? _fallbackMode;

  @override
  void dispose() {
    _localNoticeTimer?.cancel();
    _fallbackMode?.dispose();
    super.dispose();
  }

  MusicPlayerModeController _resolveMode(BuildContext context) {
    final resolved =
        widget.modeController ?? MusicPlayerModeScope.maybeOf(context);
    if (resolved != null) return resolved;
    return _fallbackMode ??= MusicPlayerModeController();
  }

  void _openPanel(MusicPlayerPanelKind panel) {
    setState(() => _panel = panel);
  }

  void _closePanel() {
    if (_panel == null) return;
    setState(() => _panel = null);
  }

  void _showPlaceholderNotice() {
    final duration = context.tokens.motion.toast;
    _localNoticeTimer?.cancel();
    setState(() => _localNotice = '暂未支持');
    _localNoticeTimer = Timer(duration, () {
      if (mounted) setState(() => _localNotice = null);
    });
  }

  Future<void> _closePlayback() async {
    await session.close();
    _closePanel();
    if (!mounted || widget.embedded) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final modeController = _resolveMode(context);
    return ListenableBuilder(
      listenable: Listenable.merge([session, modeController]),
      builder: (context, _) {
        final soda = modeController.isSoda;
        final palette = musicPlayerPaletteFor(t, soda: soda);
        final track = session.currentTrack;
        final notice = _localNotice ?? session.notice;
        final body = soda
            ? SodaMusicPlayerBody(
                session: session,
                palette: palette,
                notice: notice,
                embedded: widget.embedded,
                onCollapse: widget.onCollapse,
                onOpenLibrary: widget.onOpenLibrary ?? widget.onCollapse,
                onOpenSearch: widget.onOpenSearch,
                onOpenLocal: widget.onOpenLocal,
                onOpenDownloaded: widget.onOpenDownloaded,
                onOpenQueue: () => _openPanel(MusicPlayerPanelKind.queue),
                onOpenMore: () => _openPanel(MusicPlayerPanelKind.more),
                onShowPlaceholder: _showPlaceholderNotice,
                onToggleMode: () => unawaited(modeController.toggle()),
              )
            : ClassicMusicPlayerBody(
                session: session,
                palette: palette,
                onCollapse: widget.onCollapse,
                onOpenQueue: () => _openPanel(MusicPlayerPanelKind.queue),
                onOpenMore: () => _openPanel(MusicPlayerPanelKind.more),
                onShowPlaceholder: _showPlaceholderNotice,
                onToggleMode: () => unawaited(modeController.toggle()),
              );
        final content = Stack(
          fit: StackFit.expand,
          children: [
            MusicPlayerBackdrop(palette: palette),
            body,
            if (!soda && track != null && notice != null)
              MusicPlayerNoticeOverlay(notice: notice, palette: palette),
            if (mounted && _panel != null)
              MusicPlayerPanelSheet(
                panel: _panel!,
                session: session,
                palette: palette,
                onClose: _closePanel,
                onClosePlayback: () => unawaited(_closePlayback()),
              ),
          ],
        );
        if (widget.embedded) return content;
        return PopScope<Object?>(
          canPop: _panel == null,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_panel != null) _closePanel();
          },
          child: content,
        );
      },
    );
  }
}
