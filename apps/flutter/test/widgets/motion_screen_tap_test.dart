import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Future<void> pumpHost(
    WidgetTester tester, {
    Widget? home,
    bool reduceMotion = false,
    MotionPreset? preset,
    AppTheme theme = const DeepseekLightTheme(),
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: reduceMotion,
        preset: preset,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: (context, child) =>
                MotionScreenTapLayer(child: child ?? const SizedBox.shrink()),
            home:
                home ??
                const Scaffold(
                  body: SizedBox.expand(key: ValueKey('tap-area')),
                ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder burstFinder() => find.byWidgetPredicate(
    (widget) =>
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>).value.startsWith(
          'motion-screen-tap-effect-',
        ),
  );

  List<MotionParticleLayer> particleLayers(WidgetTester tester) => tester
      .widgetList<MotionParticleLayer>(find.byType(MotionParticleLayer))
      .toList();

  testWidgets('屏幕点击默认在点击位置播放一次烟花，拖动与长按不触发', (tester) async {
    await pumpHost(tester);
    const point = Offset(120, 300);
    await tester.tapAt(point);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('motion-screen-tap-0')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('motion-screen-tap-effect-0')),
      findsOneWidget,
    );
    final layers = particleLayers(tester);
    expect(layers, hasLength(1));
    expect(layers.single.recipe.effect, MotionEffectKind.fireworks);
    expect(layers.single.recipe.event, MotionEvent.screenTap);
    expect(layers.single.origin, point);
    expect(layers.single.progress, inExclusiveRange(0, 1));

    // 一次性播放完自动移除。
    await tester.pumpAndSettle();
    expect(burstFinder(), findsNothing);
    expect(find.byType(MotionParticleLayer), findsNothing);

    // 拖动超过阈值不触发。
    final drag = await tester.startGesture(const Offset(80, 200));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(burstFinder(), findsNothing);

    // 长按超过阈值不触发。
    final holdPointer = TestPointer(7);
    await tester.sendEventToBinding(holdPointer.down(const Offset(100, 300)));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.sendEventToBinding(
      holdPointer.up(timeStamp: const Duration(milliseconds: 700)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(burstFinder(), findsNothing);

    // 再次点击会重播新的烟花。
    await tester.tapAt(const Offset(220, 420));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(burstFinder(), findsOneWidget);
    expect(particleLayers(tester).single.origin, const Offset(220, 420));
    await tester.pumpAndSettle();
    expect(burstFinder(), findsNothing);
  });

  testWidgets('主题可把屏幕点击改为飘雪或关闭，减少动画时不播放', (tester) async {
    final snowTheme = PaletteTheme(
      ThemePalette.fromJson({
        ...const DeepseekLightTheme().palette.toJson(),
        'id': 'tap-snow',
        'name': '点击飘雪',
        'format': 'chengyu-theme',
        'motionEffects': {
          'screenTap': {
            'effect': 'snow',
            'tier': 'strong',
            'params': {'count': 20, 'spread': 1.2},
          },
        },
      })!,
    );
    await pumpHost(tester, theme: snowTheme);
    await tester.tapAt(const Offset(160, 260));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final snow = particleLayers(tester).single;
    expect(snow.recipe.effect, MotionEffectKind.snow);
    expect(snow.recipe.param('count', 0), 20);
    expect(snow.origin, const Offset(160, 260));
    await tester.pumpAndSettle();
    expect(burstFinder(), findsNothing);

    final offTheme = PaletteTheme(
      ThemePalette.fromJson({
        ...const DeepseekLightTheme().palette.toJson(),
        'id': 'tap-off',
        'name': '点击关闭',
        'format': 'chengyu-theme',
        'motionEffects': {
          'screenTap': {'effect': 'none'},
        },
      })!,
    );
    await pumpHost(tester, theme: offTheme);
    await tester.tapAt(const Offset(160, 260));
    await tester.pump(const Duration(milliseconds: 100));
    expect(burstFinder(), findsNothing);
    expect(find.byType(MotionParticleLayer), findsNothing);

    await pumpHost(tester, reduceMotion: true);
    await tester.tapAt(const Offset(160, 260));
    await tester.pump(const Duration(milliseconds: 100));
    expect(burstFinder(), findsNothing);
    expect(find.byType(MotionParticleLayer), findsNothing);
  });

  testWidgets('点击覆盖新路由与弹层', (tester) async {
    await pumpHost(
      tester,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: PixelButton(
              key: const ValueKey('open-second'),
              label: '打开下页',
              onTap: () => Navigator.of(context).push(
                pixelRoute<void>(
                  context,
                  (_) => const Scaffold(
                    body: Center(
                      child: Text('第二页', key: ValueKey('second-page')),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-second')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('second-page')), findsOneWidget);
    // 路由转场期间可能已经触发过屏幕点击，等待全部结束。
    await tester.tap(find.byKey(const ValueKey('second-page')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(burstFinder(), findsOneWidget);
    final layers = particleLayers(tester);
    expect(layers.last.recipe.effect, MotionEffectKind.fireworks);
    await tester.pumpAndSettle();
  });

  testWidgets('推荐源点击默认飘雪、优先于全局烟花，覆盖层不被顶部裁切', (tester) async {
    var tapped = 0;
    await pumpHost(
      tester,
      home: Scaffold(
        body: Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ClipRect(
                key: const ValueKey('clipped-header'),
                child: SizedBox(
                  width: 160,
                  height: 32,
                  child: Center(
                    child: MotionTapFeedback(
                      operation: MotionOperation.recommendSourceTap,
                      onTap: () => tapped += 1,
                      child: const Text('推荐源', key: ValueKey('source-label')),
                    ),
                  ),
                ),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 120,
              child: Center(child: Text('空白处', key: ValueKey('blank-area'))),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('source-label')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tapped, 1);
    expect(burstFinder(), findsNothing);
    var layers = particleLayers(tester);
    expect(layers, hasLength(1));
    expect(layers.single.recipe.effect, MotionEffectKind.snow);
    // 粒子层渲染在 Overlay 的独立渲染子树中，不属于头部 ClipRect 的渲染子节点。
    bool renderDescendsFrom(RenderObject node, RenderObject ancestor) {
      for (
        RenderObject? current = node;
        current != null;
        current = current.parent
      ) {
        if (current == ancestor) return true;
      }
      return false;
    }

    expect(
      renderDescendsFrom(
        tester.renderObject(find.byType(MotionParticleLayer)),
        tester.renderObject(find.byKey(const ValueKey('clipped-header'))),
      ),
      isFalse,
    );
    expect(
      find.ancestor(
        of: find.byType(MotionParticleLayer),
        matching: find.byType(OverlayPortal),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(find.byType(MotionParticleLayer), findsNothing);

    // 其他位置点击仍播放全局烟花。
    final other = tester.getCenter(find.byKey(const ValueKey('blank-area')));
    await tester.tapAt(other);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(burstFinder(), findsOneWidget);
    layers = particleLayers(tester);
    expect(layers, hasLength(1));
    expect(layers.single.recipe.effect, MotionEffectKind.fireworks);
    expect(layers.single.origin, other);
    await tester.pumpAndSettle();
  });

  testWidgets('推荐源点击可配置烟花回弹与无动效，减少动画时不播放', (tester) async {
    final base = const DeepseekLightTheme().tokens.motion;
    final events = snapshotMotionEvents(base);
    MotionPreset presetWith(String clipId) => MotionPreset(
      id: 'tap-config',
      name: '点击配置',
      colorIndex: 1,
      events: events,
      assignments: {'recommendSourceTap': clipId},
    );
    var tapped = 0;
    Widget home() => Scaffold(
      body: Center(
        child: MotionTapFeedback(
          operation: MotionOperation.recommendSourceTap,
          onTap: () => tapped += 1,
          child: const Text('推荐源', key: ValueKey('source-label')),
        ),
      ),
    );

    await pumpHost(
      tester,
      home: home(),
      preset: presetWith('builtin-tap-fireworks-pop'),
    );
    await tester.tap(find.byKey(const ValueKey('source-label')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tapped, 1);
    expect(burstFinder(), findsNothing);
    expect(
      particleLayers(tester).single.recipe.effect,
      MotionEffectKind.fireworks,
    );
    await tester.pumpAndSettle();

    await pumpHost(
      tester,
      home: home(),
      preset: presetWith('builtin-tap-snow-pop'),
    );
    await tester.tap(find.byKey(const ValueKey('source-label')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(particleLayers(tester).single.recipe.effect, MotionEffectKind.snow);
    final transform = tester.widget<Transform>(
      find.descendant(
        of: find.byType(MotionTapFeedback),
        matching: find.byType(Transform),
      ),
    );
    expect(transform.transform.storage[0], greaterThan(1));
    await tester.pumpAndSettle();
    expect(find.byType(MotionParticleLayer), findsNothing);

    await pumpHost(
      tester,
      home: home(),
      preset: presetWith('builtin-tap-none'),
    );
    final before = tapped;
    await tester.tap(find.byKey(const ValueKey('source-label')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tapped, before + 1);
    expect(find.byType(MotionParticleLayer), findsNothing);
    expect(burstFinder(), findsNothing);
    await tester.pumpAndSettle();

    await pumpHost(tester, home: home(), reduceMotion: true);
    await tester.tap(find.byKey(const ValueKey('source-label')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tapped, before + 2);
    expect(find.byType(MotionParticleLayer), findsNothing);
    expect(burstFinder(), findsNothing);
  });
}
