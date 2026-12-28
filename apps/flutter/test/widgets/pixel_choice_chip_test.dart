import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    AppThemeScope(
      theme: defaultTheme,
      child: AppUiScope(
        slots: AppUiSlots.empty,
        child: MaterialApp(
          home: Scaffold(body: Center(child: child)),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('默认只有前置图标与文案', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      PixelChoiceChip(
        icon: defaultTheme.tokens.icons.music,
        label: '全部音乐',
        selected: true,
        onTap: () => taps += 1,
      ),
    );

    expect(find.text('全部音乐'), findsOneWidget);
    expect(find.byIcon(Icons.music_note), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('全部音乐'));
    expect(taps, 1);
  });

  testWidgets('传 trailing 时尾部多一个图标，用来表示可下拉', (tester) async {
    await _pump(
      tester,
      PixelChoiceChip(
        icon: defaultTheme.tokens.icons.folder,
        label: 'Music',
        selected: true,
        trailing: defaultTheme.tokens.icons.expandMore,
        onTap: () {},
      ),
    );

    expect(find.byIcon(Icons.folder_outlined), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('父级限宽时长文案省略，不限宽时按内容撑开', (tester) async {
    const long = '网易云音乐下载的收藏文件夹里的音频';

    // 无限宽：靠内容撑开，不参与收窄。
    await _pump(
      tester,
      PixelChoiceChip(
        icon: defaultTheme.tokens.icons.folder,
        label: long,
        selected: true,
        trailing: defaultTheme.tokens.icons.expandMore,
        onTap: () {},
      ),
    );
    expect(tester.takeException(), isNull);
    final natural = tester.getSize(find.byType(PixelChoiceChip)).width;

    // 限宽：收窄到边界内并省略，不再溢出。
    await _pump(
      tester,
      SizedBox(
        width: 120,
        height: 40,
        child: Row(
          children: [
            Flexible(
              child: PixelChoiceChip(
                icon: defaultTheme.tokens.icons.folder,
                label: long,
                selected: true,
                trailing: defaultTheme.tokens.icons.expandMore,
                onTap: () {},
              ),
            ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final constrained = tester.getSize(find.byType(PixelChoiceChip)).width;
    expect(constrained, lessThanOrEqualTo(120));
    expect(constrained, lessThan(natural));
  });
}
