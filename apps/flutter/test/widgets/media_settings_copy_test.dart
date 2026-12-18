import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/features/settings/media_settings_panel.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  testWidgets('解析设置只在帮助里保留用法提示', (tester) async {
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(_MemoryFiles()),
      vault: _FakeVault(),
    );
    await store.init();

    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MediaSettingsPanel(store: store),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('默认画质'), findsOneWidget);
    expect(find.text('平台 Cookie'), findsOneWidget);
    expect(find.text('启用第三方解析兜底'), findsOneWidget);

    expect(find.textContaining('按画面短边筛选'), findsNothing);
    expect(find.textContaining('只用于读取公开作品'), findsNothing);
    expect(find.textContaining('默认关闭'), findsNothing);

    final helps = tester
        .widgetList<PixelHelp>(find.byType(PixelHelp))
        .map((help) => help.message)
        .toList();
    expect(helps, hasLength(3));
    expect(helps, contains('解析后默认选中不超过此档的最高画质，可在结果卡中改选；平台没有对应档位时会自动选可用档。'));
    expect(
      helps.any((text) => text.contains('Android Keystore 加密保存，不进日志')),
      isTrue,
    );
    expect(helps.any((text) => text.contains('只作为最后兜底，不自动过验证码')), isTrue);

    store.dispose();
  });

  testWidgets('不支持安全存储时隐藏 Cookie 与第三方兜底录入', (tester) async {
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(_MemoryFiles()),
      vault: const _UnsupportedVault(),
    );
    await store.init();

    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MediaSettingsPanel(store: store),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('平台 Cookie'), findsNothing);
    expect(find.text('启用第三方解析兜底'), findsNothing);
    expect(find.textContaining('当前平台不支持安全存储'), findsOneWidget);
    expect(find.text('默认画质'), findsOneWidget);
    store.dispose();
  });
}

class _UnsupportedVault implements CredentialVault {
  const _UnsupportedVault();

  @override
  bool get supported => false;

  @override
  Future<Map<String, String>> loadAll() async => const {};

  @override
  Future<void> save(String platform, String value) async {}

  @override
  Future<void> remove(String platform) async {}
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

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/settings-copy';

  @override
  Future<String> downloadsDir() async => '/tmp/settings-copy/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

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
