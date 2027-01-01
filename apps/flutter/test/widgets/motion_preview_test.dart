import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_preview_page.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Future<void> pumpPreview(
    WidgetTester tester, {
    AppTheme? theme,
    bool reduceMotion = false,
    Size size = const Size(390, 3000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final actual =
        theme ??
        PaletteTheme(
          ThemePalette.fromJson({
            ...const DeepseekLightTheme().palette.toJson(),
            'motionEffects': <String, Object>{},
          })!,
        );
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: reduceMotion,
        child: AppThemeScope(
          theme: actual,
          child: const MaterialApp(home: MotionPreviewPage()),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('当前主题列出全部事件并标出主题覆盖', (tester) async {
    final cleanBase = ThemePalette.fromJson({
      ...const DeepseekLightTheme().palette.toJson(),
      'motionEffects': <String, Object>{},
    })!;
    final palette = ThemePalette.fromJson({
      'id': 'preview-theme',
      'name': '预览主题',
      'format': 'chengyu-theme',
      'motionEffects': {
        'itemRemoved': {'effect': 'shatter', 'tier': 'strong'},
      },
    }, base: cleanBase)!;
    await pumpPreview(tester, theme: PaletteTheme(palette));
    await tester.pumpAndSettle();

    for (final event in MotionEvent.values) {
      expect(find.byKey(ValueKey('motion-theme-${event.key}')), findsOneWidget);
    }
    expect(find.text('主题覆盖'), findsOneWidget);
    expect(find.textContaining('itemRemoved · 粉碎 · 强硬'), findsOneWidget);
    expect(find.textContaining('progressUpdate · 进度填充 · 标准'), findsOneWidget);
    expect(find.textContaining('buttonPress · 按压 · 标准'), findsOneWidget);
    expect(find.textContaining('screenTap · 烟花 · 标准'), findsOneWidget);
    expect(find.textContaining('backgroundAmbient · 无动画 · 标准'), findsOneWidget);
    expect(find.textContaining('reorderLift · 抬起 · 标准'), findsOneWidget);
    expect(find.textContaining('selectionToggle · 回弹 · 标准'), findsOneWidget);
    expect(find.textContaining('imageReveal · 淡入淡出 · 标准'), findsOneWidget);
    expect(find.textContaining('reorderSettle · 回弹 · 标准'), findsOneWidget);
    // 事件行左侧不再有三角形播放图标。
    final row = tester.widget<PixelListRow>(
      find.byKey(const ValueKey('motion-theme-itemRemoved')),
    );
    expect(row.icon, isNull);

    expect(find.text('点击事件，按当前主题播放一次。'), findsNothing);
    expect(find.text('已开启减少动画，预览不播放动效。'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('motion-theme-itemRemoved')));
    await tester.pump();
    expect(
      find.textContaining('itemRemoved · shatter · strong'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('顶部标题、示例与慢速固定，只有事件列表滚动', (tester) async {
    await pumpPreview(tester, size: const Size(390, 700));
    await tester.pumpAndSettle();
    final titleBefore = tester.getTopLeft(find.text('动画预览'));
    final slowBefore = tester.getTopLeft(find.text('慢速 0.5×'));
    final rowFinder = find.byKey(const ValueKey('motion-theme-pageEnter'));
    final rowBefore = tester.getTopLeft(rowFinder);

    await tester.drag(rowFinder, const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('动画预览')), titleBefore);
    expect(tester.getTopLeft(find.text('慢速 0.5×')), slowBefore);
    expect(tester.getTopLeft(rowFinder).dy, lessThan(rowBefore.dy));
  });

  testWidgets('示例卡片上下留白一致，慢速复选框下方留出滚动间距', (tester) async {
    await pumpPreview(tester, size: const Size(390, 700));
    await tester.pumpAndSettle();
    final tokens = const DeepseekLightTheme().tokens;
    final panel = tester.getRect(
      find
          .ancestor(of: find.text('示例条目'), matching: find.byType(PixelPanel))
          .first,
    );
    final title = tester.getRect(find.text('示例条目'));
    final subtitle = tester.getRect(find.textContaining('页面进入 · 淡入位移 · 标准'));
    expect(title.top - panel.top, closeTo(panel.bottom - subtitle.bottom, 0.5));

    final checkbox = tester.getRect(find.byType(PixelCheckbox));
    final list = tester.getRect(find.byType(PixelPageList));
    expect(list.top - checkbox.bottom, closeTo(tokens.metrics.md, 0.5));

    final rowFinder = find.byKey(const ValueKey('motion-theme-pageEnter'));
    await tester.drag(rowFinder, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(PixelCheckbox)), checkbox);
    expect(
      tester.getRect(find.byType(PixelPageList)).top,
      closeTo(list.top, 0.5),
    );
  });

  testWidgets('动画库列出全部事件，展开后可切换效果与档位并试播', (tester) async {
    await pumpPreview(tester);
    final tokens = const DeepseekLightTheme().tokens;
    await tester.tap(find.text('动画库'));
    await tester.pumpAndSettle();

    expect(find.text('点击事件展开该事件白名单内的动画效果，选择即可试播。'), findsNothing);
    expect(find.textContaining('点击下方事件展开动画选项'), findsNothing);
    for (final event in MotionEvent.values) {
      expect(
        find.byKey(ValueKey('motion-library-${event.key}')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    expect(find.text('点击下方事件选择动画效果'), findsOneWidget);

    final rowFinder = find.byKey(const ValueKey('motion-library-itemRemoved'));
    final row = tester.widget<PixelListRow>(rowFinder);
    expect(row.icon, isNull);
    PixelIcon arrowIcon() => tester.widget<PixelIcon>(
      find.descendant(of: rowFinder, matching: find.byType(PixelIcon)),
    );
    expect(arrowIcon().icon.data, tokens.icons.chevronRight.data);

    await tester.tap(rowFinder);
    await tester.pump();
    expect(arrowIcon().icon.data, tokens.icons.expandMore.data);
    expect(find.text('档位'), findsOneWidget);
    expect(find.text('预设'), findsNothing);
    expect(find.text('动画效果'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('档位')).dy,
      lessThan(tester.getTopLeft(find.text('动画效果')).dy),
    );

    for (final effect in MotionEvent.itemRemoved.allowedEffects) {
      if (effect == MotionEffectKind.none) continue;
      expect(
        find.byKey(ValueKey('motion-effect-${effect.key}')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('motion-effect-shake')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-fill')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-press')), findsNothing);

    // 三个档位按钮在同一行。
    final tierCenters = [
      for (final tier in MotionTier.values)
        tester.getCenter(find.byKey(ValueKey('motion-tier-${tier.key}'))),
    ];
    expect(tierCenters[1].dy, closeTo(tierCenters[0].dy, 0.5));
    expect(tierCenters[2].dy, closeTo(tierCenters[0].dy, 0.5));

    // 动画效果按钮一行两个。
    final fadeRect = tester.getRect(
      find.byKey(const ValueKey('motion-effect-fade')),
    );
    final slideRect = tester.getRect(
      find.byKey(const ValueKey('motion-effect-slideFade')),
    );
    final scaleRect = tester.getRect(
      find.byKey(const ValueKey('motion-effect-scaleFade')),
    );
    expect(slideRect.top, closeTo(fadeRect.top, 0.5));
    expect(slideRect.left, greaterThan(fadeRect.right));
    expect(scaleRect.top, greaterThan(fadeRect.bottom));
    expect(
      find.textContaining('itemRemoved · sizeFade · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-effect-split')));
    await tester.pump();
    expect(
      find.textContaining('itemRemoved · split · default'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('motion-effect-shatter')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('itemRemoved · shatter · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-tier-strong')));
    await tester.pump();
    expect(
      find.textContaining('itemRemoved · shatter · strong'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('motion-library-pageEnter')));
    await tester.pump();
    expect(
      find.textContaining('pageEnter · slideFade · default'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-shatter')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-shake')), findsNothing);
    PixelIcon collapsedArrow() => tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('motion-library-pageEnter')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(collapsedArrow().icon.data, tokens.icons.expandMore.data);

    await tester.tap(find.byKey(const ValueKey('motion-library-pageEnter')));
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsNothing);
    expect(collapsedArrow().icon.data, tokens.icons.chevronRight.data);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('动画库按事件白名单展开效果，进度条不能选撕开', (tester) async {
    await pumpPreview(tester);
    await tester.tap(find.text('动画库'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('motion-library-progressUpdate')),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-fill')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-runner')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-blocks')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-shake')), findsNothing);
    expect(
      find.textContaining('progressUpdate · fill · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-tier-strong')));
    await tester.pump();
    expect(
      find.textContaining('progressUpdate · fill · strong'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.byKey(const ValueKey('motion-library-buttonPress')));
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-press')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-squish')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-sink')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-fill')), findsNothing);
    expect(
      find.textContaining('buttonPress · press · default'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(
      find.byKey(const ValueKey('motion-library-backgroundAmbient')),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('motion-effect-starfield')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('motion-effect-rain')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-bubbles')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    expect(
      find.textContaining('backgroundAmbient · starfield · default'),
      findsOneWidget,
    );
    // 星点是持续环境动效，不调用 pumpAndSettle；结束前收起并停止 ticker。
    await tester.tap(
      find.byKey(const ValueKey('motion-library-backgroundAmbient')),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-starfield')), findsNothing);
  });

  testWidgets('拖拽抬起与新增事件展示各自白名单效果', (tester) async {
    await pumpPreview(tester);
    await tester.tap(find.text('动画库'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('motion-library-reorderLift')));
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-lift')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-tilt')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-hover')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(
      find.byKey(const ValueKey('motion-library-selectionToggle')),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-pop')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('motion-effect-scaleFade')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.byKey(const ValueKey('motion-library-imageReveal')));
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('motion-effect-scaleFade')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-effect-dissolve')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('屏幕点击事件在动画库只提供烟花与飘雪，并标出粒子参数与默认时长', (tester) async {
    await pumpPreview(tester);
    await tester.tap(find.text('动画库'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('motion-library-screenTap')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('motion-effect-fireworks')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('motion-effect-snow')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-pop')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-none')), findsNothing);
    expect(
      find.textContaining('screenTap · fireworks · default'),
      findsOneWidget,
    );
    expect(find.textContaining('700 ms'), findsOneWidget);
    expect(find.textContaining('count 12 · spread 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('motion-effect-snow')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.takeException(), isNull);
    expect(find.byType(MotionParticleLayer), findsWidgets);
    expect(find.textContaining('screenTap · snow · default'), findsOneWidget);
    expect(find.textContaining('900 ms'), findsOneWidget);
    expect(find.textContaining('count 16 · spread 1.1'), findsOneWidget);

    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('减少动画时预览不播放但仍可展开和切换选项', (tester) async {
    await pumpPreview(tester, reduceMotion: true);
    expect(find.text('已开启减少动画，预览不播放动效。'), findsOneWidget);

    await tester.tap(find.text('动画库'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-library-pageExit')));
    await tester.pump();
    expect(
      find.textContaining('pageExit · slideFade · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-effect-dissolve')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-tier-soft')));
    await tester.pump();
    expect(find.textContaining('pageExit · dissolve · soft'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
