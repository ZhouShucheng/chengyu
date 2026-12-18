import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Future<BuildContext> pumpHost(
    WidgetTester tester, {
    AppTheme theme = const DeepseekLightTheme(),
    bool reduceMotion = false,
  }) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: reduceMotion,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                captured = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    return captured;
  }

  testWidgets('页面转场读取主题配方并支持分别设置进出时长', (tester) async {
    final context = await pumpHost(tester);
    final route = pixelRoute<void>(
      context,
      (_) => const SizedBox(),
    ) as TransitionRoute<void>;
    expect(route.transitionDuration, const Duration(milliseconds: 180));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 150));

    final palette = ThemePalette.fromJson({
      'id': 'custom',
      'name': '自定义',
      'format': 'chengyu-theme',
      'motionEffects': {
        'pageEnter': {'duration': 420},
        'pageExit': {'duration': 90},
      },
    }, base: const DeepseekLightTheme().palette)!;
    final context2 = await pumpHost(tester, theme: PaletteTheme(palette));
    final custom = pixelRoute<void>(
      context2,
      (_) => const SizedBox(),
    ) as TransitionRoute<void>;
    expect(custom.transitionDuration, const Duration(milliseconds: 420));
    expect(custom.reverseTransitionDuration, const Duration(milliseconds: 90));
  });

  testWidgets('减少动画时页面转场时长为 0', (tester) async {
    final context = await pumpHost(tester, reduceMotion: true);
    final route = pixelRoute<void>(
      context,
      (_) => const SizedBox(),
    ) as TransitionRoute<void>;
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
  });

  testWidgets('删除项按 itemRemoved 配方退场后通知页面移除', (tester) async {
    var done = false;
    final exitTheme = PaletteTheme(
      ThemePalette.fromJson({
        ...const DeepseekLightTheme().palette.toJson(),
        'motionEffects': {
          'itemRemoved': {'effect': 'sizeFade'},
        },
      })!,
    );
    await tester.pumpWidget(
      AppThemeScope(
        theme: exitTheme,
        child: MaterialApp(
          home: Scaffold(
            body: PixelMotionExit(
              onDone: () => done = true,
              child: const SizedBox(height: 40, child: Text('待删除行')),
            ),
          ),
        ),
      ),
    );
    expect(find.text('待删除行'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    expect(done, isFalse);
    final opacity = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(opacity.opacity, inExclusiveRange(0, 1));

    await tester.pumpAndSettle();
    expect(done, isTrue);
  });

  testWidgets('减少动画时删除立即完成，不播放过渡', (tester) async {
    var done = false;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: PixelMotionExit(
                onDone: () => done = true,
                child: const SizedBox(height: 40, child: Text('待删除行')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(find.byType(Opacity), findsNothing);
  });

  testWidgets('MotionReplay 在触发值变化时重播，空闲时不包效果', (tester) async {
    final trigger = ValueNotifier<int>(0);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<int>(
                valueListenable: trigger,
                builder: (context, value, _) => MotionReplay(
                  event: MotionEvent.tabSwitch,
                  trigger: value,
                  child: const Text('页面'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('页面'), findsOneWidget);
    trigger.value = 1;
    await tester.pumpAndSettle();
    expect(find.text('页面'), findsOneWidget);
    trigger.dispose();
  });

  testWidgets('抽屉式动作表转场读取 sheetOpen / sheetClose 配方', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'sheet',
      'name': '动作表',
      'format': 'chengyu-theme',
      'motionEffects': {
        'sheetOpen': {'duration': 360},
        'sheetClose': {'duration': 80},
      },
    }, base: const DeepseekLightTheme().palette)!;
    final observer = _RouteObserver();
    await tester.pumpWidget(
      AppThemeScope(
        theme: PaletteTheme(palette),
        child: MaterialApp(
          navigatorObservers: [observer],
          home: Scaffold(
            body: Builder(
              builder: (context) => PixelButton(
                label: '更多',
                onTap: () => showPixelActionSheet<String>(
                  context: context,
                  actions: [
                    PixelSheetAction(
                      icon: context.tokens.icons.check,
                      label: '确定',
                      value: 'ok',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('更多'));
    await tester.pump();
    final route = observer.pushed as TransitionRoute<String>;
    expect(route.transitionDuration, const Duration(milliseconds: 360));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 80));
    await tester.pumpAndSettle();
    expect(find.text('确定'), findsOneWidget);
  });

  testWidgets('全部效果渲染不抛异常', (tester) async {
    for (final effect in MotionEffectKind.values) {
      if (effect == MotionEffectKind.none) continue;
      final recipe = MotionRecipe(
        event: MotionEvent.itemRemoved,
        effect: effect,
        tier: MotionTier.standard,
        duration: const Duration(milliseconds: 120),
        curve: Curves.linear,
        params: motionTierParams(effect, MotionTier.standard),
      );
      await tester.pumpWidget(
        AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: buildMotionEffect(
                  recipe,
                  0.5,
                  const SizedBox(width: 120, height: 48, child: Text('块')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('轻提示按 toastShow 配方出现并在停留后自动消失', (tester) async {
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => PixelButton(
                label: '提示',
                onTap: () => showPixelToast(context, '已保存'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('提示'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('已保存'), findsOneWidget);
    final opacity = tester.widget<Opacity>(
      find.ancestor(of: find.text('已保存'), matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, inExclusiveRange(0, 1));

    await tester.pumpAndSettle();
    expect(find.text('已保存'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();
    expect(find.text('已保存'), findsNothing);
  });

  testWidgets('进度条填充读取 progressUpdate 配方并平滑过渡新数值', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'progress',
      'name': '进度',
      'format': 'chengyu-theme',
      'motionEffects': {
        'progressUpdate': {'duration': 400},
      },
    }, base: const DeepseekLightTheme().palette)!;
    final value = ValueNotifier<double>(0.25);
    await tester.pumpWidget(
      AppThemeScope(
        theme: PaletteTheme(palette),
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 200,
                child: ValueListenableBuilder<double>(
                  valueListenable: value,
                  builder: (context, current, _) =>
                      PixelProgressBar(value: current),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    FractionallySizedBox bar() => tester.widget<FractionallySizedBox>(
      find.descendant(
        of: find.byType(PixelProgressBar),
        matching: find.byType(FractionallySizedBox),
      ),
    );
    expect(bar().widthFactor, closeTo(0.25, 1e-6));

    value.value = 0.75;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final mid = bar().widthFactor!;
    expect(mid, greaterThan(0.25));
    expect(mid, lessThan(0.75));
    await tester.pump(const Duration(milliseconds: 400));
    expect(bar().widthFactor, closeTo(0.75, 1e-6));
    value.dispose();
  });

  testWidgets('减少动画时进度条直接跳到新数值', (tester) async {
    final value = ValueNotifier<double>(0.25);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 200,
                  child: ValueListenableBuilder<double>(
                    valueListenable: value,
                    builder: (context, current, _) =>
                        PixelProgressBar(value: current),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    value.value = 0.75;
    await tester.pump();
    final box = tester.widget<FractionallySizedBox>(
      find.descendant(
        of: find.byType(PixelProgressBar),
        matching: find.byType(FractionallySizedBox),
      ),
    );
    expect(box.widthFactor, closeTo(0.75, 1e-6));
    value.dispose();
  });

  testWidgets('按钮按压走 buttonPress 配方：按下缩放，松开复位', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'press',
      'name': '按压',
      'format': 'chengyu-theme',
      'motionEffects': {
        'buttonPress': {'effect': 'press', 'tier': 'strong'},
      },
    }, base: const DeepseekLightTheme().palette)!;
    Widget host(bool pressed) => AppThemeScope(
      theme: PaletteTheme(palette),
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: MotionPress(
              pressed: pressed,
              child: const SizedBox(
                width: 120,
                height: 40,
                child: Center(child: Text('按一下')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(host(false));
    await tester.pump();
    Transform scaleTransform() => tester.widget<Transform>(
      find.descendant(
        of: find.byType(MotionPress),
        matching: find.byType(Transform),
      ),
    );
    expect(scaleTransform().transform.storage[0], closeTo(1, 1e-6));

    await tester.pumpWidget(host(true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(scaleTransform().transform.storage[0], lessThan(1));

    await tester.pumpWidget(host(false));
    await tester.pumpAndSettle();
    expect(scaleTransform().transform.storage[0], closeTo(1, 1e-6));

    // PixelButton 也接入同一按压组件。
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(
          home: Scaffold(
            body: PixelButton(label: '开始', onTap: () {}),
          ),
        ),
      ),
    );
    expect(find.byType(MotionPress), findsOneWidget);
  });

  testWidgets('撕开 / 粉碎进度方向：1 完整，0 消失', (tester) async {
    for (final effect in [MotionEffectKind.split, MotionEffectKind.shatter]) {
      final recipe = MotionRecipe(
        event: MotionEvent.pageExit,
        effect: effect,
        tier: MotionTier.standard,
        duration: const Duration(milliseconds: 120),
        curve: Curves.linear,
        params: motionTierParams(effect, MotionTier.standard),
      );
      Future<void> pumpAt(double value) async {
        await tester.pumpWidget(
          AppThemeScope(
            theme: const DeepseekLightTheme(),
            child: MaterialApp(
              home: Scaffold(
                body: buildMotionEffect(
                  recipe,
                  value,
                  const SizedBox(width: 120, height: 48, child: Text('块')),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      await pumpAt(1);
      expect(find.text('块'), findsWidgets);
      if (effect == MotionEffectKind.split) {
        expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
      } else {
        expect(find.byType(Opacity), findsNothing);
      }

      await pumpAt(0);
      if (effect == MotionEffectKind.split) {
        expect(tester.widget<Opacity>(find.byType(Opacity).first).opacity, 0);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('勾选切换走 selectionToggle 的 pop 回弹', (tester) async {
    var checked = false;
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => PixelCheckbox(
                checked: checked,
                label: '选项',
                onChanged: (value) => setState(() => checked = value),
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is MotionReplay &&
            widget.event == MotionEvent.selectionToggle,
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('选项'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    Transform scaled() => tester.widget<Transform>(
      find.descendant(
        of: find.byType(PixelCheckbox),
        matching: find.byType(Transform),
      ),
    );
    expect(scaled().transform.storage[0], greaterThan(1));
    await tester.pumpAndSettle();
    expect(scaled().transform.storage[0], closeTo(1, 1e-6));
  });

  testWidgets('backgroundAmbient 可切换雨滴与光点效果', (tester) async {
    for (final entry in {
      MotionEffectKind.rain: PixelRain,
      MotionEffectKind.bubbles: PixelBubbles,
    }.entries) {
      final palette = ThemePalette.fromJson({
        'id': 'ambient-${entry.key.key}',
        'name': '环境',
        'format': 'chengyu-theme',
        'backgroundMotion': {
          'stars': 24,
          'colors': ['#FFFFFF', '#5CF8FF'],
        },
        'motionEffects': {
          'backgroundAmbient': {'effect': entry.key.key},
        },
      }, base: const DeepseekLightTheme().palette)!;
      await tester.pumpWidget(
        MotionScope(
          reduceMotion: true,
          child: AppThemeScope(
            theme: PaletteTheme(palette),
            child: const MaterialApp(
              home: Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [CheckerBackground()],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(entry.value), findsOneWidget);
    }
  });

  test('倍速换算：半速时长翻倍，减少动画为 0', () {
    const base = Duration(milliseconds: 200);
    expect(scaleMotionDuration(base, reduceMotion: false), base);
    expect(
      scaleMotionDuration(base, reduceMotion: false, rate: 0.5),
      const Duration(milliseconds: 400),
    );
    expect(
      scaleMotionDuration(base, reduceMotion: true, rate: 0.5),
      Duration.zero,
    );
  });
}

class _RouteObserver extends NavigatorObserver {
  Route<dynamic>? pushed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed = route;
    super.didPush(route, previousRoute);
  }
}
