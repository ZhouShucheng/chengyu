import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  group('交互动画接入护栏', () {
    Iterable<File> dartFiles(String path) =>
        Directory(path)
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'));

    test('功能层与根层禁止绕过统一路由 / 浮层 / 轻提示入口', () {
      final forbidden = <String, RegExp>{
        'showDialog': RegExp(r'\bshowDialog\s*\('),
        'showModalBottomSheet': RegExp(r'\bshowModalBottomSheet\s*\('),
        'showBottomSheet': RegExp(r'\bshowBottomSheet\s*\('),
        'showMenu': RegExp(r'\bshowMenu\s*\('),
        'showGeneralDialog': RegExp(r'\bshowGeneralDialog\s*\('),
        'showCupertinoModalPopup': RegExp(r'\bshowCupertinoModalPopup\s*\('),
        'showCupertinoDialog': RegExp(r'\bshowCupertinoDialog\s*\('),
        'MaterialPageRoute': RegExp(r'\bMaterialPageRoute\s*(?:<[^>]*>)?\s*\('),
        'PageRouteBuilder': RegExp(r'\bPageRouteBuilder\s*(?:<[^>]*>)?\s*\('),
        'SnackBar': RegExp(r'\bSnackBar\s*\('),
        'Hero': RegExp(r'\bHero\s*\('),
      };
      final offenders = <String>[];
      for (final file in [
        ...dartFiles('lib/features'),
        ...dartFiles('lib/app'),
      ]) {
        final source = file.readAsStringSync();
        for (final entry in forbidden.entries) {
          if (entry.value.hasMatch(source)) {
            offenders.add('${file.path}: ${entry.key}');
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason:
            '交互动画必须走统一入口：pixelRoute、showPixelDialog、'
            'showPixelActionSheet / showPixelSheet、showPixelPopover、'
            'showPixelToast；共享元素封面用 PixelSharedThumb；'
            '新增入口请放在 lib/ui/ 并接入对应事件，见 docs/motion.md',
      );
    });

    test('视觉动效只经 PixelMotionVisual 与内置素材清单使用', () {
      final lottieOffenders = <String>[];
      final assetOffenders = <String>[];
      for (final file in dartFiles('lib')) {
        final source = file.readAsStringSync();
        if (!file.path.endsWith('ui/components/pixel_motion_visual.dart') &&
            source.contains('package:lottie/')) {
          lottieOffenders.add('${file.path}: package:lottie');
        }
        if (!file.path.endsWith('ui/motion/model/motion_visual.dart') &&
            source.contains('assets/motion/')) {
          assetOffenders.add('${file.path}: assets/motion/');
        }
      }
      expect(
        lottieOffenders,
        isEmpty,
        reason:
            'Lottie 只能在 PixelMotionVisual 内使用，页面与组件统一通过事件成品'
            '接入主题色、减少动画与失败回退，见 docs/motion.md',
      );
      expect(
        assetOffenders,
        isEmpty,
        reason: '内置动效素材路径只能集中在 MotionVisualKind 清单里',
      );
    });

    test('固定事件都有共享组件或运行时触发，不在页面里靠手写动画补', () {
      String read(String path) => File(path).readAsStringSync();
      final owners = <String, String>{
        'route.enter / route.exit': 'lib/ui/components/pixel_route.dart',
        'surface.open / surface.close': 'lib/ui/components/pixel_dialog.dart',
        'surface.open / close popover': 'lib/ui/components/pixel_popover.dart',
        'theme.change / tab.switch': 'lib/app/app_shell.dart',
        'press': 'lib/ui/primitives/pixel_pressable.dart',
        'selection.change': 'lib/ui/primitives/pixel_controls.dart',
        'item.add / item.remove': 'lib/ui/motion/runtime/motion_replay.dart',
        'action.success / action.fail': 'lib/ui/components/pixel_states.dart',
        'asset.reveal': 'lib/ui/primitives/pixel_display.dart',
        'empty.reveal': 'lib/ui/components/pixel_states.dart',
        'progress.change': 'lib/ui/primitives/pixel_display.dart',
        'loading.loop': 'lib/ui/primitives/pixel_skeleton.dart',
        'ambient': 'lib/ui/primitives/pixel_pattern.dart',
      };
      for (final entry in owners.entries) {
        expect(
          File(entry.value).existsSync(),
          isTrue,
          reason: '${entry.key} 的共享入口不存在：${entry.value}',
        );
        final source = read(entry.value);
        expect(
          source.contains('Motion') || source.contains('motion'),
          isTrue,
          reason: '${entry.key} 的共享入口 ${entry.value} 没有接入动效',
        );
      }
    });

    testWidgets('消息卡按成功 / 失败 / 信息类型触发对应结果事件', (tester) async {
      Future<List<MotionTriggerKind>> triggersFor(PixelMessageKind kind) async {
        await tester.pumpWidget(
          MotionScope(
            reduceMotion: true,
            child: AppThemeScope(
              theme: defaultTheme,
              child: MaterialApp(
                home: Scaffold(
                  body: PixelMessageCard(kind: kind, message: '结果'),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        return tester
            .widgetList<MotionReplay>(find.byType(MotionReplay))
            .map((widget) => widget.trigger)
            .toList();
      }

      expect(
        await triggersFor(PixelMessageKind.success),
        contains(MotionTriggerKind.actionSuccess),
      );
      expect(
        await triggersFor(PixelMessageKind.danger),
        contains(MotionTriggerKind.actionFail),
      );
      expect(
        await triggersFor(PixelMessageKind.info),
        contains(MotionTriggerKind.contentSwap),
      );
    });

    testWidgets('选择标签自带 selection.change，按压控件自带 press', (tester) async {
      await tester.pumpWidget(
        MotionScope(
          reduceMotion: true,
          child: AppThemeScope(
            theme: defaultTheme,
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    PixelChoiceChip(
                      icon: defaultTheme.tokens.icons.check,
                      label: '选项',
                      selected: true,
                      onTap: () {},
                    ),
                    PixelPressable(onTap: () {}, child: const Text('可点')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final replayTriggers = tester
          .widgetList<MotionReplay>(find.byType(MotionReplay))
          .map((widget) => widget.trigger);
      expect(replayTriggers, contains(MotionTriggerKind.selectionChange));
      expect(find.byType(MotionPress), findsWidgets);
    });
  });

  testWidgets('自定义底部面板按 surface.open/close sheet 独立时长播放', (tester) async {
    final baseJson = Map<String, Object?>.from(
      (defaultTheme as PaletteTheme).palette.toJson(),
    );
    baseJson['motionProfile'] = {
      'programs': [
        {
          'id': 'theme.sheetOpen',
          'name': '面板进入',
          'duration': 40,
          'curve': 'linear',
          'layers': [
            {'effect': 'slideFade'},
          ],
        },
        {
          'id': 'theme.sheetClose',
          'name': '面板退出',
          'duration': 160,
          'curve': 'linear',
          'layers': [
            {'effect': 'slideFade'},
          ],
        },
      ],
      'bindings': [
        {
          'trigger': 'surface.open',
          'scope': 'global',
          'match': {'surface': 'sheet'},
          'program': 'theme.sheetOpen',
        },
        {
          'trigger': 'surface.close',
          'scope': 'global',
          'match': {'surface': 'sheet'},
          'program': 'theme.sheetClose',
        },
      ],
    };
    final theme = PaletteTheme(ThemePalette.fromJson(baseJson)!);
    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    showPixelSheet<void>(
      context: hostContext,
      builder: (_) => const SizedBox(height: 120, child: Text('自定义面板')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('自定义面板'), findsOneWidget);

    Navigator.of(hostContext).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('自定义面板'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('自定义面板'), findsNothing);
  });

  testWidgets('底部面板顶部下拉超过阈值后弹簧关闭', (tester) async {
    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    showPixelSheet<void>(
      context: hostContext,
      builder: (_) =>
          const SizedBox(height: 220, child: Center(child: Text('可拖拽面板'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('可拖拽面板'), findsOneWidget);
    final handle = find.byKey(const ValueKey('pixel-sheet-drag-handle'));
    expect(handle, findsOneWidget);
    await tester.drag(handle, const Offset(0, 260));
    await tester.pumpAndSettle();
    expect(find.text('可拖拽面板'), findsNothing);
  });

  testWidgets('OverlayPortal 自定义浮层按 enter/exit 事件播完后再通知退场', (tester) async {
    final baseJson = Map<String, Object?>.from(
      (defaultTheme as PaletteTheme).palette.toJson(),
    );
    baseJson['motionProfile'] = {
      'programs': [
        {
          'id': 'theme.popOpen',
          'name': '气泡进入',
          'duration': 30,
          'curve': 'linear',
          'layers': [
            {'effect': 'fade'},
          ],
        },
        {
          'id': 'theme.popClose',
          'name': '气泡退出',
          'duration': 180,
          'curve': 'linear',
          'layers': [
            {'effect': 'fade'},
          ],
        },
      ],
      'bindings': [
        {
          'trigger': 'surface.open',
          'scope': 'global',
          'match': {'surface': 'popover'},
          'program': 'theme.popOpen',
        },
        {
          'trigger': 'surface.close',
          'scope': 'global',
          'match': {'surface': 'popover'},
          'program': 'theme.popClose',
        },
      ],
    };
    final theme = PaletteTheme(ThemePalette.fromJson(baseJson)!);
    var open = true;
    late StateSetter patch;
    var exited = false;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  patch = setState;
                  return Center(
                    child: MotionSurfaceTransition(
                      open: open,
                      enterTrigger: MotionTriggerKind.surfaceOpen,
                      exitTrigger: MotionTriggerKind.surfaceClose,
                      match: const {'surface': 'popover'},
                      onExited: () => exited = true,
                      child: const Text('气泡内容'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('气泡内容'), findsOneWidget);
    expect(exited, isFalse);

    patch(() => open = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(exited, isFalse);
    await tester.pump(const Duration(milliseconds: 110));
    expect(exited, isTrue);
  });

  testWidgets('pixelRoute 过渡时长跟随主题弹簧名义落位时长', (tester) async {
    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
    final route = pixelRoute<void>(hostContext, (_) => const SizedBox());
    expect(
      motionTransitionDuration(hostContext, MotionTriggerKind.routeEnter),
      motionSpringDuration('standardDefaultSpatial'),
    );
    final transition = route as TransitionRoute<void>;
    expect(
      transition.transitionDuration,
      motionSpringDuration('standardDefaultSpatial'),
    );
    expect(
      transition.reverseTransitionDuration,
      motionSpringDuration('standardDefaultSpatial'),
    );
  });

  testWidgets('共享轴路由：新页横向进入，被覆盖旧页反向错位且保持不透明并在返回时复位', (tester) async {
    late BuildContext homeContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  homeContext = context;
                  return const Center(child: Text('根页面'));
                },
              ),
            ),
          ),
        ),
      ),
    );
    Navigator.of(homeContext).push(
      pixelRoute<void>(
        homeContext,
        (_) => const Scaffold(body: Center(child: Text('第一页'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('第一页'), findsOneWidget);

    final firstContext = tester.element(find.text('第一页'));
    Navigator.of(firstContext).push(
      pixelRoute<void>(
        firstContext,
        (_) => const Scaffold(body: Center(child: Text('第二页'))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));

    // 新页从右侧滑入：位移为正。
    final incoming = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('第二页'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(incoming.any((item) => item.translation.dx > 0.0005), isTrue);

    // 被覆盖的第一页向左错位但保持不透明，避免双层淡入淡出叠加造成闪烁；
    // 透明度只由顶部新页承担。
    final covered = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('第一页'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(covered.any((item) => item.translation.dx < -0.0005), isTrue);
    final coveredBacking = tester.widgetList<ColoredBox>(
      find.ancestor(of: find.text('第一页'), matching: find.byType(ColoredBox)),
    );
    expect(
      coveredBacking.any(
        (item) => item.color == defaultTheme.tokens.colors.page,
      ),
      isTrue,
    );
    final coveredOpacity = tester.widgetList<Opacity>(
      find.ancestor(of: find.text('第一页'), matching: find.byType(Opacity)),
    );
    expect(coveredOpacity.every((item) => item.opacity > 0.99), isTrue);
    final incomingOpacity = tester.widgetList<Opacity>(
      find.ancestor(of: find.text('第二页'), matching: find.byType(Opacity)),
    );
    expect(incomingOpacity.any((item) => item.opacity < 0.99), isTrue);

    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);

    // 返回：第二页向右退出，第一页从左侧回到原位。
    Navigator.of(firstContext).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final outgoing = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('第二页'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(outgoing.any((item) => item.translation.dx > 0.0005), isTrue);
    final returning = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('第一页'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(returning.any((item) => item.translation.dx < -0.0005), isTrue);
    final returningOpacity = tester.widgetList<Opacity>(
      find.ancestor(of: find.text('第一页'), matching: find.byType(Opacity)),
    );
    expect(returningOpacity.every((item) => item.opacity > 0.99), isTrue);
    final outgoingOpacity = tester.widgetList<Opacity>(
      find.ancestor(of: find.text('第二页'), matching: find.byType(Opacity)),
    );
    expect(outgoingOpacity.any((item) => item.opacity < 0.99), isTrue);

    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsNothing);
    expect(find.text('第一页'), findsOneWidget);
    final settled = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('第一页'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(settled.every((item) => item.translation.dx.abs() < 0.0005), isTrue);
  });

  testWidgets('减少动画时共享轴页面直接切换，不位移旧页', (tester) async {
    late BuildContext homeContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  homeContext = context;
                  return const Center(child: Text('根页面'));
                },
              ),
            ),
          ),
        ),
      ),
    );
    Navigator.of(homeContext).push(
      pixelRoute<void>(
        homeContext,
        (_) => const Scaffold(body: Center(child: Text('第一页'))),
      ),
    );
    await tester.pumpAndSettle();
    final firstContext = tester.element(find.text('第一页'));
    Navigator.of(firstContext).push(
      pixelRoute<void>(
        firstContext,
        (_) => const Scaffold(body: Center(child: Text('第二页'))),
      ),
    );
    await tester.pump();
    expect(find.text('第二页'), findsOneWidget);
    final covered = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('第一页'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(covered.every((item) => item.translation.dx.abs() < 0.0005), isTrue);
    final opacities = tester.widgetList<Opacity>(
      find.ancestor(of: find.text('第一页'), matching: find.byType(Opacity)),
    );
    expect(opacities.every((item) => item.opacity > 0.99), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);
  });

  testWidgets('根页面经 pageTransitionsTheme 参与共享轴覆盖与返回复位', (tester) async {
    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            theme: buildMaterialTheme(defaultTheme)
                .copyWith(pageTransitionsTheme: pixelPageTransitionsTheme()),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const Center(child: Text('根页面'));
                },
              ),
            ),
          ),
        ),
      ),
    );
    Navigator.of(hostContext).push(
      pixelRoute<void>(
        hostContext,
        (_) => const Scaffold(body: Center(child: Text('子页面'))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final covered = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('根页面'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(covered.any((item) => item.translation.dx < -0.0005), isTrue);

    await tester.pumpAndSettle();
    expect(find.text('子页面'), findsOneWidget);
    Navigator.of(hostContext).pop();
    await tester.pumpAndSettle();
    expect(find.text('子页面'), findsNothing);
    final settled = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('根页面'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(settled.every((item) => item.translation.dx.abs() < 0.0005), isTrue);
  });

  testWidgets('主题把 route.enter 改为淡入时旧页面不参与共享轴', (tester) async {
    final baseJson = Map<String, Object?>.from(
      (defaultTheme as PaletteTheme).palette.toJson(),
    );
    baseJson['motionProfile'] = {
      'programs': [
        {
          'id': 'theme.fadeIn',
          'name': '淡入',
          'duration': 80,
          'curve': 'linear',
          'layers': [
            {'effect': 'fade'},
          ],
        },
      ],
      'bindings': [
        {
          'trigger': 'route.enter',
          'scope': 'global',
          'program': 'theme.fadeIn',
        },
        {'trigger': 'route.exit', 'scope': 'global', 'program': 'theme.fadeIn'},
      ],
    };
    final theme = PaletteTheme(ThemePalette.fromJson(baseJson)!);
    late BuildContext homeContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  homeContext = context;
                  return const Center(child: Text('根页面'));
                },
              ),
            ),
          ),
        ),
      ),
    );
    Navigator.of(homeContext).push(
      pixelRoute<void>(
        homeContext,
        (_) => const Scaffold(body: Center(child: Text('第一页'))),
      ),
    );
    await tester.pumpAndSettle();
    final firstContext = tester.element(find.text('第一页'));
    Navigator.of(firstContext).push(
      pixelRoute<void>(
        firstContext,
        (_) => const Scaffold(body: Center(child: Text('第二页'))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final coveredTranslations = tester.widgetList<FractionalTranslation>(
      find.ancestor(
        of: find.text('第一页'),
        matching: find.byType(FractionalTranslation),
      ),
    );
    expect(coveredTranslations, isEmpty);
    final coveredOpacities = tester.widgetList<Opacity>(
      find.ancestor(of: find.text('第一页'), matching: find.byType(Opacity)),
    );
    expect(coveredOpacities.every((item) => item.opacity > 0.99), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);
  });

  testWidgets('共享缩略图使用 Hero，减少动画或无封面时退化', (tester) async {
    Future<void> pumpThumb({required bool reduceMotion, String? url}) async {
      await tester.pumpWidget(
        MotionScope(
          reduceMotion: reduceMotion,
          child: AppThemeScope(
            theme: defaultTheme,
            child: MaterialApp(
              home: Scaffold(
                body: PixelSharedThumb(
                  tag: 'cover',
                  url: url,
                  size: 80,
                  placeholder: defaultTheme.tokens.icons.playlist,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpThumb(reduceMotion: false, url: 'https://example.com/cover.png');
    final hero = tester.widget<Hero>(find.byType(Hero));
    expect(hero.tag, 'cover');
    // 共享封面不重播图片入场，避免 Hero 飞行结束重挂定时闪烁。
    expect(tester.widget<PixelThumb>(find.byType(PixelThumb)).reveal, isFalse);

    await pumpThumb(reduceMotion: false, url: '');
    expect(find.byType(Hero), findsNothing);

    await pumpThumb(reduceMotion: true, url: 'https://example.com/cover.png');
    expect(find.byType(Hero), findsNothing);
  });

  testWidgets('PixelSharedThumb 同 tag 跨路由飞行不报错', (tester) async {
    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) {
                    hostContext = context;
                    return const PixelSharedThumb(
                      tag: 'cover',
                      url: 'https://example.com/cover.png',
                      size: 80,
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
    Navigator.of(hostContext).push(
      pixelRoute<void>(
        hostContext,
        (_) => const Scaffold(
          body: Center(
            child: PixelSharedThumb(
              tag: 'cover',
              url: 'https://example.com/cover.png',
              size: 160,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    expect(
      tester.widgetList<Hero>(find.byType(Hero)).map((hero) => hero.tag),
      everyElement('cover'),
    );
    // 飞行中的 shuttle 与两端封面都使用静态图片，不触发 asset.reveal。
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelImage && widget.reveal,
        skipOffstage: false,
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelImage && widget.reveal,
        skipOffstage: false,
      ),
      findsNothing,
    );
  });
}
