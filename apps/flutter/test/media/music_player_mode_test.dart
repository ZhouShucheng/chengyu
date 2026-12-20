import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';

import '../support/fake_ios_files.dart';

void main() {
  test('听歌模式默认经典，切换后写入本机 JSON 并可重新读取', () async {
    final files = FakeIosFiles();
    final store = JsonMusicPlayerModeStore(files: files);
    expect(await store.load(), isNull);

    final controller = MusicPlayerModeController(store: store);
    addTearDown(controller.dispose);
    expect(controller.mode, MusicPlayerMode.classic);
    expect(controller.isSoda, isFalse);

    await controller.setMode(MusicPlayerMode.soda);
    expect(controller.mode, MusicPlayerMode.soda);
    expect(controller.isSoda, isTrue);
    expect(
      files.files['/library/application-support/music-player-mode.json'],
      contains('soda'),
    );

    final reopened = MusicPlayerModeController(
      store: JsonMusicPlayerModeStore(files: files),
    );
    addTearDown(reopened.dispose);
    await reopened.init();
    expect(reopened.mode, MusicPlayerMode.soda);

    await reopened.setMode(MusicPlayerMode.classic);
    final third = MusicPlayerModeController(
      store: JsonMusicPlayerModeStore(files: files),
    );
    addTearDown(third.dispose);
    await third.init();
    expect(third.mode, MusicPlayerMode.classic);
  });

  test('损坏的模式文件回落经典模式，toggle 双向切换并通知', () async {
    final files = FakeIosFiles();
    files.files['/library/application-support/music-player-mode.json'] = '{bad';
    expect(await JsonMusicPlayerModeStore(files: files).load(), isNull);

    final controller = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(),
    );
    addTearDown(controller.dispose);
    var notifications = 0;
    controller.addListener(() => notifications += 1);
    await controller.toggle();
    expect(controller.mode, MusicPlayerMode.soda);
    await controller.toggle();
    expect(controller.mode, MusicPlayerMode.classic);
    expect(notifications, 2);
  });

  test('模式名称与解析保持兼容', () {
    expect(MusicPlayerMode.classic.label, '经典模式');
    expect(MusicPlayerMode.soda.label, '仿汽水音乐');
    expect(MusicPlayerMode.parse('classic'), MusicPlayerMode.classic);
    expect(MusicPlayerMode.parse('soda'), MusicPlayerMode.soda);
    expect(MusicPlayerMode.parse('仿汽水音乐'), MusicPlayerMode.soda);
    expect(MusicPlayerMode.parse('未知'), isNull);
  });
}
