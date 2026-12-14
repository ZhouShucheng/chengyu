import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 动画预览：列出全部事件，点一下按当前主题的配方播放一次。
///
/// 主题作者据此调试 `motionEffects`；可开 0.5× 慢速，页面顶部显示
/// 当前事件解析出的效果、预设、时长与步进帧数。
class MotionPreviewPage extends StatefulWidget {
  const MotionPreviewPage({super.key});

  @override
  State<MotionPreviewPage> createState() => _MotionPreviewPageState();
}

class _MotionPreviewPageState extends State<MotionPreviewPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionEvent _event = MotionEvent.pageEnter;
  bool _slow = false;
  bool _active = false;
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

  void _play(MotionEvent event) {
    final t = context.tokens;
    final recipe = t.motion.recipeFor(event);
    final settings = readMotionSettings(context);
    final rate = _slow ? 0.5 : 1.0;
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: rate,
    );
    _resetTimer?.cancel();
    if (recipe.effect == MotionEffectKind.none || duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 0;
      setState(() {
        _event = event;
        _active = false;
      });
      return;
    }
    setState(() {
      _event = event;
      _active = true;
    });
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    _controller.forward().whenComplete(() {
      if (!mounted || !event.isExit) return;
      _resetTimer = Timer(t.motion.slow, () {
        if (!mounted) return;
        setState(() => _active = false);
        _controller.value = 0;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final recipe = t.motion.recipeFor(_event);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final summary = [
      _event.key,
      recipe.effect.key,
      recipe.preset.key,
      '${recipe.duration.inMilliseconds} ms',
      if (recipe.steps != null) '${recipe.steps} 帧',
      if (!_event.wired) '未接入',
    ].join(' · ');

    Widget stage = PixelPanel(
      child: PixelListRow(
        icon: t.icons.animation,
        iconColor: t.colors.accent,
        title: '示例条目',
        subtitle:
            '${_event.label} · ${recipe.effect.label} · ${recipe.preset.label}',
      ),
    );
    if (_active) {
      stage = AnimatedBuilder(
        animation: _controller,
        child: stage,
        builder: (context, child) {
          final raw = _event.isExit ? 1 - _controller.value : _controller.value;
          return buildMotionEffect(recipe, recipe.progress(raw), child!);
        },
      );
    }

    return PixelPage(
      child: PixelPageList(
        children: [
          PixelPageHeader(
            title: '动画预览',
            showBack: true,
            subtitle: reduced ? '已开启减少动画，预览不播放动效。' : '点击事件，按当前主题播放一次。',
          ),
          SizedBox(height: t.metrics.lg),
          stage,
          SizedBox(height: t.metrics.sm),
          Text(summary, style: t.type.caption),
          SizedBox(height: t.metrics.md),
          PixelCheckbox(
            checked: _slow,
            label: '慢速 0.5×',
            labelStyle: t.type.label,
            onChanged: (value) => setState(() => _slow = value),
          ),
          SizedBox(height: t.metrics.lg),
          PixelPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (
                  var index = 0;
                  index < MotionEvent.values.length;
                  index += 1
                )
                  PixelListTile(
                    last: index == MotionEvent.values.length - 1,
                    child: PixelListRow(
                      icon: t.icons.play,
                      iconColor: t.colors.icon,
                      title: MotionEvent.values[index].label,
                      subtitle: MotionEvent.values[index].wired
                          ? MotionEvent.values[index].key
                          : '${MotionEvent.values[index].key} · 未接入',
                      onTap: () => _play(MotionEvent.values[index]),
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
