import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_player_mode.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';
import '../widgets/music_cover_theme.dart';
import '../widgets/music_playlist_dialogs.dart';
import '../widgets/bilibili_account_dialogs.dart';
import '../widgets/youtube_account_dialogs.dart';
import '../widgets/netease_account_dialogs.dart';
import '../widgets/qq_account_dialogs.dart';
import '../widgets/soda_account_dialogs.dart';
import 'classic/classic_music_player.dart';
import 'shared/music_player_panel.dart';
import 'shared/music_player_source_picker.dart';
import 'shared/music_player_style.dart';
import 'shared/music_player_widgets.dart';
import 'soda/soda_lyrics_widgets.dart';
import 'soda/soda_music_player.dart';

/// 两种听歌模式共用的舞台：按当前模式渲染经典 / 仿汽水主体，
/// 统一管理底部面板（队列 / 更多）与轻提示浮层。
class MusicPlayerStage extends StatefulWidget {
  const MusicPlayerStage({
    super.key,
    required this.session,
    this.modeController,
    this.sodaLibrary,
    this.qqLibrary,
    this.neteaseLibrary,
    this.bilibiliLibrary,
    this.youtubeLibrary,
    this.embedded = false,
    this.active = true,
    this.bottomOverlayInset = 0,
    required this.onCollapse,
    this.onOpenSearch,
    this.onOpenLibrary,
    this.onOpenLocal,
    this.onOpenDownloaded,
    this.recommendations,
    this.onOpenRecommendationSettings,
  });

  final MusicPlaybackSession session;
  final MusicPlayerModeController? modeController;
  final SodaAccountLibraryController? sodaLibrary;
  final QqAccountLibraryController? qqLibrary;
  final NeteaseAccountLibraryController? neteaseLibrary;
  final BilibiliAccountLibraryController? bilibiliLibrary;
  final YoutubeAccountLibraryController? youtubeLibrary;

  /// true 表示嵌在底部「音乐」tab 里；false 表示独立全屏路由。
  final bool embedded;

  /// 嵌在音乐 tab 时是否真正可见（当前选中音乐 tab 且没有二级页面遮挡）。
  final bool active;

  /// 嵌在仿汽水音乐 tab 时底部被普通播放器迷你条占用的高度。
  final double bottomOverlayInset;
  final VoidCallback onCollapse;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenLibrary;
  final VoidCallback? onOpenLocal;
  final VoidCallback? onOpenDownloaded;
  final MusicRecommendationController? recommendations;
  final VoidCallback? onOpenRecommendationSettings;

  @override
  State<MusicPlayerStage> createState() => _MusicPlayerStageState();
}

class _MusicPlayerStageState extends State<MusicPlayerStage> {
  MusicPlaybackSession get session => widget.session;

  final OverlayPortalController _modal = OverlayPortalController();
  MusicPlayerPanelKind? _panel;
  bool _lyricsOpen = false;
  LocalHistoryEntry? _modalHistory;
  bool _disposing = false;
  String? _localNotice;
  Timer? _localNoticeTimer;
  MusicPlayerModeController? _fallbackMode;

  @override
  void dispose() {
    _disposing = true;
    _lyricsOpen = false;
    _removeModalHistory();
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

  SodaAccountLibraryController? _resolveSodaLibrary(BuildContext context) =>
      widget.sodaLibrary ?? SodaAccountLibraryScope.maybeOf(context);

  QqAccountLibraryController? _resolveQqLibrary(BuildContext context) =>
      widget.qqLibrary ?? QqAccountLibraryScope.maybeOf(context);

  NeteaseAccountLibraryController? _resolveNeteaseLibrary(
    BuildContext context,
  ) => widget.neteaseLibrary ?? NeteaseAccountLibraryScope.maybeOf(context);

  BilibiliAccountLibraryController? _resolveBilibiliLibrary(
    BuildContext context,
  ) => widget.bilibiliLibrary ?? BilibiliAccountLibraryScope.maybeOf(context);

  YoutubeAccountLibraryController? _resolveYoutubeLibrary(
    BuildContext context,
  ) => widget.youtubeLibrary ?? YoutubeAccountLibraryScope.maybeOf(context);

  bool get _overlayOpen => _panel != null || _lyricsOpen;

  void _openPanel(MusicPlayerPanelKind panel) {
    final wasOpen = _overlayOpen;
    setState(() {
      _panel = panel;
      _lyricsOpen = false;
    });
    if (!wasOpen) {
      if (!_modal.isShowing) _modal.show();
      _addModalHistory();
    }
  }

  void _closePanel() {
    if (_panel == null) {
      if (_lyricsOpen) {
        _closeLyrics();
      } else {
        _removeModalHistory();
      }
      return;
    }
    if (!_disposing && mounted) setState(() => _panel = null);
    if (_modal.isShowing) _modal.hide();
    _removeModalHistory();
  }

  void _openLyrics() {
    final wasOpen = _overlayOpen;
    setState(() {
      _panel = null;
      _lyricsOpen = true;
    });
    if (!wasOpen) {
      if (!_modal.isShowing) _modal.show();
      _addModalHistory();
    }
  }

  void _closeLyrics() {
    if (!_lyricsOpen) {
      _removeModalHistory();
      return;
    }
    if (!_disposing && mounted) setState(() => _lyricsOpen = false);
    if (_modal.isShowing) _modal.hide();
    _removeModalHistory();
  }

  void _closeActiveOverlay() {
    if (_lyricsOpen) {
      _closeLyrics();
    } else {
      _closePanel();
    }
  }

  /// 仿汽水音乐 tab 内没有独立路由可拦截返回，用局部历史记录让系统返回先关面板。
  void _addModalHistory() {
    if (!widget.embedded || _modalHistory != null) return;
    final route = ModalRoute.of(context);
    if (route == null) return;
    final entry = LocalHistoryEntry(
      onRemove: () {
        _modalHistory = null;
        if (_disposing || !mounted) return;
        _closeActiveOverlay();
      },
    );
    route.addLocalHistoryEntry(entry);
    _modalHistory = entry;
  }

  void _removeModalHistory() {
    final entry = _modalHistory;
    if (entry == null) return;
    _modalHistory = null;
    entry.remove();
  }

  void _showPlaceholderNotice() {
    final duration = context.tokens.motion.toast;
    _localNoticeTimer?.cancel();
    setState(() => _localNotice = '暂未支持');
    _localNoticeTimer = Timer(duration, () {
      if (mounted) setState(() => _localNotice = null);
    });
  }

  Future<void> _openSourcePickerFromPanel() async {
    final rec = widget.recommendations;
    if (rec == null) return;
    if (_overlayOpen) _closeActiveOverlay();
    final picked = await pickMusicFeedSource(context, rec);
    if (!mounted || picked == null) return;
    await rec.switchSource(picked);
  }

  void _handleSodaAddToPlaylist() {
    final track = session.currentTrack;
    if (_overlayOpen) _closeActiveOverlay();
    if (track == null) return;
    final localTrack = !track.isRemote ? track : null;
    if (localTrack != null) {
      unawaited(showAddToPlaylistSheet(context, session, localTrack));
      return;
    }
    final remoteSource = track.remote?.sourceId;
    if (remoteSource == 'soda') {
      final library = _resolveSodaLibrary(context);
      if (library != null) {
        unawaited(showSodaAddToPlaylistSheet(context, library, track));
        return;
      }
    } else if (remoteSource == 'qq') {
      final library = _resolveQqLibrary(context);
      if (library != null) {
        unawaited(showQqAddToPlaylistSheet(context, library, track));
        return;
      }
    } else if (remoteSource == 'netease') {
      final library = _resolveNeteaseLibrary(context);
      if (library != null) {
        unawaited(showNeteaseAddToPlaylistSheet(context, library, track));
        return;
      }
    } else if (remoteSource == 'bilibili') {
      final library = _resolveBilibiliLibrary(context);
      if (library != null) {
        unawaited(showBilibiliAddToPlaylistSheet(context, library, track));
        return;
      }
    } else if (remoteSource == 'youtube') {
      final library = _resolveYoutubeLibrary(context);
      if (library != null) {
        unawaited(showYoutubeAddToPlaylistSheet(context, library, track));
        return;
      }
    }
    _showPlaceholderNotice();
  }

  VoidCallback _closePanelThen(VoidCallback action) => () {
    if (_overlayOpen) _closeActiveOverlay();
    action();
  };

  Future<void> _closePlayback() async {
    await session.close();
    if (!mounted) return;
    _closePanel();
    if (widget.embedded) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final modeController = _resolveMode(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        session,
        modeController,
        if (widget.recommendations != null) widget.recommendations!,
      ]),
      builder: (context, _) {
        final soda = modeController.isSoda;
        final palette = musicPlayerPaletteFor(t, soda: soda);
        final baseTheme = MusicBaseThemeScope.maybeOf(context);
        final panelPalette = MusicPlayerPalette.fromMusic(
          (baseTheme ?? AppThemeScope.of(context)).tokens.music,
        );
        final sodaLibrary = _resolveSodaLibrary(context);
        final qqLibrary = _resolveQqLibrary(context);
        final neteaseLibrary = _resolveNeteaseLibrary(context);
        final bilibiliLibrary = _resolveBilibiliLibrary(context);
        final youtubeLibrary = _resolveYoutubeLibrary(context);
        final track = session.currentTrack;
        if (qqLibrary != null &&
            qqLibrary.isLoggedIn &&
            track?.remote?.sourceId == 'qq') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(qqLibrary.ensureFavoriteStatus(track!));
          });
        }
        if (neteaseLibrary != null &&
            neteaseLibrary.isLoggedIn &&
            track?.remote?.sourceId == 'netease') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              unawaited(neteaseLibrary.ensureFavoriteStatus(track!));
            }
          });
        }
        if (bilibiliLibrary != null &&
            bilibiliLibrary.isLoggedIn &&
            track?.remote?.sourceId == 'bilibili') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              unawaited(bilibiliLibrary.ensureFavoriteStatus(track!));
            }
          });
        }
        if (youtubeLibrary != null &&
            youtubeLibrary.isLoggedIn &&
            track?.remote?.sourceId == 'youtube') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              unawaited(youtubeLibrary.ensureFavoriteStatus(track!));
            }
          });
        }
        final notice = _localNotice ?? session.notice;
        final body = soda
            ? SodaMusicPlayerBody(
                session: session,
                palette: palette,
                notice: notice,
                embedded: widget.embedded,
                active: widget.active,
                bottomOverlayInset: widget.bottomOverlayInset,
                onCollapse: _closePanelThen(widget.onCollapse),
                onOpenLibrary: _closePanelThen(
                  widget.onOpenLibrary ?? widget.onCollapse,
                ),
                onOpenSearch: widget.onOpenSearch == null
                    ? null
                    : _closePanelThen(widget.onOpenSearch!),
                onOpenLocal: widget.onOpenLocal == null
                    ? null
                    : _closePanelThen(widget.onOpenLocal!),
                onOpenDownloaded: widget.onOpenDownloaded == null
                    ? null
                    : _closePanelThen(widget.onOpenDownloaded!),
                recommendations: widget.recommendations,
                sodaLibrary: sodaLibrary,
                onOpenRecommendationSettings:
                    widget.onOpenRecommendationSettings == null
                    ? null
                    : _closePanelThen(widget.onOpenRecommendationSettings!),
                onOpenSourcePicker: widget.recommendations == null
                    ? null
                    : () => unawaited(_openSourcePickerFromPanel()),
                onOpenLyrics: _openLyrics,
                onOpenMore: () => _openPanel(MusicPlayerPanelKind.more),
                onShowPlaceholder: _showPlaceholderNotice,
                onToggleMode: _closePanelThen(
                  () => unawaited(modeController.toggle()),
                ),
              )
            : ClassicMusicPlayerBody(
                session: session,
                palette: palette,
                onCollapse: _closePanelThen(widget.onCollapse),
                onOpenQueue: () => _openPanel(MusicPlayerPanelKind.queue),
                onOpenMore: () => _openPanel(MusicPlayerPanelKind.more),
                onShowPlaceholder: _showPlaceholderNotice,
                onToggleMode: _closePanelThen(
                  () => unawaited(modeController.toggle()),
                ),
              );
        final content = Stack(
          fit: StackFit.expand,
          children: [
            if (!soda) MusicPlayerBackdrop(palette: palette),
            body,
            if (!soda && track != null && notice != null)
              MusicPlayerNoticeOverlay(notice: notice, palette: palette),
            // 面板宿主放在 Overlay：盖住 AppShell 的底部 tab 栏，同时沿用舞台的局部主题。
            OverlayPortal(
              controller: _modal,
              child: const SizedBox.shrink(),
              overlayChildBuilder: (context) {
                if (_lyricsOpen) {
                  if (!soda || track == null) {
                    return const SizedBox.shrink();
                  }
                  final lyricsState = widget.recommendations?.lyricsFor(track);
                  return SodaLyricsOverlay(
                    key: const ValueKey('soda-lyrics-overlay'),
                    session: session,
                    track: track,
                    palette: palette,
                    lyrics: lyricsState?.lyrics,
                    onClose: _closeLyrics,
                  );
                }
                final panel = _panel;
                if (panel == null) return const SizedBox.shrink();
                return MusicPlayerPanelSheet(
                  panel: panel,
                  session: session,
                  palette: panelPalette,
                  soda: soda,
                  onClose: _closePanel,
                  onSwitchPanel: _openPanel,
                  onClosePlayback: () => unawaited(_closePlayback()),
                  onAddToPlaylist: _handleSodaAddToPlaylist,
                  onOpenSourcePicker: widget.recommendations == null
                      ? null
                      : () => unawaited(_openSourcePickerFromPanel()),
                );
              },
            ),
          ],
        );
        if (widget.embedded) return content;
        return PopScope<Object?>(
          canPop: !_overlayOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_overlayOpen) _closeActiveOverlay();
          },
          child: content,
        );
      },
    );
  }
}
