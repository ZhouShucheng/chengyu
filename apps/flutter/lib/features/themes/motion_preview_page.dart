import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_preview_shared.dart';

/// 动画预览的两个选项。
enum _PreviewMode { theme, catalog }

/// 动画预览：
/// - 当前主题：列出全部全局触发器，按当前主题 / 预设解析出的实际程序播放；
/// - 动画目录：点击触发器展开该事件白名单内的成品并逐个试播。
class MotionPreviewPage extends StatefulWidget {
  const MotionPreviewPage({super.key});

  @override
  State<MotionPreviewPage> createState() => _MotionPreviewPageState();
}

class _MotionPreviewPageState extends State<MotionPreviewPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  _PreviewMode _mode = _PreviewMode.theme;
  MotionTriggerEntry _themeEntry = motionGlobalTriggerEntries.first;
  MotionTriggerEntry? _catalogEntry;
  String? _catalogProgramId;
  bool _slow = false;
  bool _active = false;
  int _heroReplay = 0;
  Timer? _resetTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  ResolvedMotion? _catalogMotion(
    ThemeTokens t,
    MotionTriggerEntry entry,
    String programId,
  ) {
    final program = motionCatalogProgram(programId);
    if (program == null) return null;
    return previewResolvedMotion(
      t,
      program,
      trigger: entry.trigger,
      match: entry.match,
    );
  }

  void _playMotion(ResolvedMotion? motion) {
    if (motion == null) return;
    final t = context.tokens;
    final settings = readMotionSettings(context);
    final rate = _slow ? 0.5 : settings.rate;
    final duration = scaleMotionDuration(
      motion.baseDuration,
      reduceMotion: settings.reduceMotion,
      rate: rate,
    );
    _resetTimer?.cancel();
    if (motion.isNone || duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 0;
      setState(() => _active = false);
      return;
    }
    setState(() => _active = true);
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    _controller.forward().whenComplete(() {
      if (!mounted || !_active) return;
      _resetTimer = Timer(t.motion.slow, () {
        if (!mounted) return;
        setState(() => _active = false);
        _controller.value = 0;
      });
    });
  }

  void _switchMode(_PreviewMode mode) {
    if (_mode == mode) return;
    _resetTimer?.cancel();
    _controller
      ..stop()
      ..value = 0;
    setState(() {
      _mode = mode;
      _active = false;
    });
  }

  void _playThemeEntry(MotionTriggerEntry entry) {
    setState(() => _themeEntry = entry);
    final motion = resolveOrDefaultMotion(
      context,
      entry.trigger,
      match: entry.match,
    );
    _playMotion(motion);
  }

  void _toggleCatalogEntry(MotionTriggerEntry entry) {
    if (_catalogEntry?.key == entry.key) {
      _resetTimer?.cancel();
      _controller
        ..stop()
        ..value = 0;
      setState(() {
        _catalogEntry = null;
        _catalogProgramId = null;
        _active = false;
      });
      return;
    }
    final whitelist = motionWhitelistForGlobalEntry(entry);
    final current = resolveOrDefaultMotion(
      context,
      entry.trigger,
      match: entry.match,
    );
    final currentId = current.binding?.programId;
    final programId = currentId != null && whitelist.contains(currentId)
        ? currentId
        : whitelist.first;
    setState(() {
      _catalogEntry = entry;
      _catalogProgramId = programId;
    });
    _playMotion(_catalogMotion(context.tokens, entry, programId));
  }

  void _selectCatalogProgram(MotionTriggerEntry entry, String programId) {
    if (_catalogEntry?.key != entry.key) return;
    setState(() => _catalogProgramId = programId);
    _playMotion(_catalogMotion(context.tokens, entry, programId));
  }

  bool _isThemeOverridden(MotionTriggerEntry entry) {
    final theme = AppThemeScope.of(context);
    if (theme is! PaletteTheme) return false;
    return theme.palette.motionProfile.resolve(
          entry.trigger,
          match: entry.match,
        ) !=
        null;
  }

  ResolvedMotion? _currentMotion(ThemeTokens t) {
    if (_mode == _PreviewMode.theme) {
      return resolveOrDefaultMotion(
        context,
        _themeEntry.trigger,
        match: _themeEntry.match,
      );
    }
    final entry = _catalogEntry;
    final programId = _catalogProgramId;
    if (entry == null || programId == null) return null;
    return _catalogMotion(t, entry, programId);
  }

  Widget _catalogButtons(ThemeTokens t, MotionTriggerEntry entry) {
    final programs = [
      for (final id in motionWhitelistForGlobalEntry(entry))
        if (motionCatalogProgram(id) != null) motionCatalogProgram(id)!,
    ];
    final rows = <Widget>[];
    for (var index = 0; index < programs.length; index += 2) {
      final left = programs[index];
      final right = index + 1 < programs.length ? programs[index + 1] : null;
      if (rows.isNotEmpty) rows.add(SizedBox(height: t.metrics.xs));
      rows.add(
        Row(
          children: [
            Expanded(
              child: PixelButton(
                key: ValueKey('motion-catalog-${entry.key}-${left.id}'),
                label: left.name,
                primary: left.id == _catalogProgramId,
                expanded: true,
                onTap: () => _selectCatalogProgram(entry, left.id),
              ),
            ),
            SizedBox(width: t.metrics.xs),
            Expanded(
              child: right == null
                  ? const SizedBox.shrink()
                  : PixelButton(
                      key: ValueKey('motion-catalog-${entry.key}-${right.id}'),
                      label: right.name,
                      primary: right.id == _catalogProgramId,
                      expanded: true,
                      onTap: () => _selectCatalogProgram(entry, right.id),
                    ),
            ),
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _themeRow(ThemeTokens t, MotionTriggerEntry entry) {
    final motion = resolveOrDefaultMotion(
      context,
      entry.trigger,
      match: entry.match,
    );
    final overridden = _isThemeOverridden(entry);
    return PixelListRow(
      key: ValueKey('motion-theme-${entry.key}'),
      title: entry.label,
      subtitle: '${entry.key} · ${motion.program.name}',
      trailing: overridden ? PixelChip(label: '主题覆盖') : null,
      onTap: () => _playThemeEntry(entry),
    );
  }

  Widget _catalogRow(ThemeTokens t, MotionTriggerEntry entry) {
    final expanded = _catalogEntry?.key == entry.key;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          key: ValueKey('motion-catalog-row-${entry.key}'),
          title: entry.label,
          subtitle: '${entry.key} · ${entry.trigger.driver.label}',
          trailing: PixelIcon(
            expanded ? t.icons.expandMore : t.icons.chevronRight,
            size: t.metrics.icon,
            color: expanded ? t.colors.accent : t.colors.icon,
          ),
          onTap: () => _toggleCatalogEntry(entry),
        ),
        if (expanded) ...[
          SizedBox(height: t.metrics.sm),
          Text('可用动画', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          _catalogButtons(t, entry),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final motion = _currentMotion(t);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final activeKey = _mode == _PreviewMode.theme
        ? _themeEntry.key
        : _catalogEntry?.key;
    final summary = motion == null || activeKey == null
        ? null
        : '$activeKey · ${motion.program.name}';
    final stage = buildMotionPreviewStage(
      t,
      motion,
      animation: _controller,
      active: _active,
    );
    final subtitle = reduced ? '已开启减少动画，预览不播放动效。' : null;
    return PixelPage(
      child: Column(
        children: [
          Padding(
            padding: t.metrics.pagePadding.copyWith(bottom: 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PixelPageHeader(
                  title: '动画预览',
                  showBack: true,
                  subtitle: subtitle,
                ),
                SizedBox(height: t.metrics.lg),
                PixelSegmented(
                  options: [
                    (icon: t.icons.palette, label: '当前主题'),
                    (icon: t.icons.extension, label: '动画目录'),
                  ],
                  selected: _mode.index,
                  onChanged: (index) => _switchMode(_PreviewMode.values[index]),
                ),
                SizedBox(height: t.metrics.lg),
                stage,
                if (summary != null) ...[
                  SizedBox(height: t.metrics.sm),
                  Text(summary, style: t.type.caption),
                ],
                SizedBox(height: t.metrics.md),
                PixelCheckbox(
                  checked: _slow,
                  label: '慢速 0.5×',
                  labelStyle: t.type.label,
                  onChanged: (value) => setState(() => _slow = value),
                ),
                SizedBox(height: t.metrics.md),
              ],
            ),
          ),
          Expanded(
            child: PixelPageList(
              padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
              children: [
                PixelPanel(
                  key: const ValueKey('motion-hero-card'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('英雄动画示例', style: t.type.label),
                                SizedBox(height: t.metrics.xs),
                                Text(
                                  reduced
                                      ? '静态首帧（已开启减少动画）'
                                      : '本地 Lottie 素材 · 跟随主题色',
                                  style: t.type.caption,
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: t.metrics.sm),
                          PixelButton(
                            key: const ValueKey('motion-hero-replay'),
                            label: '重播',
                            compact: true,
                            onTap: reduced
                                ? null
                                : () => setState(() => _heroReplay += 1),
                          ),
                        ],
                      ),
                      SizedBox(height: t.metrics.md),
                      Center(
                        child: PixelHeroMotion(
                          key: ValueKey('motion-hero-demo-$_heroReplay'),
                          asset: 'assets/motion/hero_record.json',
                          size: t.metrics.historyThumb * 2,
                          fallbackIcon: t.icons.animation,
                          semanticLabel: '唱片与声波动画',
                          loop: false,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.md),
                PixelPanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < motionGlobalTriggerEntries.length;
                        index += 1
                      )
                        PixelListTile(
                          last: index == motionGlobalTriggerEntries.length - 1,
                          padding: EdgeInsets.symmetric(
                            horizontal: t.metrics.md,
                            vertical: t.metrics.md - 2,
                          ),
                          child: _mode == _PreviewMode.theme
                              ? _themeRow(t, motionGlobalTriggerEntries[index])
                              : _catalogRow(
                                  t,
                                  motionGlobalTriggerEntries[index],
                                ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
