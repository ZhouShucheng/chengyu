import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:chengyu_app/capabilities/network/system_proxy.dart';
import 'package:chengyu_app/capabilities/video_remote/aes_ctr.dart';
import 'package:chengyu_app/capabilities/video_remote/video_remote.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:flutter_test/flutter_test.dart';

const List<int> _keyBytes = [
  0x00,
  0x11,
  0x22,
  0x33,
  0x44,
  0x55,
  0x66,
  0x77,
  0x88,
  0x99,
  0xaa,
  0xbb,
  0xcc,
  0xdd,
  0xee,
  0xff,
];
const String _keyHex = '00112233445566778899aabbccddeeff';

Uint8List _box(String type, List<int> payload) {
  final out = BytesBuilder();
  final size = 8 + payload.length;
  out.add([
    (size >> 24) & 0xff,
    (size >> 16) & 0xff,
    (size >> 8) & 0xff,
    size & 0xff,
  ]);
  out.add(type.codeUnits);
  out.add(payload);
  return out.takeBytes();
}

List<int> _u32Bytes(int value) => [
  (value >> 24) & 0xff,
  (value >> 16) & 0xff,
  (value >> 8) & 0xff,
  value & 0xff,
];

Uint8List _concat(List<List<int>> parts) {
  final out = BytesBuilder();
  for (final part in parts) {
    out.add(part);
  }
  return out.takeBytes();
}

Uint8List _sampleEntry({
  required bool audio,
  required String format,
  required int readonlyIvSize,
  required bool protected,
}) {
  final headerSize = audio ? 28 : 78;
  final fixed = Uint8List(headerSize);
  if (!audio) {
    // 视觉 SampleEntry：宽高在固定头偏移 24 / 26。
    fixed[24] = 0x02;
    fixed[25] = 0x82; // 642
    fixed[26] = 0x01;
    fixed[27] = 0x68; // 360
  }
  final tenc = _box('tenc', [
    0, 0, 0, 0, // version + flags
    0, 0, // reserved + crypt/skip
    protected ? 1 : 0,
    readonlyIvSize,
    ...List<int>.filled(16, 0),
  ]);
  final sinf = _box(
    'sinf',
    _concat([
      _box('frma', format.codeUnits),
      _box('schm', [0, 0, 0, 0, ...'cenc'.codeUnits, 0, 0, 0, 1]),
      _box('schi', tenc),
    ]),
  );
  final codecBox = audio
      ? _box('esds', List<int>.filled(20, 0))
      : _box('hvcC', [1, 1, 0x60, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x5a]);
  return _box(
    protected ? (audio ? 'enca' : 'encv') : (audio ? 'mp4a' : format),
    _concat([fixed, codecBox, if (protected) sinf]),
  );
}

class _ProgressiveFixture {
  _ProgressiveFixture({
    required this.bytes,
    required this.plainBytes,
    required this.sampleCount,
    required this.sampleSize,
    required this.dataStart,
  });

  final Uint8List bytes;
  final Uint8List plainBytes;
  final int sampleCount;
  final int sampleSize;
  final int dataStart;
}

_ProgressiveFixture _buildProgressiveFixture({
  int sampleCount = 30,
  int sampleSize = 64,
}) {
  final ivs = [
    for (var i = 0; i < sampleCount; i++) [1, 2, 3, 4, 5, 6, 7, (i + 8) & 0xff],
  ];
  final plainSamples = [
    for (var i = 0; i < sampleCount; i++)
      Uint8List.fromList(
        List<int>.generate(sampleSize, (j) => (i * 31 + j * 7) & 0xff),
      ),
  ];
  final encryptedSamples = [
    for (var i = 0; i < sampleCount; i++)
      Aes128Ctr(
        Uint8List.fromList(_keyBytes),
        Uint8List.fromList(ivs[i]),
      ).process(plainSamples[i]),
  ];
  final entry = _sampleEntry(
    audio: false,
    format: 'hvc1',
    readonlyIvSize: 8,
    protected: true,
  );
  final stsd = _box(
    'stsd',
    _concat([
      [0, 0, 0, 0, 0, 0, 0, 1],
      entry,
    ]),
  );
  final stts = _box(
    'stts',
    _concat([
      [0, 0, 0, 0, 0, 0, 0, 1],
      _u32Bytes(sampleCount),
      _u32Bytes(1000),
    ]),
  );
  final stsz = _box(
    'stsz',
    _concat([
      [0, 0, 0, 0],
      _u32Bytes(0),
      _u32Bytes(sampleCount),
      for (var i = 0; i < sampleCount; i++) _u32Bytes(sampleSize),
    ]),
  );
  final stsc = _box(
    'stsc',
    _concat([
      [0, 0, 0, 0, 0, 0, 0, 1],
      [..._u32Bytes(1), ..._u32Bytes(sampleCount), ..._u32Bytes(1)],
    ]),
  );
  final senc = _box(
    'senc',
    _concat([
      [0, 0, 0, 0, ..._u32Bytes(sampleCount)],
      for (final iv in ivs) iv,
    ]),
  );
  Uint8List buildMoov(List<int> offsets) {
    final stco = _box(
      'stco',
      _concat([
        [0, 0, 0, 0, ..._u32Bytes(offsets.length)],
        for (final offset in offsets) _u32Bytes(offset),
      ]),
    );
    final stbl = _box('stbl', _concat([stsd, stts, stsz, stsc, stco, senc]));
    final hdlr = _box(
      'hdlr',
      _concat([
        [0, 0, 0, 0, 0, 0, 0, 0],
        'vide'.codeUnits,
        List<int>.filled(12, 0),
      ]),
    );
    final mdhd = _box(
      'mdhd',
      _concat([
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        _u32Bytes(1000),
        _u32Bytes(sampleCount * 1000),
        [0, 0, 0, 0],
      ]),
    );
    final mdia = _box('mdia', _concat([mdhd, hdlr, _box('minf', stbl)]));
    final tkhdPayload = Uint8List(84);
    tkhdPayload.setRange(12, 16, _u32Bytes(1));
    final trak = _box('trak', _concat([_box('tkhd', tkhdPayload), mdia]));
    return _box('moov', trak);
  }

  final placeholderOffsets = List<int>.filled(sampleCount, 0);
  final initialMoov = buildMoov(placeholderOffsets);
  final ftyp = _box('ftyp', [
    ...'isom'.codeUnits,
    0,
    0,
    0,
    0,
    ...'isom'.codeUnits,
  ]);
  final dataStart = ftyp.length + initialMoov.length + 8;
  final offsets = [
    for (var i = 0; i < sampleCount; i++) dataStart + i * sampleSize,
  ];
  final moov = buildMoov(offsets);
  final encrypted = _concat(encryptedSamples);
  final bytes = _concat([ftyp, moov, _box('mdat', encrypted)]);
  final patchedMoov = Uint8List.fromList(moov);
  final patched = _replaceOnce(
    patchedMoov,
    [...'encv'.codeUnits],
    [...'hvc1'.codeUnits],
  );
  expect(patched, isTrue);
  final plain = _concat([
    ftyp,
    patchedMoov,
    _box('mdat', _concat(plainSamples)),
  ]);
  return _ProgressiveFixture(
    bytes: bytes,
    plainBytes: plain,
    sampleCount: sampleCount,
    sampleSize: sampleSize,
    dataStart: dataStart,
  );
}

bool _replaceOnce(Uint8List data, List<int> from, List<int> to) {
  for (var i = 0; i <= data.length - from.length; i++) {
    var match = true;
    for (var j = 0; j < from.length; j++) {
      if (data[i + j] != from[j]) {
        match = false;
        break;
      }
    }
    if (!match) continue;
    data.setRange(i, i + to.length, to);
    return true;
  }
  return false;
}

class _FragmentFixture {
  _FragmentFixture({
    required this.bytes,
    required this.plainBytes,
    required this.moovEnd,
    required this.sidxOffset,
    required this.sidxSize,
  });

  final Uint8List bytes;
  final Uint8List plainBytes;
  final int moovEnd;
  final int sidxOffset;
  final int sidxSize;
}

_FragmentFixture _buildFragmentFixture({
  bool audio = false,
  int sampleTimeMs = 1000,
}) {
  final entry = _sampleEntry(
    audio: audio,
    format: audio ? 'mp4a' : 'hvc1',
    readonlyIvSize: 8,
    protected: true,
  );
  final stsd = _box(
    'stsd',
    _concat([
      [0, 0, 0, 0, 0, 0, 0, 1],
      entry,
    ]),
  );
  final stbl = _box('stbl', stsd);
  final hdlr = _box(
    'hdlr',
    _concat([
      [0, 0, 0, 0, 0, 0, 0, 0],
      audio ? 'soun'.codeUnits : 'vide'.codeUnits,
      List<int>.filled(12, 0),
    ]),
  );
  final mdhd = _box(
    'mdhd',
    _concat([
      [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      _u32Bytes(1000),
      _u32Bytes(30000),
      [0, 0, 0, 0],
    ]),
  );
  final mdia = _box('mdia', _concat([mdhd, hdlr, _box('minf', stbl)]));
  final tkhdPayload = Uint8List(84);
  tkhdPayload.setRange(12, 16, _u32Bytes(audio ? 2 : 1));
  final trak = _box('trak', _concat([_box('tkhd', tkhdPayload), mdia]));
  final mvex = _box('mvex', const []);
  final moov = _box('moov', _concat([trak, mvex]));
  final ftyp = _box('ftyp', [
    ...'isom'.codeUnits,
    0,
    0,
    0,
    0,
    ...'isom'.codeUnits,
  ]);

  final plainSample = Uint8List.fromList(
    List<int>.generate(96, (i) => (audio ? 0x40 : 0x10) + i),
  );
  final iv = [9, 8, 7, 6, 5, 4, 3, 2];
  final encryptedSample = Aes128Ctr(
    Uint8List.fromList(_keyBytes),
    Uint8List.fromList(iv),
  ).process(plainSample);

  Uint8List buildMoof(int dataOffset) {
    final mfhd = _box('mfhd', [0, 0, 0, 0, 0, 0, 0, 1]);
    final tfhd = _box(
      'tfhd',
      _concat([
        [0, 0, 0x02, 0], // default-base-is-moof
        _u32Bytes(audio ? 2 : 1),
      ]),
    );
    final tfdt = _box(
      'tfdt',
      _concat([
        [0, 0, 0, 0],
        _u32Bytes(0),
      ]),
    );
    final trun = _box(
      'trun',
      _concat([
        [0, 0, 0x03, 0x01], // data-offset + sample-duration + sample-size
        _u32Bytes(1),
        _u32Bytes(dataOffset),
        _u32Bytes(sampleTimeMs),
        _u32Bytes(encryptedSample.length),
      ]),
    );
    final senc = _box(
      'senc',
      _concat([
        [0, 0, 0, 0],
        _u32Bytes(1),
        iv,
      ]),
    );
    final traf = _box('traf', _concat([tfhd, tfdt, trun, senc]));
    return _box('moof', _concat([mfhd, traf]));
  }

  final tempMoof = buildMoof(0);
  final moofSize = tempMoof.length;
  final dataOffset = moofSize + 8;
  final moof = buildMoof(dataOffset);
  final mdat = _box('mdat', encryptedSample);
  final fragment = _concat([moof, mdat]);
  final sidx = _box(
    'sidx',
    _concat([
      [0, 0, 0, 0],
      _u32Bytes(1), // reference_ID
      _u32Bytes(1000), // timescale
      _u32Bytes(0), // earliest_presentation_time
      _u32Bytes(0), // first_offset
      [0, 0], // reserved
      [0, 1], // reference_count
      _concat([
        _u32Bytes(fragment.length), // reference_size (SAP=1? 0)
        _u32Bytes(sampleTimeMs),
        _u32Bytes(0x90000000),
      ]),
    ]),
  );
  final bytes = _concat([ftyp, moov, sidx, fragment]);
  final patchedMoov = Uint8List.fromList(moov);
  final patched = _replaceOnce(
    patchedMoov,
    [...(audio ? 'enca' : 'encv').codeUnits],
    [...(audio ? 'mp4a' : 'hvc1').codeUnits],
  );
  expect(patched, isTrue);
  final plainMdat = _box('mdat', plainSample);
  final plainBytes = _concat([ftyp, patchedMoov, sidx, moof, plainMdat]);
  return _FragmentFixture(
    bytes: bytes,
    plainBytes: plainBytes,
    moovEnd: ftyp.length + moov.length,
    sidxOffset: ftyp.length + moov.length,
    sidxSize: sidx.length,
  );
}

class _DirectProxyResolver implements SystemProxyResolver {
  @override
  Future<String> resolve(Uri uri) async => systemProxyDirect;
}

class _FixtureServer {
  _FixtureServer(this.paths);

  final Map<String, Uint8List> paths;
  final List<String> requests = [];
  final List<String> ranges = [];
  int bytesServed = 0;
  int? failStatusForFirstRequests;
  HttpServer? _server;

  Future<String> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen((request) async {
      final path = request.uri.path;
      requests.add(
        '$path ${request.headers.value(HttpHeaders.rangeHeader) ?? ''}',
      );
      if (failStatusForFirstRequests != null &&
          failStatusForFirstRequests! > 0) {
        failStatusForFirstRequests = failStatusForFirstRequests! - 1;
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      final bytes = paths[path];
      if (bytes == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final range = request.headers.value(HttpHeaders.rangeHeader);
      var start = 0;
      var end = bytes.length - 1;
      if (range != null) {
        ranges.add(range);
        final match = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(range)!;
        start = int.parse(match.group(1)!);
        end = match.group(2)!.isEmpty
            ? bytes.length - 1
            : int.parse(match.group(2)!);
        end = end.clamp(start, bytes.length - 1);
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/${bytes.length}',
        );
        request.response.statusCode = HttpStatus.partialContent;
      }
      request.response.contentLength = end - start + 1;
      request.response.add(Uint8List.sublistView(bytes, start, end + 1));
      bytesServed += end - start + 1;
      await request.response.close();
    });
    return 'http://127.0.0.1:${server.port}';
  }

  Future<void> close() async {
    await _server?.close(force: true);
  }
}

Future<Uint8List> _readRange(Uri uri, int start, int end) async {
  final client = HttpClient();
  final request = await client.getUrl(uri);
  request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
  final response = await request.close();
  final builder = BytesBuilder();
  await for (final chunk in response) {
    builder.add(chunk);
  }
  client.close(force: true);
  return builder.takeBytes();
}

void main() {
  test('AES-128-CTR 标准向量', () {
    final ctr = Aes128Ctr(
      Uint8List.fromList([
        0x2b,
        0x7e,
        0x15,
        0x16,
        0x28,
        0xae,
        0xd2,
        0xa6,
        0xab,
        0xf7,
        0x15,
        0x88,
        0x09,
        0xcf,
        0x4f,
        0x3c,
      ]),
      Uint8List.fromList([
        0xf0,
        0xf1,
        0xf2,
        0xf3,
        0xf4,
        0xf5,
        0xf6,
        0xf7,
        0xf8,
        0xf9,
        0xfa,
        0xfb,
        0xfc,
        0xfd,
        0xfe,
        0xff,
      ]),
    );
    final plain = Uint8List.fromList([
      0x6b,
      0xc1,
      0xbe,
      0xe2,
      0x2e,
      0x40,
      0x9f,
      0x96,
      0xe9,
      0x3d,
      0x7e,
      0x11,
      0x73,
      0x93,
      0x17,
      0x2a,
    ]);
    final encrypted = ctr.process(plain);
    expect(encrypted, [
      0x87,
      0x4d,
      0x61,
      0x91,
      0xb6,
      0x20,
      0xe3,
      0x26,
      0x1b,
      0xef,
      0x68,
      0x64,
      0x99,
      0x0d,
      0xb6,
      0xce,
    ]);
  });

  test('在线流按需返回解密明文，缓冲窗口停在 20 秒并可续拉', () async {
    final fixture = _buildProgressiveFixture();
    final server = _FixtureServer({'/video.mp4': fixture.bytes});
    final base = await server.start();
    addTearDown(server.close);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      supported: true,
    );
    addTearDown(streamer.dispose);
    final stream = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-1',
        url: '$base/video.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 30),
        width: 642,
        height: 360,
        bitrate: 300000,
      ),
    );
    expect(stream.format, RemoteVideoFormat.progressive);
    expect(stream.uri.host, '127.0.0.1');
    stream.updatePlaybackState(Duration.zero, playing: true);

    final client = HttpClient();
    final request = await client.getUrl(stream.uri);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-');
    final response = await request.close();
    expect(response.statusCode, HttpStatus.partialContent);
    final builder = BytesBuilder();
    final done = Completer<void>();
    response.listen(
      builder.add,
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final beforeSeek = builder.length;
    expect(beforeSeek, greaterThan(0));
    expect(beforeSeek, lessThan(fixture.bytes.length));
    expect(server.bytesServed, lessThan(fixture.bytes.length));

    // 播放前进到 25 秒后剩余缓冲 ≤ 5 秒，触发低水位续拉直到回到 20 秒。
    for (var seconds = 5; seconds <= 25; seconds += 5) {
      stream.updatePlaybackState(Duration(seconds: seconds), playing: true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    await done.future.timeout(const Duration(seconds: 10));
    final bytes = builder.takeBytes();
    expect(bytes, fixture.plainBytes);
    client.close(force: true);
    await stream.close();
  });

  test('预取只解密开头前缀，暂停停止拉取，取消令牌生效', () async {
    final fixture = _buildProgressiveFixture();
    final server = _FixtureServer({'/video.mp4': fixture.bytes});
    final base = await server.start();
    addTearDown(server.close);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      supported: true,
    );
    addTearDown(streamer.dispose);
    final stream = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-prefetch',
        url: '$base/video.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 30),
      ),
    );
    await stream.prefetch(const Duration(seconds: 4));
    final cached = (stream as IoRemoteVideoStream).cachedBytes;
    expect(cached, greaterThan(0));
    expect(cached, lessThan(fixture.bytes.length));

    // 暂停在 10 秒：Range 开头只能拿到当前缓冲上限内的数据。
    stream.updatePlaybackState(const Duration(seconds: 10), playing: false);
    final prefix = await _readRange(
      stream.uri,
      0,
      128,
    ).timeout(const Duration(seconds: 5));
    expect(prefix.length, 129);
    await stream.prefetch(const Duration(seconds: 0));

    final cancelled = CancelToken()..cancel();
    await expectLater(
      () => streamer.open(
        RemoteVideoRequest(
          cacheKey: 'cancel',
          url: '$base/video.mp4',
          keyHex: _keyHex,
          cancel: cancelled,
        ),
      ),
      throwsA(
        isA<RemoteVideoFailure>().having((e) => e.code, 'code', 'CANCELLED'),
      ),
    );
    await stream.close();
  });

  test('暂停时停止样本拉取，恢复播放后继续', () async {
    final fixture = _buildProgressiveFixture(sampleCount: 30, sampleSize: 64);
    final server = _FixtureServer({'/video.mp4': fixture.bytes});
    final base = await server.start();
    addTearDown(server.close);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      supported: true,
    );
    addTearDown(streamer.dispose);
    final stream = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-pause',
        url: '$base/video.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 30),
      ),
    );
    stream.updatePlaybackState(const Duration(seconds: 10), playing: false);
    final requestedStart = fixture.dataStart + 22 * fixture.sampleSize;
    final pending = _readRange(
      stream.uri,
      requestedStart,
      requestedStart + fixture.sampleSize - 1,
    );
    var completed = false;
    unawaited(pending.then((_) => completed = true));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(completed, isFalse);
    stream.updatePlaybackState(const Duration(seconds: 10), playing: true);
    final data = await pending.timeout(const Duration(seconds: 5));
    expect(
      data,
      fixture.plainBytes.sublist(
        requestedStart,
        requestedStart + fixture.sampleSize,
      ),
    );
    await stream.close();
  });

  test('跳转位置后旧长连接停止，新位置从目标样本重新拉取', () async {
    final fixture = _buildProgressiveFixture(sampleCount: 60, sampleSize: 64);
    final server = _FixtureServer({'/video.mp4': fixture.bytes});
    final base = await server.start();
    addTearDown(server.close);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      supported: true,
    );
    addTearDown(streamer.dispose);
    final stream = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-seek',
        url: '$base/video.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 60),
      ),
    );
    stream.updatePlaybackState(Duration.zero, playing: true);

    final client = HttpClient();
    final request = await client.getUrl(stream.uri);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=${fixture.dataStart}-');
    final response = await request.close();
    final builder = BytesBuilder();
    final closed = Completer<void>();
    response.listen(
      builder.add,
      onDone: () {
        if (!closed.isCompleted) closed.complete();
      },
      onError: (_) {
        if (!closed.isCompleted) closed.complete();
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(server.bytesServed, lessThan(fixture.bytes.length));

    stream.updatePlaybackState(const Duration(seconds: 45), playing: true);
    await closed.future.timeout(const Duration(seconds: 5));
    expect(
      builder.length,
      lessThan(45 * fixture.sampleSize),
      reason: '旧长连接不应继续顺序供应整集',
    );
    final targetStart = fixture.dataStart + 40 * fixture.sampleSize;
    final data = await _readRange(
      stream.uri,
      targetStart,
      targetStart + fixture.sampleSize - 1,
    ).timeout(const Duration(seconds: 5));
    expect(
      data,
      fixture.plainBytes.sublist(targetStart, targetStart + fixture.sampleSize),
    );
    client.close(force: true);
    await stream.close();
  });

  test('主地址失败时回退备用地址', () async {
    final fixture = _buildProgressiveFixture(sampleCount: 4);
    final server = _FixtureServer({
      '/primary.mp4': fixture.bytes,
      '/backup.mp4': fixture.bytes,
    });
    server.failStatusForFirstRequests = 1;
    final base = await server.start();
    addTearDown(server.close);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      supported: true,
    );
    addTearDown(streamer.dispose);
    final stream = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-backup',
        url: '$base/primary.mp4',
        backupUrl: '$base/backup.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 4),
      ),
    );
    final bytes = await _readRange(
      stream.uri,
      0,
      fixture.plainBytes.length - 1,
    );
    expect(bytes, fixture.plainBytes);
    expect(server.requests.any((r) => r.startsWith('/backup.mp4')), isTrue);
    await stream.close();
  });

  test('长片分片视频与独立音轨生成 DASH 清单并分别按需解密', () async {
    final video = _buildFragmentFixture();
    final audio = _buildFragmentFixture(audio: true);
    final server = _FixtureServer({
      '/movie.mp4': video.bytes,
      '/audio.m4a': audio.bytes,
    });
    final base = await server.start();
    addTearDown(server.close);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      supported: true,
    );
    addTearDown(streamer.dispose);
    final stream = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'movie-1080p',
        url: '$base/movie.mp4',
        audioUrl: '$base/audio.m4a',
        keyHex: _keyHex,
        duration: const Duration(seconds: 1500),
        width: 1912,
        height: 808,
        bitrate: 4000000,
      ),
    );
    expect(stream.format, RemoteVideoFormat.dash);

    final client = HttpClient();
    final manifestReq = await client.getUrl(stream.uri);
    final manifestResp = await manifestReq.close();
    final manifest = await utf8Decode(manifestResp);
    expect(manifest, contains('urn:mpeg:dash:schema:mpd:2011'));
    // ExoPlayer 的 DashManifestParser 用 Long.parseLong 读取 AdaptationSet@id，
    // 必须输出数字，否则清单解析失败导致长片无法播放。
    expect(manifest, contains('<AdaptationSet id="1" contentType="video"'));
    expect(manifest, contains('<AdaptationSet id="2" contentType="audio"'));
    expect(
      RegExp(r'<AdaptationSet[^>]*\bid="\d+"').allMatches(manifest).length,
      2,
    );
    expect(
      manifest,
      contains(
        'indexRange="${video.sidxOffset}-${video.sidxOffset + video.sidxSize - 1}"',
      ),
    );

    final baseUri = stream.uri.resolve('video');
    final fetched = await _readRange(baseUri, 0, video.plainBytes.length - 1);
    expect(fetched, video.plainBytes);
    final audioFetched = await _readRange(
      stream.uri.resolve('audio'),
      0,
      audio.plainBytes.length - 1,
    );
    expect(audioFetched, audio.plainBytes);
    client.close(force: true);
    await stream.close();
  });

  test('密文块磁盘缓存：重开同一集直接命中本地块，不再请求 CDN', () async {
    final tempDir = await Directory.systemTemp.createTemp('video_cache_test_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    final fixture = _buildProgressiveFixture(sampleCount: 12, sampleSize: 64);
    final server = _FixtureServer({'/video.mp4': fixture.bytes});
    final base = await server.start();
    addTearDown(server.close);
    final cache = RemoteVideoDiskCache(
      directoryProvider: () async => tempDir,
      chunkSize: 512,
      maxBytes: 1024 * 1024,
      supported: true,
    );
    addTearDown(cache.dispose);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      diskCache: cache,
      supported: true,
    );
    addTearDown(streamer.dispose);

    final stream1 = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-cache-hit',
        url: '$base/video.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 12),
        meta: const RemoteVideoCacheMeta(
          seriesId: 'series-1',
          episodeIndex: 0,
          episodeId: 'ep-1',
          title: '测试缓存短剧',
          qualityId: '720p',
          qualityLabel: '720P',
        ),
      ),
    );
    final firstRead = await _readRange(
      stream1.uri,
      0,
      fixture.plainBytes.length - 1,
    );
    expect(firstRead, fixture.plainBytes);
    await stream1.close();
    // 等待异步写盘完成后落索引。
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await cache.flushIndex();
    expect(cache.entries, hasLength(1));
    expect(cache.entries.single.title, '测试缓存短剧');
    expect(cache.entries.single.cachedBytes, fixture.bytes.length);

    final requestsBeforeSecondOpen = server.requests.length;
    final stream2 = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-cache-hit',
        url: '$base/video.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 12),
      ),
    );
    final secondRead = await _readRange(
      stream2.uri,
      0,
      fixture.plainBytes.length - 1,
    );
    expect(secondRead, fixture.plainBytes);
    expect(server.requests.length, requestsBeforeSecondOpen);
    await stream2.close();
  });

  test('密文块磁盘缓存默认上限为 3 GB，超上限按 LRU 淘汰并支持手动清理', () async {
    expect(defaultRemoteVideoCacheLimitMb, 3072);
    final tempDir = await Directory.systemTemp.createTemp('video_cache_lru_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    var now = DateTime(2026, 12, 31, 12, 0);
    final cache = RemoteVideoDiskCache(
      directoryProvider: () async => tempDir,
      chunkSize: 100,
      maxBytes: 180,
      supported: true,
      clock: () => now,
    );
    addTearDown(cache.dispose);
    await cache.writeChunk(
      'k1',
      0,
      Uint8List(100),
      totalSize: 100,
      audio: false,
      meta: const RemoteVideoCacheMeta(seriesId: 's1', title: '剧一'),
    );
    now = now.add(const Duration(seconds: 10));
    await cache.writeChunk(
      'k2',
      0,
      Uint8List(100),
      totalSize: 100,
      audio: false,
      meta: const RemoteVideoCacheMeta(seriesId: 's2', title: '剧二'),
    );
    expect(cache.entries.map((e) => e.key), ['k2']);
    expect(cache.totalBytes, 100);

    await cache.clear();
    expect(cache.entries, isEmpty);
    expect(cache.totalBytes, 0);
  });

  test('短距离 seek 也会立即淘汰旧长连接', () async {
    final fixture = _buildProgressiveFixture(sampleCount: 30, sampleSize: 64);
    final server = _FixtureServer({'/video.mp4': fixture.bytes});
    final base = await server.start();
    addTearDown(server.close);
    final streamer = IoRemoteVideoStreamer(
      proxyResolver: _DirectProxyResolver(),
      supported: true,
    );
    addTearDown(streamer.dispose);
    final stream = await streamer.open(
      RemoteVideoRequest(
        cacheKey: 'ep-short-seek',
        url: '$base/video.mp4',
        keyHex: _keyHex,
        duration: const Duration(seconds: 30),
      ),
    );
    stream.updatePlaybackState(Duration.zero, playing: true);
    final client = HttpClient();
    final req = await client.getUrl(stream.uri);
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=${fixture.dataStart}-');
    final resp = await req.close();
    final done = Completer<void>();
    resp.listen(
      (_) {},
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      onError: (_) {
        if (!done.isCompleted) done.complete();
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    // 只跳转 2 秒（小于 10 秒阈值），传 seek: true 仍应结束旧长连接。
    stream.updatePlaybackState(
      const Duration(seconds: 2),
      playing: true,
      seek: true,
    );
    await done.future.timeout(const Duration(seconds: 5));
    client.close(force: true);
    await stream.close();
  });
}

Future<String> utf8Decode(HttpClientResponse response) async {
  final builder = BytesBuilder();
  await for (final chunk in response) {
    builder.add(chunk);
  }
  return String.fromCharCodes(builder.takeBytes());
}
