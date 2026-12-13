import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/capabilities/vault/vault.dart';
import 'package:toolbox_app/features/settings/media_settings.dart';
import 'package:toolbox_app/features/settings/media_settings_panel.dart';
import 'package:toolbox_app/ui/ui.dart';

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

    expect(find.text('画质上限'), findsOneWidget);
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
    expect(helps, contains('平台没有对应档位时会自动降到可用档。'));
    expect(
      helps.any((text) => text.contains('Android Keystore 加密保存，不进日志')),
      isTrue,
    );
    expect(helps.any((text) => text.contains('只作为最后兜底，不自动过验证码')), isTrue);

    store.dispose();
  });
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
