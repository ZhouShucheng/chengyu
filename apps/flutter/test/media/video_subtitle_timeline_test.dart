import 'dart:convert';

import 'package:chengyu_app/capabilities/files/text_decoding.dart';
import 'package:chengyu_app/features/video/session/video_subtitle_timeline.dart';
import 'package:chengyu_app/features/video/session/video_subtitles.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/video_fakes.dart';

void main() {
  test('SRT 解析基础样式并应用延迟 / 速度校准', () {
    final cues = parseSubtitleTimeline('''
1
00:00:01,000 --> 00:00:03,000
<b>你好</b> <i>世界</i>

2
00:00:04,500 --> 00:00:06,000
<u>第二句</u>
''');
    expect(cues, hasLength(2));
    expect(cues.first.text, '你好 世界');
    expect(cues.first.bold, isTrue);
    expect(cues.first.italic, isTrue);
    expect(cues.first.start, const Duration(seconds: 1));
    expect(cues.last.underline, isTrue);

    // 延迟 500ms 后，原本 1s 开始的字幕在 1.5s 出现；速度 2x 时时间轴缩短一半。
    expect(
      activeSubtitleTimeline(
        cues,
        const Duration(milliseconds: 1600),
        delayMs: 500,
      ).single.text,
      '你好 世界',
    );
    expect(
      activeSubtitleTimeline(cues, const Duration(milliseconds: 500)),
      isEmpty,
    );
    expect(
      activeSubtitleTimeline(
        cues,
        const Duration(milliseconds: 1200),
        speed: 2,
      ).single.text,
      '你好 世界',
    );
    expect(
      activeSubtitleTimeline(cues, const Duration(seconds: 2)),
      hasLength(1),
    );
  });

  test('WebVTT 解析标识、NOTE 与多行文本', () {
    final cues = parseSubtitleTimeline('''
WEBVTT

NOTE 注释
忽略内容

cue-1
00:00:02.000 --> 00:00:04.500 align:center
第一行
第二行

00:05.000 --> 00:06.000
Second
''', mimeType: 'text/vtt');
    expect(cues, hasLength(2));
    expect(cues.first.text, '第一行\n第二行');
    expect(cues.first.start, const Duration(seconds: 2));
    expect(cues.last.text, 'Second');
    expect(cues.last.start, const Duration(seconds: 5));
  });

  test('ASS 解析 Format 列、颜色与粗斜体标签', () {
    final cues = parseSubtitleTimeline('''
[Script Info]
Title: Demo

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:01.00,0:00:03.50,Default,,0,0,0,,{\\b1\\i1\\c&HFF0000&}蓝色粗斜体{\\b0}
Dialogue: 0,0:00:04.00,0:00:05.00,Default,,0,0,0,,普通
''', mimeType: 'text/x-ssa');
    expect(cues, hasLength(2));
    expect(cues.first.text, '蓝色粗斜体');
    expect(cues.first.bold, isTrue);
    expect(cues.first.italic, isTrue);
    expect(cues.first.foregroundColor, 0xFF0000FF);
    expect(cues.last.text, '普通');
    expect(cues.last.foregroundColor, isNull);
  });

  test('文本解码：UTF-8 BOM / UTF-16 / Latin-1 / 严格 UTF-8 探测', () {
    final utf8Bom = [0xEF, 0xBB, 0xBF, ...utf8.encode('中文字幕')];
    final decoded = decodeTextPure(utf8Bom);
    expect(decoded.text, '中文字幕');
    expect(decoded.encoding, 'utf-8');

    final le = [0xFF, 0xFE, 0x2D, 0x4E, 0x87, 0x65];
    final decodedLe = decodeTextPure(le);
    expect(decodedLe.text, '中文');
    expect(decodedLe.encoding, 'utf-16le');

    final be = [0xFE, 0xFF, 0x4E, 0x2D, 0x65, 0x87];
    final decodedBe = decodeTextPure(be);
    expect(decodedBe.text, '中文');
    expect(decodedBe.encoding, 'utf-16be');

    final latin = decodeTextPure([0x63, 0x61, 0x66, 0xE9]);
    expect(latin.text, 'café');

    final noBomUtf16 = [0x41, 0x00, 0x42, 0x00, 0x43, 0x00, 0x44, 0x00];
    expect(decodeTextPure(noBomUtf16).text, 'ABCD');
    expect(decodeTextPure(noBomUtf16).encoding, 'utf-16le');
  });

  test('按编码保存字幕并返回解码文本；空内容 / 不支持格式拒绝', () async {
    final files = FakeSubtitleFiles();
    final bytes = <int>[0xFE, 0xFF, ..._utf16be('字幕测试')];
    final mounted = await storeDecodedSubtitleBytes(
      files,
      name: 'demo.srt',
      bytes: bytes,
    );
    expect(mounted, isNotNull);
    expect(mounted!.text, '字幕测试');
    expect(mounted.detectedEncoding, 'utf-16be');
    expect(mounted.label, 'demo');
    expect(utf8.decode(files.written[mounted.path]!), '字幕测试');

    expect(
      await storeDecodedSubtitleBytes(files, name: 'empty.srt', bytes: []),
      isNull,
    );
    expect(
      await storeDecodedSubtitleBytes(
        files,
        name: 'note.txt',
        bytes: utf8.encode('x'),
      ),
      isNull,
    );
    expect(
      await decodeTextBytes(utf8.encode('ok'), encoding: 'auto'),
      isA<DecodedText>(),
    );
  });
}

List<int> _utf16be(String value) {
  final result = <int>[];
  for (final unit in value.codeUnits) {
    result.add((unit >> 8) & 0xFF);
    result.add(unit & 0xFF);
  }
  return result;
}
