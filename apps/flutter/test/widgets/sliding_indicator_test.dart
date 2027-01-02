import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

Widget _host({required bool reduceMotion, required Widget child}) {
  return MotionScope(
    reduceMotion: reduceMotion,
    child: AppThemeScope(
      theme: defaultTheme,
      child: AppUiScope(
        slots: AppUiSlots.empty,
        child: MaterialApp(home: Scaffold(body: child)),
      ),
    ),
  );
}

void main() {
  testWidgets('顶部 tab 下划线在选中项之间弹簧滑动', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      _host(
        reduceMotion: false,
        child: StatefulBuilder(
          builder: (context, setState) => PixelTopTabs(
            labels: const ['首页', '视频', '音乐', '工具'],
            selected: selected,
            onChanged: (index) => setState(() => selected = index),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Rect indicator() =>
        tester.getRect(find.byKey(const ValueKey('top-tab-indicator')));
    Rect tab(int index) =>
        tester.getRect(find.byKey(ValueKey('top-tab-$index')));

    final start = indicator();
    expect(start.center.dx, closeTo(tab(0).center.dx, 1));

    await tester.tap(find.byKey(const ValueKey('top-tab-3')));
    await tester.pump();
    // 后帧测量到新位置后才启动弹簧，先让一个空帧过去再采样中间态。
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 30));
    final mid = indicator();
    expect(mid.center.dx, greaterThan(start.center.dx + 1));
    expect(mid.center.dx, lessThan(tab(3).center.dx - 1));

    await tester.pumpAndSettle();
    final end = indicator();
    expect(end.center.dx, closeTo(tab(3).center.dx, 1));
  });

  testWidgets('居中顶部 tab 下划线同样跟随选中项', (tester) async {
    var selected = 1;
    await tester.pumpWidget(
      _host(
        reduceMotion: true,
        child: StatefulBuilder(
          builder: (context, setState) => PixelTopTabs(
            labels: const ['歌单', '榜单', '推荐', '我的', '音乐库'],
            selected: selected,
            centered: true,
            onChanged: (index) => setState(() => selected = index),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Rect indicator() =>
        tester.getRect(find.byKey(const ValueKey('top-tab-indicator')));
    Rect tab(int index) =>
        tester.getRect(find.byKey(ValueKey('top-tab-$index')));
    expect(indicator().center.dx, closeTo(tab(1).center.dx, 1));

    await tester.tap(find.byKey(const ValueKey('top-tab-4')));
    await tester.pumpAndSettle();
    expect(indicator().center.dx, closeTo(tab(4).center.dx, 1));
  });

  testWidgets('分段控件选中块在选项之间弹簧滑动', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      _host(
        reduceMotion: false,
        child: StatefulBuilder(
          builder: (context, setState) => PixelSegmented(
            options: [
              (icon: defaultTheme.tokens.icons.lightMode, label: '日间'),
              (icon: defaultTheme.tokens.icons.brightnessAuto, label: '系统'),
              (icon: defaultTheme.tokens.icons.darkMode, label: '夜间'),
            ],
            selected: selected,
            onChanged: (index) => setState(() => selected = index),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Rect plate() => tester.getRect(find.byKey(const ValueKey('segment-plate')));
    Rect cell(int index) =>
        tester.getRect(find.byKey(ValueKey('segment-$index')));

    final start = plate();
    expect(start.center.dx, closeTo(cell(0).center.dx, 0.5));

    await tester.tap(find.byKey(const ValueKey('segment-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    final mid = plate();
    expect(mid.center.dx, greaterThan(start.center.dx + 0.5));
    expect(mid.center.dx, lessThan(cell(2).center.dx - 0.5));

    await tester.pumpAndSettle();
    final end = plate();
    expect(end.center.dx, closeTo(cell(2).center.dx, 0.5));
    expect(end.width, closeTo(cell(2).width, 0.5));
  });

  testWidgets('减少动画时分段控件选中块直接落位', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      _host(
        reduceMotion: true,
        child: StatefulBuilder(
          builder: (context, setState) => PixelSegmented(
            options: [
              (icon: defaultTheme.tokens.icons.lightMode, label: '日间'),
              (icon: defaultTheme.tokens.icons.brightnessAuto, label: '系统'),
              (icon: defaultTheme.tokens.icons.darkMode, label: '夜间'),
            ],
            selected: selected,
            onChanged: (index) => setState(() => selected = index),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('segment-2')));
    await tester.pump();
    await tester.pump();
    final plate = tester.getRect(find.byKey(const ValueKey('segment-plate')));
    final target = tester.getRect(find.byKey(const ValueKey('segment-2')));
    expect(plate.center.dx, closeTo(target.center.dx, 0.5));
  });
}
