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
  bool _overlayVisible = false;
  LocalHistoryEntry? _modalHistory;
  bool _disposing = false;
  String? _localNotice;
  Timer? _localNoticeTimer;
  MusicPlayerModeController? _fallbackMode;
  bool _autoStartRequested = false;

  @override
  void dispose() {
    _disposing = true;
    _lyricsOpen = false;
    _overlayVisible = false;
    _removeModalHistory();
    _localNoticeTimer?.cancel();
    _fallbackMode?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MusicPlayerStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        oldWidget.recommendations != widget.recommendations ||
        (widget.active && !oldWidget.active)) {
      _autoStartRequested = false;
    }
  }

  void _scheduleRecommendAutoStart() {
    if (!widget.embedded || widget.recommendations == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoStart());
  }

  void _maybeAutoStart() {
    if (!mounted || !widget.embedded || !widget.active) return;
    final rec = widget.recommendations;
    if (rec == null || !rec.ready) return;
    if (!rec.configured) {
      // 自定义源未配置完整时不自动加载；补全配置后也不在后台突然启动，
      // 等用户点按「为你推荐」或重新进入音乐 tab。
      _autoStartRequested = true;
      return;
    }
    // 已经是当前来源的推荐流时保留当前窗口与暂停位置。
    if (session.isFeedQueue && rec.active) {
      _autoStartRequested = true;
      return;
    }
    // 推荐流会话只承载推荐队列；旧的普通队列 / 会话快照队列丢弃并重新生成。
    if (session.hasTrack && !session.restoredFromSnapshot) {
      _autoStartRequested = true;
      return;
    }
    if (_autoStartRequested) return;
    if (rec.loading) {
      _autoStartRequested = true;
      return;
    }
    _autoStartRequested = true;
    unawaited(_startRecommendationFeed(rec));
  }

  Future<void> _startRecommendationFeed(
    MusicRecommendationController rec,
  ) async {
    // 清空旧快照 / 非推荐队列，再重新生成 9 首推荐流（普通播放器有歌时由控制器
    // 只加载暂停态，不抢播放）。
    if (session.hasTrack && !session.isFeedQueue) {
      await session.close();
      if (!mounted) return;
    }
    await rec.startFresh();
  }

  double _embeddedHeaderHeight(ThemeTokens t) =>
      t.metrics.buttonHeight + t.metrics.xs * 2;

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

  bool get _overlayOpen => _overlayVisible;

  void _openPanel(MusicPlayerPanelKind panel) {
    final wasOpen = _overlayVisible;
    setState(() {
      _panel = panel;
      _lyricsOpen = false;
      _overlayVisible = true;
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
    if (!_overlayVisible) {
      _removeModalHistory();
      return;
    }
    if (!_disposing && mounted) setState(() => _overlayVisible = false);
    _removeModalHistory();
  }

  void _openLyrics() {
    final wasOpen = _overlayVisible;
    setState(() {
      _panel = null;
      _lyricsOpen = true;
      _overlayVisible = true;
    });
    if (!wasOpen) {
      if (!_modal.isShowing) _modal.show();
      _addModalHistory();
    }
  }

  void _closeLyrics() {
    if (!_lyricsOpen || !_overlayVisible) {
      _removeModalHistory();
      return;
    }
    if (!_disposing && mounted) setState(() => _overlayVisible = false);
    _removeModalHistory();
  }

  void _onOverlayExited() {
    if (!mounted || _overlayVisible) return;
    if (_panel != null || _lyricsOpen) {
      setState(() {
        _panel = null;
        _lyricsOpen = false;
      });
    }
    if (_modal.isShowing) _modal.hide();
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

  Widget _buildRecommendEmpty(
    BuildContext context,
    MusicPlayerPalette palette,
  ) {
    final t = context.tokens;
    final rec = widget.recommendations;
    final onOpenLocal = widget.onOpenLocal == null
        ? null
        : _closePanelThen(widget.onOpenLocal!);
    final onOpenDownloaded = widget.onOpenDownloaded == null
        ? null
        : _closePanelThen(widget.onOpenDownloaded!);
    final onOpenRecommendationSettings =
        widget.onOpenRecommendationSettings == null
        ? null
        : _closePanelThen(widget.onOpenRecommendationSettings!);
    return SafeArea(
      bottom: !widget.embedded,
      child: Padding(
        padding: EdgeInsets.only(top: _embeddedHeaderHeight(t)),
        child: Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: t.metrics.coverThumb * 1.4,
                  height: t.metrics.coverThumb * 1.4,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: t.metrics.panelRadius,
                    border: Border.all(
                      color: palette.outline,
                      width: t.metrics.border / 2,
                    ),
                  ),
                  child: PixelIcon(
                    t.icons.music,
                    size: t.metrics.icon * 2,
                    color: palette.muted,
                  ),
                ),
                SizedBox(height: t.metrics.lg),
                Text(
                  '还没有可播放的歌曲',
                  key: const ValueKey('soda-empty-title'),
                  style: t.type.heading.copyWith(color: palette.foreground),
                ),
                SizedBox(height: t.metrics.xs),
                Text(
                  '从本地音乐或已下载音乐里选一首开始播放',
                  style: t.type.caption.copyWith(color: palette.muted),
                  textAlign: TextAlign.center,
                ),
                if (rec != null) ...[
                  if (rec.loading) ...[
                    SizedBox(height: t.metrics.sm),
                    Text(
                      '正在加载推荐歌曲…',
                      key: const ValueKey('soda-recommend-loading'),
                      style: t.type.caption.copyWith(color: palette.played),
                      textAlign: TextAlign.center,
                    ),
                  ] else if (rec.error != null &&
                      rec.status == MusicRecommendationStatus.error) ...[
                    SizedBox(height: t.metrics.sm),
                    Text(
                      rec.error!,
                      key: const ValueKey('soda-recommend-error'),
                      style: t.type.caption.copyWith(color: palette.error),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
                if (onOpenLocal != null ||
                    onOpenDownloaded != null ||
                    rec != null ||
                    onOpenRecommendationSettings != null) ...[
                  SizedBox(height: t.metrics.lg),
                  Wrap(
                    spacing: t.metrics.sm,
                    runSpacing: t.metrics.sm,
                    alignment: WrapAlignment.center,
                    children: [
                      if (rec != null && rec.configured && !rec.isLocalSource)
                        MusicPlayerPillButton(
                          key: const ValueKey('soda-empty-recommend'),
                          label: '为你推荐',
                          icon: t.icons.flame,
                          palette: palette,
                          onTap: () =>
                              unawaited(rec.startFresh(autoPlay: true)),
                        )
                      else if (rec != null &&
                          !rec.configured &&
                          onOpenRecommendationSettings != null)
                        MusicPlayerPillButton(
                          key: const ValueKey('soda-empty-configure-recommend'),
                          label: '配置推荐音源',
                          icon: t.icons.flame,
                          palette: palette,
                          onTap: onOpenRecommendationSettings,
                        ),
                      if (onOpenLocal != null)
                        MusicPlayerPillButton(
                          key: const ValueKey('soda-empty-local'),
                          label: '本地音乐',
                          icon: t.icons.folder,
                          palette: palette,
                          onTap: onOpenLocal,
                        ),
                      if (onOpenDownloaded != null)
                        MusicPlayerPillButton(
                          key: const ValueKey('soda-empty-downloaded'),
                          label: '已下载音乐',
                          icon: t.icons.download,
                          palette: palette,
                          onTap: onOpenDownloaded,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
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
        final showRecommendSource =
            widget.embedded && widget.recommendations != null;
        _scheduleRecommendAutoStart();
        final body = !soda && showRecommendSource && track == null
            ? _buildRecommendEmpty(context, palette)
            : soda
            ? SodaMusicPlayerBody(
                session: session,
                palette: palette,
                notice: notice,
                embedded: widget.embedded,
                active: widget.active,
                onCollapse: _closePanelThen(widget.onCollapse),
                onOpenLibrary: widget.onOpenLibrary == null
                    ? null
                    : _closePanelThen(widget.onOpenLibrary!),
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
                embedded: widget.embedded,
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
            if (showRecommendSource)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: _embeddedHeaderHeight(t),
                    child: Center(
                      child: MusicPlayerSourceButton(
                        key: const ValueKey('soda-source-switch'),
                        sourceName:
                            widget.recommendations!.currentSourceInfo.name,
                        palette: palette,
                        onTap: () => unawaited(_openSourcePickerFromPanel()),
                      ),
                    ),
                  ),
                ),
              ),
            if (!soda && track != null && notice != null)
              MusicPlayerNoticeOverlay(notice: notice, palette: palette),
            // 面板宿主放在 Overlay：盖住 AppShell 的底部 tab 栏，同时沿用舞台的局部主题。
            OverlayPortal(
              controller: _modal,
              child: const SizedBox.shrink(),
              overlayChildBuilder: (context) {
                final Widget? overlay;
                if (_lyricsOpen) {
                  if (!soda || track == null) {
                    overlay = null;
                  } else {
                    final lyricsState = widget.recommendations?.lyricsFor(
                      track,
                    );
                    overlay = SodaLyricsOverlay(
                      key: const ValueKey('soda-lyrics-overlay'),
                      session: session,
                      track: track,
                      palette: palette,
                      lyrics: lyricsState?.lyrics,
                      onClose: _closeLyrics,
                    );
                  }
                } else {
                  final panel = _panel;
                  overlay = panel == null
                      ? null
                      : MusicPlayerPanelSheet(
                          panel: panel,
                          session: session,
                          palette: panelPalette,
                          soda: soda,
                          onClose: _closePanel,
                          onSwitchPanel: _openPanel,
                          onAddToPlaylist: _handleSodaAddToPlaylist,
                          onOpenSourcePicker: widget.recommendations == null
                              ? null
                              : () => unawaited(_openSourcePickerFromPanel()),
                        );
                }
                if (overlay == null) return const SizedBox.shrink();
                return MotionSurfaceTransition(
                  open: _overlayVisible,
                  enterTrigger: MotionTriggerKind.surfaceOpen,
                  exitTrigger: MotionTriggerKind.surfaceClose,
                  match: const <String, String>{'surface': 'sheet'},
                  onExited: _onOverlayExited,
                  child: overlay,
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
