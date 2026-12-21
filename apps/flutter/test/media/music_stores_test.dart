import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';

import '../support/fake_ios_files.dart';

void main() {
  test('音乐播放进度按来源 key 持久化到本机 JSON，可重新读取与清除', () async {
    final files = FakeIosFiles();
    final store = JsonMusicProgressStore(files: files);
    await store.save(
      'file:/downloads/a.m4a',
      const Duration(seconds: 12),
      const Duration(minutes: 3),
    );
    await store.save(
      'contentUri:content://media/audio/1',
      const Duration(seconds: 35),
      const Duration(minutes: 2),
    );

    final reopened = JsonMusicProgressStore(files: files);
    expect(
      await reopened.load('file:/downloads/a.m4a'),
      const Duration(seconds: 12),
    );
    expect(
      await reopened.load('contentUri:content://media/audio/1'),
      const Duration(seconds: 35),
    );
    expect(await reopened.load('file:/missing.m4a'), isNull);

    await reopened.clear('file:/downloads/a.m4a');
    final afterClear = JsonMusicProgressStore(files: files);
    expect(await afterClear.load('file:/downloads/a.m4a'), isNull);
    expect(
      await afterClear.load('contentUri:content://media/audio/1'),
      const Duration(seconds: 35),
    );
    expect(
      files.files.containsKey(
        '/library/application-support/music-progress.json',
      ),
      isTrue,
    );
  });

  test('损坏的进度文件被当作没有记录', () async {
    final files = FakeIosFiles();
    files.files['/library/application-support/music-progress.json'] = '{bad';
    final store = JsonMusicProgressStore(files: files);
    expect(await store.load('file:/a.m4a'), isNull);
  });

  test('会话快照保存队列、位置、模式与随机前顺序并可恢复', () async {
    final files = FakeIosFiles();
    final store = JsonMusicSessionStore(files: files);
    final queue = [
      const MusicTrack(
        title: '第一首',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者',
      ),
      const MusicTrack(
        title: '第二首',
        location: DownloadLocation.contentUri(
          'content://media/external/audio/media/2',
        ),
      ),
    ];
    await store.save(
      MusicSessionSnapshot(
        queue: queue,
        index: 1,
        position: const Duration(seconds: 42),
        speed: 1.5,
        repeatMode: MusicRepeatMode.all,
        shuffle: true,
        originalQueue: queue,
        originalIndex: 0,
      ),
    );

    final reopened = JsonMusicSessionStore(files: files);
    final snapshot = await reopened.load();
    expect(snapshot, isNotNull);
    expect(snapshot!.queue.map((track) => track.title), ['第一首', '第二首']);
    expect(snapshot.queue[1].location.kind, DownloadLocationKind.contentUri);
    expect(snapshot.index, 1);
    expect(snapshot.position, const Duration(seconds: 42));
    expect(snapshot.speed, 1.5);
    expect(snapshot.repeatMode, MusicRepeatMode.all);
    expect(snapshot.shuffle, isTrue);
    expect(snapshot.originalQueue?.length, 2);
    expect(snapshot.originalIndex, 0);

    await reopened.clear();
    final cleared = JsonMusicSessionStore(files: files);
    expect(await cleared.load(), isNull);
  });

  test('曲目模型回退文件名与未知作者，并支持 JSON 往返', () {
    const track = MusicTrack(
      title: '',
      location: DownloadLocation.file('/tmp/示例作品_音频.m4a'),
      fileName: '示例作品_音频.m4a',
    );
    expect(track.displayTitle, '示例作品_音频');
    expect(track.displayArtist, '未知作者');
    expect(track.artistAlbumLine, '未知作者');
    expect(track.progressKey, 'file:/tmp/示例作品_音频.m4a');
    final restored = MusicTrack.fromJson(track.toJson());
    expect(restored.displayTitle, '示例作品_音频');
    expect(restored.location.value, '/tmp/示例作品_音频.m4a');
    expect(restored, track);

    const tagged = MusicTrack(
      title: '有专辑',
      location: DownloadLocation.file('/tmp/b.m4a'),
      artist: '歌手',
      album: '专辑',
    );
    expect(tagged.artistAlbumLine, '歌手 · 专辑');
    expect(MusicTrack.fromJson(tagged.toJson()).album, '专辑');
    expect(tagged.copyWith(artist: '新歌手').artistAlbumLine, '新歌手 · 专辑');
  });
}
