import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(
  Widget child, {
  bool reduceMotion = false,
  TargetPlatform platform = TargetPlatform.android,
}) {
  return MotionScope(
    reduceMotion: reduceMotion,
    child: AppThemeScope(
      theme: defaultTheme,
      child: MaterialApp(
        theme: ThemeData(platform: platform),
        home: Scaffold(body: child),
      ),
    ),
  );
}

double _translateDy(WidgetTester tester, Finder surfaceFinder) {
  final transform = tester.widget<Transform>(
    find.descendant(of: surfaceFinder, matching: find.byType(Transform)).first,
  );
  return transform.transform.getTranslation().y;
}

void main() {
  testWidgets('内部列表不在顶部时向下滑只滚动列表，不关闭面板', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dismissed = false;
    final controller = ScrollController(initialScrollOffset: 300);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            onDismiss: () => dismissed = true,
            child: SizedBox(
              height: 500,
              child: ListView.builder(
                controller: controller,
                physics: const ClampingScrollPhysics(),
                itemCount: 40,
                itemBuilder: (_, index) =>
                    SizedBox(height: 60, child: Text('条目 $index')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, 180));
    await tester.pumpAndSettle();

    expect(dismissed, isFalse);
    expect(controller.offset, lessThan(300));
    expect(
      _translateDy(tester, find.byType(PixelSheetDragSurface)),
      closeTo(0, 0.5),
    );
  });

  testWidgets('内部列表在顶部时（Clamping）下拉超过阈值关闭，不足阈值回弹', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dismissed = 0;
    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            onDismiss: () => dismissed += 1,
            child: SizedBox(
              height: 500,
              child: ListView.builder(
                physics: const ClampingScrollPhysics(),
                itemCount: 30,
                itemBuilder: (_, index) =>
                    SizedBox(height: 60, child: Text('条目 $index')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 不足阈值（800 * 0.16 = 128）：回弹，不关闭。
    await tester.drag(find.byType(ListView), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(dismissed, 0);
    expect(
      _translateDy(tester, find.byType(PixelSheetDragSurface)),
      closeTo(0, 0.5),
    );

    // 超过阈值：关闭且只回调一次。
    await tester.drag(find.byType(ListView), const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(dismissed, 1);
  });

  testWidgets('内部列表在顶部时（Bouncing）下拉超过阈值关闭', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dismissed = 0;
    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            onDismiss: () => dismissed += 1,
            child: SizedBox(
              height: 500,
              child: ListView.builder(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                itemCount: 30,
                itemBuilder: (_, index) =>
                    SizedBox(height: 60, child: Text('条目 $index')),
              ),
            ),
          ),
        ),
        platform: TargetPlatform.iOS,
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(dismissed, 1);
  });

  testWidgets('双档位 snapPoints：下拉回半开、上拉回全开、快速下甩关闭', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dismissed = 0;
    // 满高 0.85 * 800 = 680，半开 0.50 * 800 = 400，半开位移 = 280。
    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            snapPoints: const [0.5, 0.85],
            onDismiss: () => dismissed += 1,
            child: SizedBox(
              width: double.infinity,
              height: 680,
              child: const ColoredBox(color: Colors.black12),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final surface = find.byType(PixelSheetDragSurface);
    final handle = find.byKey(const ValueKey('pixel-sheet-drag-handle'));
    expect(_translateDy(tester, surface), closeTo(0, 0.5));

    // 慢速下拉 200px：吸附到半开 280px。
    await tester.drag(handle, const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(dismissed, 0);
    expect(_translateDy(tester, surface), closeTo(280, 1.5));

    // 从半开慢速上拉 200px：吸附回全开 0px。
    await tester.drag(handle, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(dismissed, 0);
    expect(_translateDy(tester, surface), closeTo(0, 1.5));

    // 快速下甩：直接关闭。
    await tester.fling(handle, const Offset(0, 120), 1200);
    await tester.pumpAndSettle();
    expect(dismissed, 1);
  });

  testWidgets('initialSnapIndex 支持从半开启动，快速上甩到全开', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            snapPoints: const [0.5, 0.85],
            initialSnapIndex: 0,
            onDismiss: () {},
            child: const SizedBox(width: double.infinity, height: 680),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final surface = find.byType(PixelSheetDragSurface);
    final handle = find.byKey(const ValueKey('pixel-sheet-drag-handle'));
    expect(_translateDy(tester, surface), closeTo(280, 1.5));

    await tester.fling(handle, const Offset(0, -100), 1200);
    await tester.pumpAndSettle();
    expect(_translateDy(tester, surface), closeTo(0, 1.5));
  });

  testWidgets('切换面板移除 snapPoints 时复位位移', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    List<double>? snaps = const [0.5, 0.85];
    late StateSetter patch;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) {
            patch = setState;
            return Align(
              alignment: Alignment.bottomCenter,
              child: PixelSheetDragSurface(
                snapPoints: snaps,
                initialSnapIndex: snaps == null ? null : 0,
                onDismiss: () {},
                child: const SizedBox(width: double.infinity, height: 680),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final surface = find.byType(PixelSheetDragSurface);
    expect(_translateDy(tester, surface), closeTo(280, 1.5));

    patch(() => snaps = null);
    await tester.pumpAndSettle();
    expect(_translateDy(tester, surface), closeTo(0, 0.5));
  });

  testWidgets('减少动画时双档位与关闭直接落位，不残留 ticker', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dismissed = 0;
    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            snapPoints: const [0.5, 0.85],
            onDismiss: () => dismissed += 1,
            child: const SizedBox(width: double.infinity, height: 680),
          ),
        ),
        reduceMotion: true,
      ),
    );
    await tester.pump();
    final surface = find.byType(PixelSheetDragSurface);
    final handle = find.byKey(const ValueKey('pixel-sheet-drag-handle'));

    await tester.drag(handle, const Offset(0, 200));
    await tester.pump();
    expect(dismissed, 0);
    expect(_translateDy(tester, surface), closeTo(280, 1.5));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.fling(handle, const Offset(0, 120), 1200);
    await tester.pump();
    expect(dismissed, 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('横向滚动与 ReorderableListView 重排不误关面板', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dismissed = 0;
    final items = ['A', 'B', 'C', 'D'];
    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            onDismiss: () => dismissed += 1,
            child: SizedBox(
              height: 480,
              child: Column(
                children: [
                  SizedBox(
                    height: 60,
                    child: ListView(
                      key: const ValueKey('sheet-horizontal'),
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (var i = 0; i < 12; i += 1)
                          SizedBox(width: 80, child: Text('标签 $i')),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: items.length,
                      onReorderItem: (oldIndex, newIndex) {
                        final moved = items.removeAt(oldIndex);
                        items.insert(newIndex, moved);
                      },
                      itemBuilder: (context, index) =>
                          ReorderableDragStartListener(
                            key: ValueKey('reorder-$index'),
                            index: index,
                            child: SizedBox(
                              height: 60,
                              child: Text('重排 ${items[index]}'),
                            ),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 横向滑动不触发面板关闭。
    await tester.drag(
      find.byKey(const ValueKey('sheet-horizontal')),
      const Offset(-240, 0),
    );
    await tester.pumpAndSettle();
    expect(dismissed, 0);

    // ReorderableListView 拖拽重排不触发面板关闭。
    await tester.drag(
      find.byKey(const ValueKey('reorder-0')),
      const Offset(0, 150),
    );
    await tester.pumpAndSettle();
    expect(dismissed, 0);
    expect(items.first, 'B');
  });

  testWidgets('showPixelSheet 透传 snapPoints 并支持从顶部下拉关闭', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late BuildContext hostContext;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) {
            hostContext = context;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    showPixelSheet<void>(
      context: hostContext,
      snapPoints: const [0.5, 0.85],
      builder: (_) => const SizedBox(height: 680, child: Text('多档位面板')),
    );
    await tester.pumpAndSettle();
    expect(find.text('多档位面板'), findsOneWidget);

    final handle = find.byKey(const ValueKey('pixel-sheet-drag-handle'));
    final surface = find.byType(PixelSheetDragSurface);
    await tester.drag(handle, const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(find.text('多档位面板'), findsOneWidget);
    expect(_translateDy(tester, surface), closeTo(280, 1.5));

    await tester.fling(handle, const Offset(0, 120), 1200);
    await tester.pumpAndSettle();
    expect(find.text('多档位面板'), findsNothing);
  });

  testWidgets('内容高度小于 snapPoints 最大档时自动折叠为单档位', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var dismissed = 0;
    await tester.pumpWidget(
      _host(
        Align(
          alignment: Alignment.bottomCenter,
          child: PixelSheetDragSurface(
            snapPoints: const [0.5, 0.85],
            onDismiss: () => dismissed += 1,
            child: const SizedBox(width: double.infinity, height: 360),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final handle = find.byKey(const ValueKey('pixel-sheet-drag-handle'));
    final surface = find.byType(PixelSheetDragSurface);

    // 高度 360 < 0.5*800=400，所有停靠点折叠到 0，下拉超过 128 直接关闭。
    await tester.drag(handle, const Offset(0, 180));
    await tester.pumpAndSettle();
    expect(dismissed, 1);
    expect(_translateDy(tester, surface), greaterThan(100));
  });
}
