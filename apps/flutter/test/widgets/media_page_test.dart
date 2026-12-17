import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/parse/parse_engine.dart';
import 'package:toolbox_app/capabilities/vault/vault.dart';
import 'package:toolbox_app/core/media/cancel.dart';
import 'package:toolbox_app/core/media/plan.dart';
import 'package:toolbox_app/features/media/media_page.dart';
import 'package:toolbox_app/features/media/media_result_card.dart';
import 'package:toolbox_app/features/media/media_result_skeleton.dart';
import 'package:toolbox_app/features/settings/media_settings.dart';
import 'package:toolbox_app/ui/ui.dart';

import '../support/fake_ios_files.dart';

const _samplePlan = MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: '示例作品',
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: 'sample.mp4',
      url: 'https://example.com/sample.mp4',
      size: 1024,
    ),
  ],
);

void main() {
  Future<MediaSettingsStore> buildSettings() async {
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(FakeIosFiles()),
      vault: _FakeVault(),
    );
    await store.init();
    return store;
  }

  Future<void> pumpMedia(
    WidgetTester tester, {
    required MediaSettingsStore settings,
    required ParseEngine engine,
    MotionPreset? preset,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        preset: preset,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: MediaPage(settings: settings, engine: engine),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('解析前提示顶部间距收窄，解析中显示轮廓卡并在完成后播放结果动画', (tester) async {
    final settings = await buildSettings();
    final engine = _PendingParseEngine();
    await pumpMedia(tester, settings: settings, engine: engine);

    final list = tester.widget<ListView>(find.byType(ListView).first);
    expect(
      list.padding,
      defaultTheme.tokens.metrics.pagePadding.copyWith(
        top: defaultTheme.tokens.metrics.sm,
      ),
    );
    expect(find.byType(MediaResultSkeleton), findsNothing);

    await tester.enterText(find.byType(TextField), 'https://example.com/v');
    await tester.tap(find.widgetWithText(PixelButton, '解析'));
    await tester.pump();

    expect(find.byKey(const ValueKey('media-result-skeleton')), findsOneWidget);
    expect(find.byType(MediaResultSkeleton), findsOneWidget);
    expect(find.byType(MediaResultCard), findsNothing);
    final pulse = find.descendant(
      of: find.byType(PixelSkeleton),
      matching: find.byType(Opacity),
    );
    final before = tester.widget<Opacity>(pulse.first).opacity;
    await tester.pump(const Duration(milliseconds: 120));
    final after = tester.widget<Opacity>(pulse.first).opacity;
    expect(after, greaterThan(before));

    engine.completer.complete(_samplePlan);
    await tester.pump();
    await tester.pump();

    expect(find.byType(MediaResultSkeleton), findsNothing);
    expect(find.byType(MediaResultCard), findsOneWidget);
    final replay = find.byWidgetPredicate(
      (widget) =>
          widget is MotionReplay &&
          widget.clipOperation == MotionOperation.parseResult,
    );
    expect(replay, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 40));
    expect(
      find.descendant(of: replay, matching: find.byType(FractionalTranslation)),
      findsWidgets,
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('结果卡片动画读取特殊位置里选择的弹入显现', (tester) async {
    final settings = await buildSettings();
    final engine = _PendingParseEngine();
    final base = defaultTheme.tokens.motion;
    final preset = MotionPreset(
      id: 'parse-result-pop',
      name: '结果卡测试',
      colorIndex: 1,
      events: snapshotMotionEvents(base),
      assignments: const {'parseResult': 'builtin-result-pop'},
    );
    await pumpMedia(tester, settings: settings, engine: engine, preset: preset);

    await tester.enterText(find.byType(TextField), 'https://example.com/v');
    await tester.tap(find.widgetWithText(PixelButton, '解析'));
    await tester.pump();
    engine.completer.complete(_samplePlan);
    await tester.pump();
    await tester.pump();

    final replay = find.byWidgetPredicate(
      (widget) =>
          widget is MotionReplay &&
          widget.clipOperation == MotionOperation.parseResult,
    );
    expect(replay, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 40));
    expect(
      find.descendant(of: replay, matching: find.byType(Transform)),
      findsWidgets,
    );
    expect(
      find.descendant(of: replay, matching: find.byType(FractionalTranslation)),
      findsNothing,
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });
}

class _PendingParseEngine implements ParseEngine {
  final Completer<MediaPlan> completer = Completer<MediaPlan>();

  @override
  Future<MediaPlan> resolve(
    String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  }) => completer.future;

  @override
  Future<void> close() async {}
}

class _FakeVault implements CredentialVault {
  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => const {};

  @override
  Future<void> remove(String platform) async {}

  @override
  Future<void> save(String platform, String value) async {}
}
