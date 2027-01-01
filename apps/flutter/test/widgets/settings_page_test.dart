import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/download/browser_download.dart';
import 'package:chengyu_app/capabilities/download/download_types.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/sync/sync.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/core/bookmarks/bookmarks.dart';
import 'package:chengyu_app/core/home/home_edit_method.dart';
import 'package:chengyu_app/core/home/home_tile.dart';
import 'package:chengyu_app/features/bookmarks/bookmark_store.dart';
import 'package:chengyu_app/features/home/home_layout_store.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_page.dart';
import 'package:chengyu_app/features/settings/account_page.dart';
import 'package:chengyu_app/features/settings/account_store.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/features/settings/media_settings_page.dart';
import 'package:chengyu_app/features/settings/music_settings_page.dart';
import 'package:chengyu_app/features/settings/settings_page.dart';
import 'package:chengyu_app/features/settings/sync_backup_page.dart';
import 'package:chengyu_app/features/themes/motion_preset_page.dart';
import 'package:chengyu_app/features/themes/motion_preview_page.dart';
import 'package:chengyu_app/features/themes/theme_controller.dart';
import 'package:chengyu_app/features/video/pages/video_settings_page.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_scope.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';
import '../support/video_fakes.dart';

void main() {
  Future<
    ({
      ThemeController theme,
      MediaSettingsStore settings,
      AccountStore account,
      AppFiles files,
      HomeLayoutStore homeLayout,
    })
  >
  env({bool signedIn = false, AppFiles? files}) async {
    files ??= _MemoryFiles();
    final theme = ThemeController(files: files);
    await theme.init();
    final vault = _FakeVault();
    final settings = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: vault,
    );
    await settings.init();
    final homeLayout = HomeLayoutStore(
      sink: JsonHomeLayoutSink(files),
      defaults: const [HomeTile(id: 'parse', size: HomeTileSize.wide)],
    );
    await homeLayout.init();
    final bookmarks = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await bookmarks.init();
    final account = AccountStore(
      files: files,
      vault: vault,
      api: _FakeSync(),
      bookmarks: bookmarks,
      settings: settings,
    );
    await account.init();
    await account.setBaseUrl('https://cloud.example.com');
    if (signedIn) {
      await account.login('user@example.com', 'password');
    }
    return (
      theme: theme,
      settings: settings,
      account: account,
      files: files,
      homeLayout: homeLayout,
    );
  }

  Future<void> pumpSettings(
    WidgetTester tester,
    ({
      ThemeController theme,
      MediaSettingsStore settings,
      AccountStore account,
      AppFiles files,
      HomeLayoutStore homeLayout,
    })
    e, {
    Size size = const Size(390, 844),
    BrowserDownloader? browserDownloader,
    PlatformLoginController? platformLogin,
    VideoPrefsController? videoPrefs,
    VideoCollectionStore? videoCollection,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      home: Scaffold(
        body: SettingsPage(
          settings: e.settings,
          theme: e.theme,
          account: e.account,
          homeLayout: e.homeLayout,
          files: e.files,
          browserDownloader: browserDownloader,
          platformLogin: platformLogin,
        ),
      ),
    );
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: videoPrefs == null
            ? app
            : VideoScope(
                prefs: videoPrefs,
                collection:
                    videoCollection ??
                    VideoCollectionStore(sink: MemoryVideoCollectionSink()),
                share: FakeMediaShare(),
                files: e.files,
                child: app,
              ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('未登录点账号弹出登录 / 注册窗口', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    await tester.tap(find.text('账号'));
    await tester.pumpAndSettle();

    expect(find.text('登录 / 注册'), findsOneWidget);
    expect(find.text('服务地址'), findsOneWidget);
    expect(find.text('邀请码'), findsNothing);

    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();
    expect(find.text('邀请码'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('登录成功后直接进入账号子页', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    await tester.tap(find.text('账号'));
    await tester.pumpAndSettle();
    expect(find.text('登录 / 注册'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), 'user@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'password');
    await tester.tap(find.widgetWithText(PixelButton, '登录'));
    await tester.pumpAndSettle();

    expect(e.account.signedIn, isTrue);
    expect(find.byType(AccountPage), findsOneWidget);
    expect(find.text('账号名'), findsOneWidget);
    expect(find.text('绑定邮箱'), findsOneWidget);
    expect(find.text('u**r@example.com'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('已登录点账号直接进入账号子页并可退出', (tester) async {
    final e = await env(signedIn: true);
    await pumpSettings(tester, e);

    await tester.tap(find.text('账号'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountPage), findsOneWidget);
    expect(find.text('账号名'), findsOneWidget);
    expect(find.text('绑定邮箱'), findsOneWidget);
    expect(find.text('绑定电话'), findsOneWidget);
    expect(find.text('修改密码'), findsOneWidget);
    expect(find.text('切换登录'), findsOneWidget);
    expect(find.text('删除账号'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(PixelButton, '退出登录'),
      200,
    );
    await tester.tap(find.widgetWithText(PixelButton, '退出登录'));
    await tester.pumpAndSettle();

    expect(e.account.signedIn, isFalse);
    expect(find.byType(AccountPage), findsNothing);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('删除账号需输入当前密码确认，成功后返回设置页', (tester) async {
    final e = await env(signedIn: true);
    await pumpSettings(tester, e);
    await tester.tap(find.text('账号'));
    await tester.pumpAndSettle();

    final deleteButton = find.widgetWithText(PixelButton, '删除账号');
    await tester.scrollUntilVisible(deleteButton, 200);
    await tester.ensureVisible(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();

    expect(find.text('删除账号后无法恢复，云端书签与同步数据会被一并删除；本机数据不受影响。'), findsOneWidget);
    await tester.tap(find.widgetWithText(PixelButton, '确认删除'));
    await tester.pumpAndSettle();
    expect(find.text('请输入当前密码'), findsOneWidget);
    expect(e.account.signedIn, isTrue);

    await tester.enterText(find.byType(TextField).last, 'wrong-password');
    await tester.tap(find.widgetWithText(PixelButton, '确认删除'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('当前密码不正确')),
      findsOneWidget,
    );
    expect(e.account.signedIn, isTrue);
    expect(find.byType(AccountPage), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.widgetWithText(PixelButton, '确认删除'));
    await tester.pumpAndSettle();
    expect(e.account.signedIn, isFalse);
    expect(find.byType(AccountPage), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('账号项可以逐项修改账号名与电话', (tester) async {
    final e = await env(signedIn: true);
    await pumpSettings(tester, e);

    await tester.tap(find.text('账号'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('账号名'));
    await tester.pumpAndSettle();
    expect(find.text('修改账号名'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '工具用户');
    await tester.tap(find.widgetWithText(PixelButton, '保存'));
    await tester.pumpAndSettle();
    expect(e.account.name, '工具用户');

    await tester.tap(find.text('绑定电话'));
    await tester.pumpAndSettle();
    expect(find.text('修改绑定电话'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '138 0000 0000');
    await tester.tap(find.widgetWithText(PixelButton, '保存'));
    await tester.pumpAndSettle();

    expect(e.account.phone, '13800000000');
    expect(find.text('138******00'), findsOneWidget);
    expect(find.text('修改绑定电话'), findsNothing);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('修改邮箱时要求当前密码', (tester) async {
    final e = await env(signedIn: true);
    await pumpSettings(tester, e);

    await tester.tap(find.text('账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('绑定邮箱'));
    await tester.pumpAndSettle();
    expect(find.text('修改绑定邮箱'), findsOneWidget);
    expect(find.text('当前密码'), findsOneWidget);

    await tester.tap(find.widgetWithText(PixelButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.text('修改邮箱需要输入当前密码'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('同步与备份行进入同步子页', (tester) async {
    final e = await env(signedIn: true);
    await pumpSettings(tester, e);

    await tester.scrollUntilVisible(find.text('同步与备份'), 240);
    await tester.ensureVisible(find.text('同步与备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('同步与备份'));
    await tester.pumpAndSettle();

    expect(find.byType(SyncBackupPage), findsOneWidget);
    expect(find.text('书签同步'), findsOneWidget);
    expect(find.text('平台 Cookie 同步'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('在线推荐行进入在线推荐音源设置页', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    await tester.scrollUntilVisible(find.text('在线推荐'), 240);
    await tester.ensureVisible(find.text('在线推荐'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('在线推荐'));
    await tester.pumpAndSettle();

    expect(find.byType(MusicRecommendationSettingsPage), findsOneWidget);
    expect(find.text('当前使用：本地'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('设置页图标强调色跟随触控行', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    PixelNavRow accountRow() =>
        tester.widget(find.widgetWithText(PixelNavRow, '账号'));
    PixelSectionTitle appearanceTitle() =>
        tester.widget(find.widgetWithText(PixelSectionTitle, '外观'));

    expect(accountRow().accent, isTrue);
    expect(appearanceTitle().accent, isFalse);

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(accountRow().accent, isFalse);
    expect(appearanceTitle().accent, isTrue);

    await tester.tap(find.text('下载'));
    await tester.pumpAndSettle();
    expect(appearanceTitle().accent, isFalse);
    expect(
      tester
          .widget<PixelSectionTitle>(
            find.widgetWithText(PixelSectionTitle, '下载'),
          )
          .accent,
      isTrue,
    );

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('设置页导航行与外观标题左对齐', (tester) async {
    final e = await env();
    await pumpSettings(tester, e, size: const Size(390, 1600));

    Finder iconWith(IconData data) => find.byWidgetPredicate(
      (widget) => widget is PixelIcon && widget.icon.data == data,
    );

    final appearance = tester.getRect(iconWith(Icons.palette_outlined));
    for (final icon in [
      Icons.person_outline,
      Icons.animation,
      Icons.home_outlined,
      Icons.download_outlined,
      Icons.hd_outlined,
      Icons.backup,
      Icons.health_and_safety_outlined,
    ]) {
      expect(tester.getRect(iconWith(icon)).left, appearance.left);
    }

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('账号信息标题用 L3、遮罩完整且箭头同列', (tester) async {
    final e = await env(signedIn: true);
    await pumpSettings(tester, e);

    await tester.tap(find.text('账号'));
    await tester.pumpAndSettle();

    final labelStyle = defaultTheme.tokens.type.label;
    for (final label in ['账号名', '绑定邮箱', '绑定电话', '登录与安全']) {
      expect(
        tester.widget<Text>(find.text(label)).style?.fontSize,
        labelStyle.fontSize,
      );
      expect(
        tester.widget<Text>(find.text(label)).style?.fontWeight,
        labelStyle.fontWeight,
      );
    }

    final email = tester.widget<Text>(find.text('u**r@example.com'));
    expect(email.maxLines, isNull);
    expect(email.overflow, isNot(TextOverflow.ellipsis));

    final chevrons = find.byWidgetPredicate(
      (widget) =>
          widget is PixelIcon && widget.icon.data == Icons.chevron_right,
    );
    expect(chevrons, findsNWidgets(3));
    final rights = [
      for (var index = 0; index < 3; index += 1)
        tester.getRect(chevrons.at(index)).right,
    ];
    expect(rights.toSet(), hasLength(1));

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('UI 动画小节在外观标题上面，动画开关支持跟随系统 / 开启 / 关闭', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    final motionTitle = tester.getRect(
      find.widgetWithText(PixelSectionTitle, 'UI 动画'),
    );
    final appearanceTitle = tester.getRect(
      find.widgetWithText(PixelSectionTitle, '外观'),
    );
    expect(motionTitle.top, lessThan(appearanceTitle.top));
    expect(find.text('动画开关'), findsOneWidget);
    expect(find.text('减少动画'), findsNothing);
    expect(find.text('跟随系统设置'), findsNothing);
    expect(find.text('已手动设置'), findsNothing);

    final switchFinder = find.byKey(const ValueKey('motion-animation-switch'));
    PixelSegmented switchControl() =>
        tester.widget<PixelSegmented>(switchFinder);
    Finder option(String label) =>
        find.descendant(of: switchFinder, matching: find.text(label));

    expect(switchControl().selected, 0);
    expect(e.theme.reduceMotionOverride, isNull);

    await tester.tap(option('关闭'));
    await tester.pumpAndSettle();
    expect(e.theme.reduceMotionOverride, isTrue);
    expect(switchControl().selected, 2);

    await tester.tap(option('开启'));
    await tester.pumpAndSettle();
    expect(e.theme.reduceMotionOverride, isFalse);
    expect(switchControl().selected, 1);

    await tester.tap(option('跟随系统'));
    await tester.pumpAndSettle();
    expect(e.theme.reduceMotionOverride, isNull);
    expect(switchControl().selected, 0);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('自定义动画与动画预览同一行，可进入自定义动画子页', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    final custom = find.widgetWithText(PixelButton, '自定义动画');
    final preview = find.widgetWithText(PixelButton, '动画预览');
    expect(custom, findsOneWidget);
    expect(preview, findsOneWidget);
    expect(
      tester.getCenter(custom).dy,
      closeTo(tester.getCenter(preview).dy, 0.5),
    );
    expect(tester.getCenter(custom).dx, lessThan(tester.getCenter(preview).dx));

    await tester.tap(custom);
    await tester.pumpAndSettle();
    expect(find.byType(MotionPresetPage), findsOneWidget);
    expect(find.text('主题默认'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('motion-preset-chip-builtin-brief')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-preset-chip-builtin-lively')),
      findsOneWidget,
    );

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('UI 动画小节可以打开动画预览并试播事件', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    await tester.tap(find.widgetWithText(PixelButton, '动画预览'));
    await tester.pumpAndSettle();
    expect(find.byType(MotionPreviewPage), findsOneWidget);
    expect(find.text('示例条目'), findsOneWidget);
    expect(find.textContaining('route.enter · 淡入位移'), findsWidgets);

    await tester.tap(find.text('弹窗打开'));
    await tester.pumpAndSettle();
    expect(find.textContaining('surface.open.dialog · 淡入缩放'), findsWidgets);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('切回设置页时强调色重置到第一行', (tester) async {
    final e = await env();
    final active = ValueNotifier(true);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: active,
              builder: (context, value, _) => SettingsPage(
                settings: e.settings,
                theme: e.theme,
                account: e.account,
                homeLayout: e.homeLayout,
                files: e.files,
                active: value,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PixelSectionTitle>(
            find.widgetWithText(PixelSectionTitle, '外观'),
          )
          .accent,
      isTrue,
    );

    active.value = false;
    await tester.pumpAndSettle();
    active.value = true;
    await tester.pumpAndSettle();

    expect(
      tester.widget<PixelNavRow>(find.widgetWithText(PixelNavRow, '账号')).accent,
      isTrue,
    );
    expect(
      tester
          .widget<PixelSectionTitle>(
            find.widgetWithText(PixelSectionTitle, '外观'),
          )
          .accent,
      isFalse,
    );

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('设置页可查看、选择并恢复默认下载目录', (tester) async {
    final e = await env();
    (e.files as _MemoryFiles).pickedFolder = '我的视频/抖音';
    await pumpSettings(tester, e);

    await tester.scrollUntilVisible(find.text('选择文件夹'), 240);
    await tester.ensureVisible(find.text('选择文件夹'));
    await tester.pumpAndSettle();
    expect(find.text('Download/chengyu/'), findsOneWidget);

    await tester.tap(find.text('选择文件夹'));
    await tester.pumpAndSettle();
    expect(e.settings.settings.downloadFolder, '我的视频/抖音');
    expect(find.text('Download/我的视频/抖音/'), findsOneWidget);
    expect(find.textContaining('已保存下载目录'), findsOneWidget);

    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(e.settings.settings.downloadFolder, defaultDownloadFolder);
    expect(find.text('Download/chengyu/'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('浏览器直接保存模式隐藏后台并发与下载目录设置', (tester) async {
    final e = await env();
    await pumpSettings(
      tester,
      e,
      browserDownloader: const _BrowserDownloaderStub(),
    );

    await tester.scrollUntilVisible(find.text('下载'), 240);
    expect(find.text('同时下载任务数，建议 2'), findsNothing);
    expect(find.text('下载目录'), findsNothing);
    expect(find.textContaining('当前平台直接保存文件'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('假 iOS 存储：展示「文件」App 路径并隐藏文件夹选择按钮', (tester) async {
    final e = await env(files: FakeIosFiles());
    await pumpSettings(tester, e);

    await tester.scrollUntilVisible(find.text('下载目录'), 240);
    expect(find.text('「文件」App/chengyu/'), findsOneWidget);
    expect(find.textContaining('Download/'), findsNothing);
    expect(find.text('选择文件夹'), findsNothing);
    expect(find.text('恢复默认'), findsOneWidget);
    expect(find.text('Download/chengyu/'), findsNothing);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('首页编辑三项可多选和全选，但不能全部取消', (tester) async {
    final e = await env();
    await pumpSettings(tester, e, size: const Size(390, 1600));

    PixelButton option(HomeEditMethod method) => tester.widget<PixelButton>(
      find.byKey(ValueKey('home-edit-method-${method.id}')),
    );
    expect(find.widgetWithText(PixelSectionTitle, '首页编辑'), findsOneWidget);
    expect(find.text('首页'), findsNothing);
    expect(find.text('显示图标'), findsOneWidget);
    expect(find.text('下拉编辑'), findsOneWidget);
    expect(find.text('长按编辑'), findsOneWidget);
    expect(option(HomeEditMethod.icon).primary, isTrue);
    expect(option(HomeEditMethod.pull).primary, isFalse);
    expect(option(HomeEditMethod.longPress).primary, isFalse);
    expect(e.homeLayout.editMethods, {HomeEditMethod.icon});

    await tester.tap(find.byKey(const ValueKey('home-edit-method-pull')));
    await tester.pumpAndSettle();
    expect(e.homeLayout.editMethods, {
      HomeEditMethod.icon,
      HomeEditMethod.pull,
    });
    expect(option(HomeEditMethod.pull).primary, isTrue);

    await tester.tap(find.byKey(const ValueKey('home-edit-method-longPress')));
    await tester.pumpAndSettle();
    expect(e.homeLayout.editMethods, {
      HomeEditMethod.icon,
      HomeEditMethod.pull,
      HomeEditMethod.longPress,
    });
    expect(option(HomeEditMethod.longPress).primary, isTrue);

    await tester.tap(find.byKey(const ValueKey('home-edit-method-icon')));
    await tester.pumpAndSettle();
    expect(e.homeLayout.editMethods, {
      HomeEditMethod.pull,
      HomeEditMethod.longPress,
    });
    await tester.tap(find.byKey(const ValueKey('home-edit-method-longPress')));
    await tester.pumpAndSettle();
    expect(e.homeLayout.editMethods, {HomeEditMethod.pull});

    await tester.tap(find.byKey(const ValueKey('home-edit-method-pull')));
    await tester.pumpAndSettle();
    expect(e.homeLayout.editMethods, {HomeEditMethod.pull});
    expect(option(HomeEditMethod.pull).primary, isTrue);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
    e.homeLayout.dispose();
  });

  testWidgets('点解析进入解析子页', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    await tester.scrollUntilVisible(find.text('解析'), 240);
    await tester.tap(find.text('解析'));
    await tester.pumpAndSettle();

    expect(find.byType(MediaSettingsPage), findsOneWidget);
    expect(find.text('默认画质'), findsOneWidget);
    expect(find.text('文件名模板'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('设置页新增音乐入口，点击打开音乐设置子页', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);

    await tester.scrollUntilVisible(find.text('音乐'), 240);
    await tester.ensureVisible(find.text('音乐'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('音乐'));
    await tester.pumpAndSettle();

    expect(find.byType(MusicSettingsPage), findsOneWidget);
    expect(find.text('最近播放'), findsOneWidget);
    expect(find.text('在线缓存'), findsOneWidget);
    expect(find.text('缓存目录'), findsOneWidget);
    expect(find.text('保存数量设置'), findsOneWidget);
    expect(find.text('保存目录'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('设置页在 VideoScope 存在时显示播放器入口并进入子页', (tester) async {
    final e = await env();
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    await pumpSettings(
      tester,
      e,
      videoPrefs: prefs,
      videoCollection: collection,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('settings-video')),
      240,
    );
    expect(find.byKey(const ValueKey('settings-video')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('settings-video')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-video')));
    await tester.pumpAndSettle();
    expect(find.byType(VideoSettingsPage), findsOneWidget);
    expect(find.text('播放模式'), findsOneWidget);
    expect(find.text('字幕字体库'), findsOneWidget);

    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('设置页没有 VideoScope 时不显示播放器入口', (tester) async {
    final e = await env();
    await pumpSettings(tester, e);
    expect(find.byKey(const ValueKey('settings-video')), findsNothing);
    e.account.dispose();
    e.settings.dispose();
    e.theme.dispose();
  });

  testWidgets('设置页新增平台登录管理入口，点击打开平台登录子页', (tester) async {
    final e = await env();
    final controller = PlatformLoginController(
      vault: _FakeVault(),
      providers: const [],
    );
    await controller.init();
    addTearDown(controller.dispose);
    await pumpSettings(tester, e, platformLogin: controller);

    await tester.scrollUntilVisible(find.text('平台登录管理'), 240);
    await tester.ensureVisible(find.text('平台登录管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('平台登录管理'));
    await tester.pumpAndSettle();

    expect(find.byType(PlatformLoginPage), findsOneWidget);
    expect(find.text('全部'), findsOneWidget);
    expect(find.text('解析'), findsOneWidget);
    expect(find.text('音乐'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('platform-cookie-card-douyin')),
      findsOneWidget,
    );
  });
}

class _BrowserDownloaderStub implements BrowserDownloader {
  const _BrowserDownloaderStub();

  @override
  bool get supported => true;

  @override
  Future<BrowserSaveOutcome> saveOrOpen({
    required String fileName,
    String? fetchUrl,
    String? openUrl,
    int? size,
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async => BrowserSaveOutcome.saved;

  @override
  Future<void> saveZip({
    required String fileName,
    required List<BrowserZipItem> items,
    void Function(int done, int total)? onProgress,
    CancelToken? cancel,
  }) async {}

  @override
  Future<void> openUrl(String url) async {}
}

class _FakeSync implements SyncApi {
  @override
  bool get supported => true;

  @override
  bool get cookieSession => false;

  @override
  String get defaultBaseUrl => '';

  @override
  Future<SyncUser?> restoreSession({required String baseUrl}) async => null;

  @override
  Future<SyncSession> login({
    required String baseUrl,
    required String email,
    required String password,
  }) async => SyncSession(
    user: SyncUser(id: 'u1', email: email, scope: 'app'),
    token: 'token-app',
  );

  @override
  Future<SyncSession> register({
    required String baseUrl,
    required String email,
    required String password,
    required String inviteCode,
  }) => login(baseUrl: baseUrl, email: email, password: password);

  @override
  Future<void> logout({required String baseUrl, required String token}) async {}

  @override
  Future<SyncUser> updateProfile({
    required String baseUrl,
    required String token,
    required String name,
    required String email,
    required String phone,
    String? currentPassword,
  }) async => SyncUser(
    id: 'u1',
    email: email,
    name: name.isEmpty ? null : name,
    phone: phone.isEmpty ? null : phone,
    scope: 'app',
  );

  @override
  Future<void> changePassword({
    required String baseUrl,
    required String token,
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<void> deleteAccount({
    required String baseUrl,
    required String token,
    required String currentPassword,
  }) async {
    if (currentPassword != 'password') {
      throw const SyncFailure(
        code: 'UNAUTHORIZED',
        message: '当前密码不正确',
        status: 401,
      );
    }
  }

  @override
  Future<SyncEnvelope> fetchBookmarks({
    required String baseUrl,
    required String token,
  }) async => const SyncEnvelope(rev: 0, updatedAt: 0, data: null);

  @override
  Future<SyncWriteResult> saveBookmarks({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Object data,
  }) async => const SyncWriteResult(rev: 1, updatedAt: 1);

  @override
  Future<SyncEnvelope> fetchCredentials({
    required String baseUrl,
    required String token,
  }) async => const SyncEnvelope(rev: 0, updatedAt: 0, data: null);

  @override
  Future<SyncWriteResult> saveCredentials({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Map<String, String> data,
  }) async => const SyncWriteResult(rev: 1, updatedAt: 1);

  @override
  Future<void> clearCredentials({
    required String baseUrl,
    required String token,
  }) async {}
}

class _FakeVault implements CredentialVault {
  final Map<String, String> values = {};

  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => Map.of(values);

  @override
  Future<void> save(String platform, String value) async {
    values[platform] = value;
  }

  @override
  Future<void> remove(String platform) async {
    values.remove(platform);
  }
}

class _MemoryFiles implements AppFiles, DownloadStorage {
  final Map<String, String> files = {};
  String? pickedFolder;

  @override
  bool get supportsFolderPicker => true;

  @override
  String displayPath(String folder) {
    final normalized = normalizeDownloadFolder(folder);
    return normalized.isEmpty ? 'Download/' : 'Download/$normalized/';
  }

  @override
  Future<String?> pickFolder() async => pickedFolder;

  @override
  Future<String?> prepareWorkspace(String folder) async =>
      '/tmp/settings-page/downloads';

  @override
  Future<String> publish(
    String sourcePath,
    String fileName,
    String folder,
  ) async => 'Download/$fileName';

  @override
  Future<void> cleanupTaskWork(String folder, String taskId) async {}

  @override
  Future<void> cleanupOrphans(String folder, Set<String> keepIds) async {}

  @override
  Future<String> supportDir() async => '/tmp/settings-page';

  @override
  Future<String> downloadsDir() async => '/tmp/settings-page/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    files[path] = base64Encode(bytes);
  }

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}

class _MemoryBookmarkSink implements BookmarkSink {
  BookmarkFolder? root;
  BookmarkSortMode sort = BookmarkSortMode.newest;

  @override
  Future<({BookmarkFolder root, BookmarkSortMode sort})?> load() async {
    final root = this.root;
    return root == null ? null : (root: root, sort: sort);
  }

  @override
  Future<void> save(BookmarkFolder root, BookmarkSortMode sort) async {
    this.root = root;
    this.sort = sort;
  }
}

class _MemoryTrashSink implements BookmarkTrashSink {
  @override
  Future<List<BookmarkTrashEntry>> load() async => const [];

  @override
  Future<void> save(List<BookmarkTrashEntry> entries) async {}
}
