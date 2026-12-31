import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/music/widgets/music_tab_cover.dart';
import 'package:chengyu_app/ui/ui.dart';

Future<void> _pumpCover(
  WidgetTester tester, {
  required bool feedPlaying,
  bool reduceMotion = false,
}) async {
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
      child: AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: Center(child: MusicTabCover(feedPlaying: feedPlaying)),
          ),
        ),
      ),
    ),
  );
}

List<double> _barHeights(WidgetTester tester) => [
  for (var i = 0; i < 3; i += 1)
    tester.getSize(find.byKey(ValueKey('music-tab-equalizer-bar-$i'))).height,
];

void main() {
  testWidgets('推荐流播放时封面叠加三条圆角均衡器竖条并居中', (tester) async {
    await _pumpCover(tester, feedPlaying: false);
    expect(find.byKey(const ValueKey('music-tab-equalizer')), findsNothing);

    await _pumpCover(tester, feedPlaying: true);
    final tokens = defaultTheme.tokens;
    final cover = tester.getRect(find.byKey(const ValueKey('music-tab-cover')));
    final equalizer = tester.getRect(
      find.byKey(const ValueKey('music-tab-equalizer')),
    );
    expect(equalizer.center.dx, closeTo(cover.center.dx, 0.01));
    expect(equalizer.center.dy, closeTo(cover.center.dy, 0.01));
    for (var i = 0; i < 3; i += 1) {
      final finder = find.byKey(ValueKey('music-tab-equalizer-bar-$i'));
      expect(finder, findsOneWidget);
      final size = tester.getSize(finder);
      expect(size.width, tokens.soda.tabEqualizerBarWidth);
      expect(
        size.height,
        inInclusiveRange(
          tokens.soda.tabEqualizerMinHeight,
          tokens.soda.tabEqualizerMaxHeight,
        ),
      );
      final box = tester.widget<Container>(finder);
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.color, tokens.soda.tabEqualizerColor);
      expect(
        decoration.borderRadius,
        BorderRadius.circular(tokens.soda.tabEqualizerBarWidth / 2),
      );
    }
  });

  testWidgets('均衡器竖条随周期起伏，减少动画时保持静止', (tester) async {
    await _pumpCover(tester, feedPlaying: true);
    final tokens = defaultTheme.tokens;
    final before = _barHeights(tester);
    await tester.pump(tokens.soda.tabEqualizerPeriod ~/ 4);
    final after = _barHeights(tester);
    expect(
      [for (var i = 0; i < 3; i += 1) (after[i] - before[i]).abs() > 0.5]
          .any((changed) => changed),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpCover(tester, feedPlaying: true, reduceMotion: true);
    final still = _barHeights(tester);
    await tester.pump(tokens.soda.tabEqualizerPeriod * 2);
    expect(_barHeights(tester), still);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
