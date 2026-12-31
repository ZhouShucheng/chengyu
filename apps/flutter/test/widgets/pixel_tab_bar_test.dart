import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const items = [
    PixelTabItem(label: '首页'),
    PixelTabItem(label: '视频'),
    PixelTabItem(label: '音乐'),
    PixelTabItem(label: '工具'),
    PixelTabItem(label: '设置'),
  ];

  Future<void> pumpBar(
    WidgetTester tester, {
    int index = 0,
    List<PixelTabItem> tabItems = items,
    Map<int, Widget> overrides = const {},
    bool overlay = false,
    Color? overlaySelectedColor,
    Color? overlayUnselectedColor,
    ValueChanged<int>? onChanged,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(bottom: 16),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: PixelTabBar(
                  items: tabItems,
                  index: index,
                  onChanged: onChanged ?? (_) {},
                  overrides: overrides,
                  overlay: overlay,
                  overlaySelectedColor: overlaySelectedColor,
                  overlayUnselectedColor: overlayUnselectedColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('汽水式纯文字底栏：52dp 内容高度 + 安全区、5 列等宽无图标', (tester) async {
    await pumpBar(tester);

    final tokens = defaultTheme.tokens;
    final bar = tester.getRect(find.byType(PixelTabBar));
    expect(bar.width, 390);
    expect(bar.height, tokens.metrics.tabBarHeight + 16);

    final labels = ['首页', '视频', '音乐', '工具', '设置'];
    final centers = [
      for (final label in labels) tester.getRect(find.text(label)).center,
    ];
    for (final center in centers) {
      expect(center.dy, closeTo(centers.first.dy, 0.01));
    }
    for (var i = 1; i < centers.length; i += 1) {
      expect(centers[i].dx - centers[i - 1].dx, closeTo(390 / 5, 0.01));
    }
    expect(
      find.descendant(
        of: find.byType(PixelTabBar),
        matching: find.byType(PixelIcon),
      ),
      findsNothing,
    );
  });

  testWidgets('普通底栏透明透出页面背景，不铺面板底色 / 底纹 / 顶边 / 阴影', (tester) async {
    await pumpBar(tester);

    final bar = find.byType(PixelTabBar);
    expect(
      find.descendant(of: bar, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    expect(
      find.descendant(of: bar, matching: find.byType(CustomPaint)),
      findsNothing,
    );
    expect(
      find.descendant(of: bar, matching: find.byType(ColoredBox)),
      findsNothing,
    );
  });

  testWidgets('选中项字号更大、加粗且用主文字色，未选中用次级文字色', (tester) async {
    await pumpBar(tester);
    final tokens = defaultTheme.tokens;

    final selected = tester.widget<Text>(find.text('首页'));
    final unselected = tester.widget<Text>(find.text('视频'));
    expect(selected.style?.fontSize, tokens.tabBar.selectedLabel.fontSize);
    expect(selected.style?.fontWeight, FontWeight.w700);
    expect(selected.style?.color, tokens.colors.text);
    expect(unselected.style?.fontSize, tokens.tabBar.label.fontSize);
    expect(unselected.style?.fontWeight, FontWeight.w600);
    expect(unselected.style?.color, tokens.colors.muted);
    expect(selected.style!.fontSize!, greaterThan(unselected.style!.fontSize!));
  });

  testWidgets('音乐 tab 可带前置封面，与文字同排，整列可点', (tester) async {
    var tapped = -1;
    final withCover = [
      ...items.sublist(0, 2),
      const PixelTabItem(
        label: '音乐',
        leading: SizedBox(key: ValueKey('lead'), width: 22, height: 22),
      ),
      ...items.sublist(3),
    ];
    await pumpBar(tester, tabItems: withCover, onChanged: (v) => tapped = v);

    final lead = tester.getRect(find.byKey(const ValueKey('lead')));
    final music = tester.getRect(find.text('音乐'));
    expect((lead.center.dy - music.center.dy).abs(), lessThan(0.5));
    expect(lead.right, lessThan(music.left));
    expect(
      music.left - lead.right,
      closeTo(defaultTheme.tokens.metrics.tabBarCoverGap, 0.01),
    );

    final bar = tester.getRect(find.byType(PixelTabBar));
    await tester.tapAt(Offset(bar.left + 4, bar.bottom - 16 - 26));
    expect(tapped, 0);
    await tester.tap(find.text('工具'));
    expect(tapped, 3);
  });

  testWidgets('选中视频 / 仿汽水音乐时保留 overrides 播放键覆盖', (tester) async {
    await pumpBar(
      tester,
      overrides: const {
        1: SizedBox(key: ValueKey('play-override'), width: 44, height: 44),
      },
    );
    expect(find.byKey(const ValueKey('play-override')), findsOneWidget);
    expect(find.text('视频'), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('悬浮模式使用传入颜色且排版不变', (tester) async {
    await pumpBar(
      tester,
      overlay: true,
      index: 2,
      overlaySelectedColor: const Color(0xFFFFFFFF),
      overlayUnselectedColor: const Color(0x80FFFFFF),
    );
    final selected = tester.widget<Text>(find.text('音乐'));
    final unselected = tester.widget<Text>(find.text('首页'));
    expect(selected.style?.color, const Color(0xFFFFFFFF));
    expect(unselected.style?.color, const Color(0x80FFFFFF));
    expect(selected.style?.fontWeight, FontWeight.w700);
    expect(unselected.style?.fontWeight, FontWeight.w600);
  });
}
