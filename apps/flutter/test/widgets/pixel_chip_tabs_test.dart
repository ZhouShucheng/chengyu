import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

List<({ThemeIcon icon, String label})> _options(ThemeTokens tokens) => [
  (icon: tokens.icons.flame, label: '汽水音乐'),
  (icon: tokens.icons.music, label: 'QQ 音乐'),
  (icon: tokens.icons.playlist, label: '网易云音乐'),
  (icon: tokens.icons.public, label: 'B 站'),
  (icon: tokens.icons.public, label: 'YouTube'),
];

const _tabsKey = ValueKey('chip-tabs');

typedef _Builder = Widget Function(BuildContext, int, ValueChanged<int>);

class _Harness extends StatefulWidget {
  const _Harness({required this.builder, this.initialSelected = 0});

  final _Builder builder;
  final int initialSelected;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late int _selected = widget.initialSelected;

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _selected, (value) {
        setState(() => _selected = value);
      });
}

Future<void> _pump(
  WidgetTester tester,
  _Builder builder, {
  int initialSelected = 0,
}) async {
  tester.view.physicalSize = const Size(390, 240);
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
            body: _Harness(builder: builder, initialSelected: initialSelected),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('标签条：放不下时可以横向滑动到最后一个', (tester) async {
    final tokens = defaultTheme.tokens;
    await _pump(
      tester,
      (context, selected, setSelected) => PixelChipTabs(
        key: _tabsKey,
        options: _options(tokens),
        selected: selected,
        onChanged: setSelected,
      ),
    );

    final last = find.text('YouTube');
    expect(last.hitTestable(), findsNothing);

    await tester.drag(find.byKey(_tabsKey), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);

    await tester.tap(last);
    await tester.pumpAndSettle();
    final chips = tester.widgetList<PixelChoiceChip>(
      find.byType(PixelChoiceChip),
    );
    expect(chips.map((chip) => chip.selected).toList(), [
      false,
      false,
      false,
      false,
      true,
    ]);
  });

  testWidgets('标签条：挂载时把选中项滚进视野', (tester) async {
    final tokens = defaultTheme.tokens;
    await _pump(
      tester,
      (context, selected, setSelected) => PixelChipTabs(
        key: _tabsKey,
        options: _options(tokens),
        selected: selected,
        onChanged: setSelected,
      ),
      initialSelected: 4,
    );

    // 默认选中最后一项时会先滚到它，而不是把选中项留在屏幕外。
    expect(find.text('YouTube').hitTestable(), findsOneWidget);
    final chips = tester.widgetList<PixelChoiceChip>(
      find.byType(PixelChoiceChip),
    );
    expect(chips.last.selected, isTrue);
  });

  testWidgets('标签条：点按切换不自己滚动，程序化切换才滚进视野', (tester) async {
    final tokens = defaultTheme.tokens;
    await _pump(
      tester,
      (context, selected, setSelected) => Column(
        children: [
          PixelChipTabs(
            key: _tabsKey,
            options: _options(tokens),
            selected: selected,
            onChanged: setSelected,
          ),
          TextButton(
            key: const ValueKey('jump-last'),
            onPressed: () => setSelected(4),
            child: const Text('jump'),
          ),
        ],
      ),
    );

    double offset() =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;
    expect(offset(), 0);

    await tester.tap(find.text('QQ 音乐'));
    await tester.pumpAndSettle();
    expect(offset(), 0);

    await tester.tap(find.byKey(const ValueKey('jump-last')));
    await tester.pumpAndSettle();
    expect(offset(), greaterThan(0));
    expect(find.text('YouTube').hitTestable(), findsOneWidget);
  });
}
