import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/soda/soda_lyrics.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/soda/$name').readAsStringSync();

void main() {
  test('解析 seo_track 顶层 KRC 歌词为行级时间轴', () {
    final json =
        jsonDecode(_fixture('seo_track_lyrics.json')) as Map<String, dynamic>;
    final lyrics = parseSodaLyrics(json);
    expect(lyrics, isNotNull);
    expect(lyrics!.type, 'krc');
    expect(lyrics.lines, hasLength(4));
    expect(lyrics.lines[0].start, Duration.zero);
    expect(lyrics.lines[0].duration, const Duration(milliseconds: 1500));
    expect(lyrics.lines[0].text, '第一句歌词');
    expect(lyrics.lines[1].start, const Duration(seconds: 2));
    expect(lyrics.lines[1].text, '第二句歌词');
    expect(lyrics.lines[3].start, const Duration(seconds: 6));
    expect(lyrics.lines[3].text, '第四句歌词');
  });

  test('兼容 seo_track.lyric 兜底，无歌词或空正文返回 null', () {
    final nested = parseSodaLyrics({
      'seo_track': {
        'lyric': {
          'type': 'krc',
          'content': '[1000,1000]<0,500,0>嵌<500,500,0>套',
        },
      },
    });
    expect(nested?.lines.single.text, '嵌套');
    expect(nested?.lines.single.start, const Duration(seconds: 1));

    expect(parseSodaLyrics(const {}), isNull);
    expect(
      parseSodaLyrics(const {
        'lyric': {'type': 'krc', 'content': '   '},
      }),
      isNull,
    );
  });

  test('KRC 解析忽略元数据 / 空行 / 非法行，兼容普通 LRC 并按时间排序', () {
    final lyrics = parseSodaKrc('''
[00:01.50]普通 LRC 行
[2000,1000]<0,500,0>K<500,500,0>R<500,0,0>C
not a lyric line
[ti:标题]
[1000,500]<0,100,0>   <100,100,0>
[500,500]<0,100,0>先<100,100,0>行
''');
    expect(lyrics, isNotNull);
    expect(lyrics!.lines.map((line) => line.text), ['先行', '普通 LRC 行', 'KRC']);
    expect(lyrics.lines[0].start, const Duration(milliseconds: 500));
    expect(lyrics.lines[1].start, const Duration(milliseconds: 1500));
    expect(lyrics.lines[2].start, const Duration(seconds: 2));
  });
}
