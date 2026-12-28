import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester, {
  required List<String> labels,
  required ValueChanged<String> onSelected,
  ValueChanged<String>? onDragged,
  VoidCallback? onInteractionEnd,
  ValueChanged<String?>? onPressedLabel,
  bool haptics = true,
  String? active,
}) async {
  tester.view.physicalSize = const Size(390, 512);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            body: Align(
              alignment: Alignment.centerRight,
              child: PixelIndexBar(
                labels: labels,
                active: active,
                onSelected: onSelected,
                onDragged: onDragged,
                onInteractionEnd: onInteractionEnd,
                onPressedLabel: onPressedLabel,
                haptics: haptics,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final labels = ['0-9', 'A', 'B', 'C', 'D'];

  testWidgets('点按字母回调选中值，拖动走拖动回调并结束', (tester) async {
    final taps = <String>[];
    final drags = <String>[];
    var ended = 0;
    await _pump(
      tester,
      labels: labels,
      onSelected: taps.add,
      onDragged: drags.add,
      onInteractionEnd: () => ended += 1,
    );

    final bar = find.byType(PixelIndexBar);
    final rect = tester.getRect(bar);

    // 点「B」：两行之间的 40% 位置。
    await tester.tapAt(Offset(rect.center.dx, rect.top + rect.height * 0.4));
    await tester.pumpAndSettle();
    expect(taps, ['B']);
    expect(drags, isEmpty);

    // 从字母 A 拖到字母 D：按下即时定位、途中逐格回调，结束只触发一次。
    ended = 0;
    final start = Offset(rect.center.dx, rect.top + rect.height * 0.2);
    final end = Offset(rect.center.dx, rect.top + rect.height * 0.85);
    final gesture = await tester.startGesture(start);
    await tester.pump();
    expect(taps.last, 'A');
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(drags, contains('D'));
    expect(ended, 1);
  });

  testWidgets('高亮当前分组，拖动时跟手指走', (tester) async {
    await _pump(tester, labels: labels, active: 'B', onSelected: (_) {});
    Color colorOf(String label) =>
        tester.widget<Text>(find.text(label)).style!.color!;
    final t = defaultTheme.tokens;
    expect(colorOf('B'), t.colors.accent);
    expect(colorOf('C'), t.colors.label);

    // 按住 C：高亮临时跟到 C，松手后回到 active。
    final rect = tester.getRect(find.byType(PixelIndexBar));
    final gesture = await tester.startGesture(
      Offset(rect.center.dx, rect.top + rect.height * 0.65),
    );
    await tester.pump();
    expect(colorOf('C'), t.colors.accent);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(colorOf('B'), t.colors.accent);
    expect(colorOf('C'), t.colors.label);
  });

  testWidgets('每跨一格轻震一次，并上报按住的字母', (tester) async {
    final hapticCalls = <String>[];
    final pressed = <String?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            hapticCalls.add('${call.arguments}');
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await _pump(
      tester,
      labels: labels,
      onSelected: (_) {},
      onDragged: (_) {},
      onPressedLabel: pressed.add,
    );

    final rect = tester.getRect(find.byType(PixelIndexBar));
    final gesture = await tester.startGesture(
      Offset(rect.center.dx, rect.top + rect.height * 0.1),
    );
    await tester.pump();
    // 一格格往下拖：0-9 → A → B → C → D。
    for (var step = 1; step <= 4; step += 1) {
      await gesture.moveTo(
        Offset(rect.center.dx, rect.top + rect.height * (0.1 + step * 0.2)),
      );
      await tester.pump();
    }
    await gesture.up();
    await tester.pump();

    expect(pressed, ['0-9', 'A', 'B', 'C', 'D', null]);
    expect(hapticCalls.length, 5);
    expect(hapticCalls.toSet(), {'HapticFeedbackType.selectionClick'});

    // 同一格内来回移动不再多震。
    final second = await tester.startGesture(
      Offset(rect.center.dx, rect.top + rect.height * 0.9),
    );
    await tester.pump();
    await second.moveTo(Offset(rect.center.dx, rect.top + rect.height * 0.85));
    await tester.pump();
    await second.up();
    await tester.pump();
    expect(hapticCalls.length, 6);
  });
}
