import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/core/media/clip.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/media_clip_dialog.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Future<MediaClip?> Function() pumpOpener(
    WidgetTester tester, {
    required int? durationMs,
    List<MediaAsset>? media,
  }) {
    MediaClip? result;
    var opened = false;
    return () async {
      if (!opened) {
        opened = true;
        await tester.pumpWidget(
          AppThemeScope(
            theme: defaultTheme,
            child: AppUiScope(
              slots: AppUiSlots.empty,
              child: MaterialApp(
                home: Scaffold(
                  body: Builder(
                    builder: (context) => PixelButton(
                      label: '打开片段',
                      onTap: () async {
                        result = await showMediaClipDialog(
                          context,
                          durationMs: durationMs,
                          media:
                              media ??
                              const [
                                MediaAsset(
                                  index: 0,
                                  role: MediaAssetRole.video,
                                  label: '1080P',
                                  fileName: '示例.mp4',
                                ),
                              ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('打开片段'));
        await tester.pumpAndSettle();
      }
      return result;
    };
  }

  Finder field(String key) => find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(TextField),
  );

  testWidgets('弹窗默认覆盖完整时长并返回片段范围', (tester) async {
    final readResult = pumpOpener(tester, durationMs: 137000);
    await readResult();

    expect(find.text('只下载其中一段'), findsOneWidget);
    expect(find.text('视频总长 2:17，填开始和结束的时间：'), findsOneWidget);
    expect(
      tester.widget<TextField>(field('clip-start-minute')).controller!.text,
      '00',
    );
    expect(
      tester.widget<TextField>(field('clip-start-second')).controller!.text,
      '00',
    );
    expect(
      tester.widget<TextField>(field('clip-end-minute')).controller!.text,
      '02',
    );
    expect(
      tester.widget<TextField>(field('clip-end-second')).controller!.text,
      '17',
    );
    expect(find.text('将下载 0:00 ~ 2:17，共 2:17'), findsOneWidget);
    expect(find.text('清晰度：1080P（在卡片上改）'), findsOneWidget);
    expect(find.text('只下载这一段，不用下完整个视频。画质不变，开头可能比填的时间早几秒。'), findsOneWidget);

    await tester.tap(find.widgetWithText(PixelButton, '下载这一段'));
    await tester.pumpAndSettle();
    final result = await readResult();
    expect(result?.startMs, 0);
    expect(result?.endMs, 137000);
  });

  testWidgets('校验时间顺序、总时长、分秒范围并动态更新摘要', (tester) async {
    final readResult = pumpOpener(tester, durationMs: 137000);
    await readResult();

    await tester.enterText(field('clip-end-minute'), '00');
    await tester.enterText(field('clip-end-second'), '00');
    await tester.pump();
    expect(find.text('结束时间要比开始时间晚至少 1 秒'), findsOneWidget);
    expect(
      tester
          .widget<PixelButton>(find.widgetWithText(PixelButton, '下载这一段'))
          .onTap,
      isNull,
    );

    await tester.enterText(field('clip-end-minute'), '03');
    await tester.enterText(field('clip-end-second'), '00');
    await tester.pump();
    expect(find.text('结束时间超过了视频总长 2:17'), findsOneWidget);

    await tester.enterText(field('clip-end-minute'), '01');
    await tester.enterText(field('clip-end-second'), '30');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('clip-start-minute')),
        matching: find.byType(TextField),
      ),
      '00',
    );
    await tester.pump();
    expect(find.text('将下载 0:00 ~ 1:30，共 1:30'), findsOneWidget);

    await tester.enterText(field('clip-start-second'), '99');
    await tester.pump();
    expect(find.text('请填完整开始和结束的时间，分和秒填 0–59'), findsOneWidget);

    await tester.enterText(field('clip-start-second'), '10');
    await tester.pump();
    expect(find.text('将下载 0:10 ~ 1:30，共 1:20'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(await readResult(), isNull);
  });

  testWidgets('超过一小时或时长未知时显示小时输入框', (tester) async {
    await pumpOpener(tester, durationMs: 3725000)();
    expect(find.text('视频总长 1:02:05，填开始和结束的时间：'), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-start-hour')), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-end-hour')), findsOneWidget);
    expect(find.text('时'), findsNWidgets(2));
  });
}
