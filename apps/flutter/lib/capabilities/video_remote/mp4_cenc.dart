import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/media/cancel.dart';
import 'aes_ctr.dart';

/// 远程视频源的最小随机读取接口（HTTP Range 或测试替身）。
abstract interface class Mp4RangeReader {
  int get length;

  Future<Uint8List> read(int offset, int length, {CancelToken? cancel});
}

class _Box {
  const _Box({
    required this.offset,
    required this.size,
    required this.headerSize,
    required this.type,
  });

  final int offset;
  final int size;
  final int headerSize;
  final String type;

  int get body => offset + headerSize;
  int get end => offset + size;

  bool contains(int byteOffset) => byteOffset >= offset && byteOffset < end;
}

_Box? _parseBox(Uint8List data, int offset, int limit) {
  if (offset < 0 || offset + 8 > limit || limit > data.length) return null;
  var size = _u32(data, offset);
  final type = String.fromCharCodes(data, offset + 4, offset + 8);
  var headerSize = 8;
  if (size == 1) {
    if (offset + 16 > limit) return null;
    size = _u64(data, offset + 8);
    headerSize = 16;
  } else if (size == 0) {
    size = limit - offset;
  }
  if (size < headerSize || offset + size > limit) return null;
  return _Box(offset: offset, size: size, headerSize: headerSize, type: type);
}

List<_Box> _childBoxes(Uint8List data, int start, int end) {
  final result = <_Box>[];
  var cursor = start;
  var guard = 0;
  while (cursor + 8 <= end && guard++ < 10000) {
    final box = _parseBox(data, cursor, end);
    if (box == null) break;
    result.add(box);
    cursor = box.end;
  }
  return result;
}

_Box? _findChild(
  Uint8List data,
  _Box parent,
  String type, {
  bool recursive = false,
}) {
  for (final child in _childBoxes(data, parent.body, parent.end)) {
    if (child.type == type) return child;
    if (recursive && _containerTypes.contains(child.type)) {
      final nested = _findChild(data, child, type, recursive: true);
      if (nested != null) return nested;
    }
  }
  return null;
}

const Set<String> _containerTypes = {
  'moov',
  'trak',
  'mdia',
  'minf',
  'stbl',
  'dinf',
  'edts',
  'mvex',
  'moof',
  'traf',
  'mfra',
  'sinf',
  'schi',
  'udta',
  'meta',
};

bool _hasBox(Uint8List data, _Box parent, String type) =>
    _findChild(data, parent, type) != null;

int _u16(Uint8List data, int offset) => (data[offset] << 8) | data[offset + 1];

int _u24(Uint8List data, int offset) =>
    (data[offset] << 16) | (data[offset + 1] << 8) | data[offset + 2];

int _u32(Uint8List data, int offset) =>
    (data[offset] << 24) |
    (data[offset + 1] << 16) |
    (data[offset + 2] << 8) |
    data[offset + 3];

int _i32(Uint8List data, int offset) {
  final value = _u32(data, offset);
  return value >= 0x80000000 ? value - 0x100000000 : value;
}

int _u64(Uint8List data, int offset) =>
    (_u32(data, offset) << 32) | _u32(data, offset + 4);

int _u64Num(Uint8List data, int offset) =>
    _u32(data, offset) * 0x100000000 + _u32(data, offset + 4);

class CencSubsample {
  const CencSubsample({required this.clearBytes, required this.encryptedBytes});

  final int clearBytes;
  final int encryptedBytes;
}

/// 一个加密样本的明文映射信息。
class CencSample {
  const CencSample({
    required this.offset,
    required this.size,
    required this.iv,
    required this.timeUs,
    this.subsamples,
    this.trackId = 0,
  });

  /// 样本在原始加密文件中的绝对字节偏移。
  final int offset;
  final int size;
  final Uint8List iv;

  /// 样本开始展示时间（微秒）；用于缓冲窗口控制。
  final int timeUs;
  final List<CencSubsample>? subsamples;
  final int trackId;

  int get end => offset + size;
}

class CencTrackInfo {
  const CencTrackInfo({
    required this.trackId,
    required this.handler,
    required this.timescale,
    required this.encrypted,
    required this.ivSize,
    this.originalFormat = '',
    this.codec = '',
    this.width = 0,
    this.height = 0,
  });

  final int trackId;
  final String handler;
  final int timescale;
  final bool encrypted;
  final int ivSize;
  final String originalFormat;
  final String codec;
  final int width;
  final int height;
}

class Mp4InitInfo {
  const Mp4InitInfo({
    required this.patchedMoov,
    required this.tracks,
    required this.videoTrack,
    required this.audioTrack,
    required this.fragmented,
  });

  final Uint8List patchedMoov;
  final Map<int, CencTrackInfo> tracks;
  final CencTrackInfo? videoTrack;
  final CencTrackInfo? audioTrack;
  final bool fragmented;
}

/// 可流式读取明文字节的 CENC/MP4 媒体布局。
abstract interface class Mp4CencMedia {
  int get totalSize;
  int get moovOffset;
  Mp4InitInfo get init;
  bool get isEncrypted;

  Future<MediaSpan> nextSpan(
    int offset,
    int maxEnd, {
    CancelToken? cancel,
    int maxBatchBytes,
  });

  Future<List<CencSample>> samplesUpTo(
    Duration duration, {
    CancelToken? cancel,
  });
}

class _StsdEntry {
  const _StsdEntry({
    required this.offset,
    required this.type,
    required this.originalFormat,
    required this.ivSize,
    required this.isProtected,
    required this.codec,
    required this.width,
    required this.height,
  });

  final int offset;
  final String type;
  final String originalFormat;
  final int ivSize;
  final bool isProtected;
  final String codec;
  final int width;
  final int height;
}

_StsdEntry? _parseStsdEntry(Uint8List data, _Box entry, Uint8List patchedMoov) {
  final type = entry.type;
  final encrypted = type.startsWith('enc') && type.length == 4;
  final isAudio = type == 'enca';
  final childStart = entry.offset + (isAudio ? 36 : 86);
  if (childStart >= entry.end) return null;
  final children = _childBoxes(data, childStart, entry.end);
  String? original;
  var ivSize = 0;
  var isProtected = false;
  _Box? codecBox;
  for (final child in children) {
    if (child.type == 'sinf') {
      for (final sinfChild in _childBoxes(data, child.body, child.end)) {
        if (sinfChild.type == 'frma' && sinfChild.body + 4 <= sinfChild.end) {
          original = String.fromCharCodes(
            data,
            sinfChild.body,
            sinfChild.body + 4,
          );
        }
        if (sinfChild.type == 'schi') {
          for (final tenc in _childBoxes(data, sinfChild.body, sinfChild.end)) {
            if (tenc.type == 'tenc' && tenc.body + 8 <= tenc.end) {
              isProtected = data[tenc.body + 6] != 0;
              ivSize = data[tenc.body + 7];
              if (ivSize == 0 && tenc.end - tenc.body >= 25) {
                final constantSize = data[tenc.body + 24];
                if (constantSize > 0 &&
                    constantSize <= 16 &&
                    tenc.body + 25 + constantSize <= tenc.end) {
                  ivSize = constantSize;
                }
              }
            }
          }
        }
      }
    } else if (child.type == 'avcC' ||
        child.type == 'hvcC' ||
        child.type == 'esds') {
      codecBox = child;
    }
  }
  final format = original ?? type;
  if (encrypted && original != null && patchedMoov.length >= entry.offset + 8) {
    for (var i = 0; i < 4; i++) {
      patchedMoov[entry.offset + 4 + i] = original.codeUnitAt(i);
    }
  }
  final codec = _codecString(format, codecBox, data);
  var width = 0;
  var height = 0;
  if (!isAudio && entry.offset + 36 <= data.length) {
    width = _u16(data, entry.offset + 32);
    height = _u16(data, entry.offset + 34);
  }
  return _StsdEntry(
    offset: entry.offset,
    type: type,
    originalFormat: format,
    ivSize: ivSize,
    isProtected: isProtected || encrypted,
    codec: codec,
    width: width,
    height: height,
  );
}

String _codecString(String format, _Box? box, Uint8List data) {
  if (format == 'avc1' || format == 'avc3') {
    if (box != null && box.type == 'avcC' && box.body + 4 <= box.end) {
      final profile = data[box.body + 1].toRadixString(16).padLeft(2, '0');
      final compat = data[box.body + 2].toRadixString(16).padLeft(2, '0');
      final level = data[box.body + 3].toRadixString(16).padLeft(2, '0');
      return '$format.$profile$compat$level';
    }
    return '$format.64001f';
  }
  if (format == 'hvc1' || format == 'hev1') {
    if (box != null && box.type == 'hvcC' && box.body + 13 <= box.end) {
      final p = box.body;
      final profileSpace = (data[p + 1] >> 6) & 0x3;
      final tier = (data[p + 1] >> 5) & 0x1;
      final profileIdc = data[p + 1] & 0x1f;
      final compat = _u32(data, p + 2);
      var reversed = 0;
      for (var i = 0; i < 32; i++) {
        if ((compat & (1 << (31 - i))) != 0) {
          reversed |= 1 << i;
        }
      }
      final level = data[p + 12];
      final spacePrefix = profileSpace == 0
          ? ''
          : String.fromCharCode(64 + profileSpace);
      final tierChar = tier == 1 ? 'H' : 'L';
      final constraints = <int>[];
      for (var i = 0; i < 6; i++) {
        constraints.add(data[p + 6 + i]);
      }
      while (constraints.isNotEmpty && constraints.last == 0) {
        constraints.removeLast();
      }
      final suffix = constraints.isEmpty
          ? ''
          : '.${constraints.map((b) => b.toRadixString(16).padLeft(2, '0')).join('.')}';
      return '$format.$spacePrefix$profileIdc.${reversed.toRadixString(16)}.$tierChar$level$suffix';
    }
    return '$format.1.6.L120.90';
  }
  if (format == 'mp4a') return 'mp4a.40.2';
  return format;
}

Map<int, CencTrackInfo> _parseMoovTrackInfo(
  Uint8List source,
  _Box moov,
  Uint8List patchedMoov,
) {
  final tracks = <int, CencTrackInfo>{};
  for (final trak in _childBoxes(source, moov.body, moov.end)) {
    if (trak.type != 'trak') continue;
    final tkhd = _findChild(source, trak, 'tkhd');
    final mdia = _findChild(source, trak, 'mdia');
    if (tkhd == null || mdia == null) continue;
    int trackId;
    if (source[tkhd.body] == 1) {
      trackId = tkhd.body + 20 <= tkhd.end ? _u32(source, tkhd.body + 20) : 0;
    } else {
      trackId = tkhd.body + 12 <= tkhd.end ? _u32(source, tkhd.body + 12) : 0;
    }
    final mdhd = _findChild(source, mdia, 'mdhd');
    var timescale = 1000;
    if (mdhd != null) {
      final version = source[mdhd.body];
      if (version == 1) {
        if (mdhd.body + 24 <= mdhd.end) {
          timescale = _u32(source, mdhd.body + 20);
        }
      } else if (mdhd.body + 16 <= mdhd.end) {
        timescale = _u32(source, mdhd.body + 12);
      }
    }
    final hdlr = _findChild(source, mdia, 'hdlr');
    var handler = '';
    if (hdlr != null && hdlr.body + 12 <= hdlr.end) {
      handler = String.fromCharCodes(source, hdlr.body + 8, hdlr.body + 12);
    }
    final stbl = _findChild(source, mdia, 'minf') == null
        ? null
        : _findChild(source, _findChild(source, mdia, 'minf')!, 'stbl');
    _StsdEntry? entry;
    if (stbl != null) {
      final stsd = _findChild(source, stbl, 'stsd');
      if (stsd != null) {
        final count = stsd.body + 8 <= stsd.end
            ? _u32(source, stsd.body + 4)
            : 0;
        if (count > 0) {
          final first = _parseBox(source, stsd.body + 8, stsd.end);
          if (first != null) {
            entry = _parseStsdEntry(source, first, patchedMoov);
          }
        }
      }
    }
    tracks[trackId] = CencTrackInfo(
      trackId: trackId,
      handler: handler,
      timescale: timescale,
      encrypted: entry?.isProtected ?? false,
      ivSize: entry?.ivSize ?? 0,
      originalFormat: entry?.originalFormat ?? '',
      codec: entry?.codec ?? '',
      width: entry?.width ?? 0,
      height: entry?.height ?? 0,
    );
  }
  return tracks;
}

Mp4InitInfo parseMp4Init(Uint8List moovBytes, {int moovOffset = 0}) {
  final moov = _parseBox(moovBytes, 0, moovBytes.length);
  if (moov == null || moov.type != 'moov') {
    throw const FormatException('MP4 缺少 moov 盒子');
  }
  final patched = Uint8List.fromList(moovBytes);
  final tracks = _parseMoovTrackInfo(moovBytes, moov, patched);
  CencTrackInfo? video;
  CencTrackInfo? audio;
  for (final track in tracks.values) {
    if (track.handler == 'vide' && video == null) video = track;
    if (track.handler == 'soun' && audio == null) audio = track;
  }
  return Mp4InitInfo(
    patchedMoov: patched,
    tracks: tracks,
    videoTrack: video,
    audioTrack: audio,
    fragmented: _hasBox(moovBytes, moov, 'mvex'),
  );
}

List<CencSubsample> _parseSubsamples(
  Uint8List data,
  int offset,
  int end,
  int count,
) {
  final result = <CencSubsample>[];
  var cursor = offset;
  for (var i = 0; i < count; i++) {
    if (cursor + 6 > end) {
      throw const FormatException('senc 子样本表不完整');
    }
    final clear = _u16(data, cursor);
    final encrypted = _u32(data, cursor + 2);
    result.add(CencSubsample(clearBytes: clear, encryptedBytes: encrypted));
    cursor += 6;
  }
  return result;
}

List<CencSample> _parseSenc(
  Uint8List data,
  _Box senc,
  int ivSize, {
  required List<int> offsets,
  required List<int> sizes,
  required List<int> timesUs,
  int trackId = 0,
}) {
  if (senc.body + 8 > senc.end) {
    throw const FormatException('senc 头部不完整');
  }
  final flags = _u24(data, senc.body + 1);
  final count = _u32(data, senc.body + 4);
  final hasSubsamples = (flags & 0x2) != 0;
  var cursor = senc.body + 8;
  final samples = <CencSample>[];
  for (var i = 0; i < count; i++) {
    if (i >= offsets.length || i >= sizes.length) {
      throw const FormatException('senc 样本数超过样本表');
    }
    if (cursor + ivSize > senc.end) {
      throw const FormatException('senc IV 数据不完整');
    }
    final iv = Uint8List.fromList(data.sublist(cursor, cursor + ivSize));
    cursor += ivSize;
    List<CencSubsample>? subsamples;
    if (hasSubsamples) {
      if (cursor + 2 > senc.end) {
        throw const FormatException('senc 子样本数不完整');
      }
      final subCount = _u16(data, cursor);
      cursor += 2;
      subsamples = _parseSubsamples(data, cursor, senc.end, subCount);
      cursor += subCount * 6;
    }
    samples.add(
      CencSample(
        offset: offsets[i],
        size: sizes[i],
        iv: iv,
        timeUs: i < timesUs.length ? timesUs[i] : 0,
        subsamples: subsamples,
        trackId: trackId,
      ),
    );
  }
  return samples;
}

List<int> _expandStts(Uint8List data, _Box stts, int expectedCount) {
  final entryCount = stts.body + 8 <= stts.end ? _u32(data, stts.body + 4) : 0;
  final result = <int>[];
  var cursor = stts.body + 8;
  var sum = 0;
  for (var i = 0; i < entryCount && cursor + 8 <= stts.end; i++) {
    final count = _u32(data, cursor);
    final delta = _u32(data, cursor + 4);
    cursor += 8;
    final remaining = math.min(
      count,
      math.max(0, expectedCount - result.length),
    );
    for (var j = 0; j < remaining; j++) {
      result.add(sum);
      sum += delta;
    }
    if (result.length >= expectedCount) break;
  }
  while (result.length < expectedCount) {
    result.add(sum);
  }
  return result;
}

List<int> _parseStsz(Uint8List data, _Box stsz) {
  if (stsz.body + 12 > stsz.end) return const [];
  final fixed = _u32(data, stsz.body + 4);
  final count = _u32(data, stsz.body + 8);
  if (fixed != 0) return List<int>.filled(count, fixed);
  final result = <int>[];
  var cursor = stsz.body + 12;
  for (var i = 0; i < count && cursor + 4 <= stsz.end; i++) {
    result.add(_u32(data, cursor));
    cursor += 4;
  }
  return result;
}

List<int> _parseChunkOffsets(Uint8List data, _Box box) {
  final count = box.body + 8 <= box.end ? _u32(data, box.body + 4) : 0;
  final result = <int>[];
  var cursor = box.body + 8;
  final is64 = box.type == 'co64';
  for (var i = 0; i < count; i++) {
    if (is64) {
      if (cursor + 8 > box.end) break;
      result.add(_u64Num(data, cursor));
      cursor += 8;
    } else {
      if (cursor + 4 > box.end) break;
      result.add(_u32(data, cursor));
      cursor += 4;
    }
  }
  return result;
}

class _StscEntry {
  const _StscEntry(this.firstChunk, this.samplesPerChunk);
  final int firstChunk;
  final int samplesPerChunk;
}

List<_StscEntry> _parseStsc(Uint8List data, _Box box) {
  final count = box.body + 8 <= box.end ? _u32(data, box.body + 4) : 0;
  final result = <_StscEntry>[];
  var cursor = box.body + 8;
  for (var i = 0; i < count && cursor + 12 <= box.end; i++) {
    result.add(_StscEntry(_u32(data, cursor), _u32(data, cursor + 4)));
    cursor += 12;
  }
  return result;
}

class ProgressiveCencMedia implements Mp4CencMedia {
  ProgressiveCencMedia({
    required this.reader,
    required this.totalSize,
    required this.moovOffset,
    required this.init,
    required this.samples,
    required this.encrypted,
  });

  final Mp4RangeReader reader;
  @override
  final int totalSize;
  @override
  final int moovOffset;
  @override
  final Mp4InitInfo init;

  /// 所有轨道样本按文件偏移排序。
  final List<CencSample> samples;
  final bool encrypted;

  int get moovEnd => moovOffset + init.patchedMoov.length;

  static Future<ProgressiveCencMedia> build({
    required Mp4RangeReader reader,
    required int totalSize,
    required int moovOffset,
    required Uint8List moovBytes,
    required bool hasKey,
  }) async {
    final init = parseMp4Init(moovBytes, moovOffset: moovOffset);
    final moov = _parseBox(moovBytes, 0, moovBytes.length)!;
    final allSamples = <CencSample>[];
    var encrypted = false;
    for (final trak in _childBoxes(moovBytes, moov.body, moov.end)) {
      if (trak.type != 'trak') continue;
      final tkhd = _findChild(moovBytes, trak, 'tkhd');
      if (tkhd == null) continue;
      final trackId = moovBytes[tkhd.body] == 1
          ? _u32(moovBytes, tkhd.body + 20)
          : _u32(moovBytes, tkhd.body + 12);
      final track = init.tracks[trackId];
      if (track == null) continue;
      final minf = _findChild(moovBytes, trak, 'mdia');
      final minfBox = minf == null ? null : _findChild(moovBytes, minf, 'minf');
      final stbl = minfBox == null
          ? null
          : _findChild(moovBytes, minfBox, 'stbl');
      if (stbl == null) continue;
      final stsz =
          _findChild(moovBytes, stbl, 'stsz') ??
          _findChild(moovBytes, stbl, 'stz2');
      final stsc = _findChild(moovBytes, stbl, 'stsc');
      final stco =
          _findChild(moovBytes, stbl, 'stco') ??
          _findChild(moovBytes, stbl, 'co64');
      final stts = _findChild(moovBytes, stbl, 'stts');
      if (stsz == null || stsc == null || stco == null) continue;
      final sizes = _parseStsz(moovBytes, stsz);
      final chunkOffsets = _parseChunkOffsets(moovBytes, stco);
      final stscEntries = _parseStsc(moovBytes, stsc);
      if (sizes.isEmpty || chunkOffsets.isEmpty) continue;
      final times = stts == null
          ? List<int>.filled(sizes.length, 0)
          : _expandStts(moovBytes, stts, sizes.length);
      final offsets = <int>[];
      var sampleIndex = 0;
      var entryIdx = 0;
      for (
        var chunk = 0;
        chunk < chunkOffsets.length && sampleIndex < sizes.length;
        chunk++
      ) {
        final chunkNumber = chunk + 1;
        while (entryIdx + 1 < stscEntries.length &&
            stscEntries[entryIdx + 1].firstChunk <= chunkNumber) {
          entryIdx++;
        }
        final perChunk = stscEntries.isEmpty
            ? 0
            : stscEntries[entryIdx].samplesPerChunk;
        var offset = chunkOffsets[chunk];
        for (var i = 0; i < perChunk && sampleIndex < sizes.length; i++) {
          offsets.add(offset);
          offset += sizes[sampleIndex];
          sampleIndex++;
        }
      }
      if (offsets.length != sizes.length) {
        throw const FormatException('MP4 样本表不完整');
      }
      final senc = _findChild(moovBytes, stbl, 'senc', recursive: false);
      final timesUs = <int>[];
      for (final time in times) {
        timesUs.add(
          track.timescale > 0 ? time * 1000000 ~/ track.timescale : 0,
        );
      }
      if (track.encrypted) {
        encrypted = true;
        if (senc == null) {
          if (hasKey) {
            throw const FormatException('MP4 缺少 senc 加密信息');
          }
        } else {
          final ivSize = track.ivSize > 0 ? track.ivSize : 8;
          allSamples.addAll(
            _parseSenc(
              moovBytes,
              senc,
              ivSize,
              offsets: offsets,
              sizes: sizes,
              timesUs: timesUs,
              trackId: trackId,
            ),
          );
        }
      }
    }
    allSamples.sort((a, b) => a.offset.compareTo(b.offset));
    for (var i = 0; i < allSamples.length; i++) {
      final sample = allSamples[i];
      if (sample.offset < 0 || sample.end > totalSize) {
        throw const FormatException('MP4 样本偏移超出文件');
      }
      if (i > 0 && sample.offset < allSamples[i - 1].end) {
        throw const FormatException('MP4 样本范围重叠');
      }
    }
    return ProgressiveCencMedia(
      reader: reader,
      totalSize: totalSize,
      moovOffset: moovOffset,
      init: init,
      samples: allSamples,
      encrypted: encrypted,
    );
  }

  @override
  bool get isEncrypted => encrypted;

  @override
  Future<MediaSpan> nextSpan(
    int offset,
    int maxEnd, {
    CancelToken? cancel,
    int maxBatchBytes = 256 * 1024,
  }) async {
    if (offset >= totalSize) {
      return MediaSpan(start: offset, end: offset);
    }
    final limit = math.min(maxEnd, totalSize);
    if (offset >= moovOffset && offset < moovEnd) {
      final end = math.min(limit, moovEnd);
      return MediaSpan(
        start: offset,
        end: end,
        patched: Uint8List.sublistView(
          init.patchedMoov,
          offset - moovOffset,
          end - moovOffset,
        ),
      );
    }
    // 二分找到第一个 end > offset 的样本。
    var lo = 0;
    var hi = samples.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (samples[mid].end <= offset) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo >= samples.length || samples[lo].offset > offset) {
      var rawEnd = limit;
      if (lo < samples.length && samples[lo].offset < rawEnd) {
        rawEnd = samples[lo].offset;
      }
      if (moovOffset > offset && moovOffset < rawEnd) {
        rawEnd = moovOffset;
      }
      if (rawEnd <= offset) rawEnd = math.min(limit, offset + 1);
      return MediaSpan(start: offset, end: rawEnd);
    }
    final batch = <CencSample>[];
    final first = samples[lo];
    var rawEnd = first.end;
    var batchBytes = first.size;
    final firstTime = first.timeUs;
    batch.add(first);
    for (var i = lo + 1; i < samples.length; i++) {
      final next = samples[i];
      if (next.offset != rawEnd) break;
      if (next.timeUs - firstTime > 2000000) break;
      if (batchBytes + next.size > maxBatchBytes) break;
      batch.add(next);
      rawEnd = next.end;
      batchBytes += next.size;
    }
    return MediaSpan(
      start: offset,
      end: rawEnd,
      samples: batch,
      rawStart: first.offset,
      rawEnd: rawEnd,
    );
  }

  @override
  Future<List<CencSample>> samplesUpTo(
    Duration duration, {
    CancelToken? cancel,
  }) async {
    final limitUs = duration.inMicroseconds;
    return [
      for (final sample in samples)
        if (sample.timeUs < limitUs) sample,
    ];
  }
}

class SidxReference {
  const SidxReference({
    required this.referenceType,
    required this.referencedSize,
    required this.subsegmentDuration,
    required this.startsWithSap,
    required this.sapType,
  });

  final int referenceType;
  final int referencedSize;
  final int subsegmentDuration;
  final bool startsWithSap;
  final int sapType;
}

class Mp4Sidx {
  const Mp4Sidx({
    required this.offset,
    required this.size,
    required this.timescale,
    required this.earliestPresentationTime,
    required this.firstOffset,
    required this.references,
  });

  final int offset;
  final int size;
  final int timescale;
  final int earliestPresentationTime;
  final int firstOffset;
  final List<SidxReference> references;
}

Mp4Sidx parseSidx(Uint8List data, {required int offset, required int size}) {
  final bytes = Uint8List.sublistView(data, 0, size);
  final box = _parseBox(bytes, 0, bytes.length);
  if (box == null || box.type != 'sidx') {
    throw const FormatException('MP4 sidx 盒子无效');
  }
  final v = bytes[box.body];
  var cursor = box.body + 4;
  if (cursor + 8 > box.end) throw const FormatException('sidx 头部不完整');
  final timescale = _u32(bytes, cursor + 4);
  cursor += 8;
  int earliest;
  int firstOffset;
  if (v == 1) {
    if (cursor + 16 > box.end) {
      throw const FormatException('sidx v1 头部不完整');
    }
    earliest = _u64Num(bytes, cursor);
    firstOffset = _u64Num(bytes, cursor + 8);
    cursor += 16;
  } else {
    if (cursor + 8 > box.end) {
      throw const FormatException('sidx v0 头部不完整');
    }
    earliest = _u32(bytes, cursor);
    firstOffset = _u32(bytes, cursor + 4);
    cursor += 8;
  }
  cursor += 2; // reserved
  if (cursor + 2 > box.end) throw const FormatException('sidx 条目数缺失');
  final count = _u16(bytes, cursor);
  cursor += 2;
  final refs = <SidxReference>[];
  for (var i = 0; i < count; i++) {
    if (cursor + 12 > box.end) throw const FormatException('sidx 条目不完整');
    final firstWord = _u32(bytes, cursor);
    final refType = (firstWord >> 31) & 0x1;
    final refSize = firstWord & 0x7fffffff;
    final duration = _u32(bytes, cursor + 4);
    final third = _u32(bytes, cursor + 8);
    refs.add(
      SidxReference(
        referenceType: refType,
        referencedSize: refSize,
        subsegmentDuration: duration,
        startsWithSap: ((third >> 31) & 0x1) != 0,
        sapType: (third >> 28) & 0x7,
      ),
    );
    cursor += 12;
  }
  return Mp4Sidx(
    offset: offset,
    size: size,
    timescale: timescale,
    earliestPresentationTime: earliest,
    firstOffset: firstOffset,
    references: refs,
  );
}

class FragmentRef {
  const FragmentRef({
    required this.index,
    required this.offset,
    required this.size,
    required this.startUs,
    required this.durationUs,
  });

  final int index;
  final int offset;
  final int size;
  final int startUs;
  final int durationUs;

  int get end => offset + size;
}

class FragmentedCencMedia implements Mp4CencMedia {
  FragmentedCencMedia({
    required this.reader,
    required this.totalSize,
    required this.moovOffset,
    required this.init,
    required this.sidx,
    required this.fragments,
    required this.encrypted,
  });

  final Mp4RangeReader reader;
  @override
  final int totalSize;
  @override
  final int moovOffset;
  @override
  final Mp4InitInfo init;
  final Mp4Sidx sidx;
  final List<FragmentRef> fragments;
  bool encrypted;

  final Map<int, List<CencSample>> _fragmentSamples = {};
  final Map<int, Future<List<CencSample>>> _fragmentParsing = {};

  int get moovEnd => moovOffset + init.patchedMoov.length;
  int get initEnd => math.max(moovEnd, 1);

  static Future<FragmentedCencMedia> build({
    required Mp4RangeReader reader,
    required int totalSize,
    required int moovOffset,
    required Uint8List moovBytes,
    required Mp4Sidx sidx,
    required bool hasKey,
  }) async {
    final init = parseMp4Init(moovBytes, moovOffset: moovOffset);
    final fragments = <FragmentRef>[];
    var offset = sidx.offset + sidx.size + sidx.firstOffset;
    var time = sidx.earliestPresentationTime;
    for (var i = 0; i < sidx.references.length; i++) {
      final ref = sidx.references[i];
      if (ref.referenceType != 0) {
        throw const FormatException('不支持层级 sidx');
      }
      final startUs = sidx.timescale > 0 ? time * 1000000 ~/ sidx.timescale : 0;
      final durationUs = sidx.timescale > 0
          ? ref.subsegmentDuration * 1000000 ~/ sidx.timescale
          : 0;
      fragments.add(
        FragmentRef(
          index: i,
          offset: offset,
          size: ref.referencedSize,
          startUs: startUs,
          durationUs: durationUs,
        ),
      );
      offset += ref.referencedSize;
      time += ref.subsegmentDuration;
    }
    var encrypted = init.tracks.values.any((track) => track.encrypted);
    if (!encrypted && hasKey) {
      // 加密标记也可能只写在 moof 的 senc 里；保留标记，按需检查。
      encrypted = false;
    }
    return FragmentedCencMedia(
      reader: reader,
      totalSize: totalSize,
      moovOffset: moovOffset,
      init: init,
      sidx: sidx,
      fragments: fragments,
      encrypted: encrypted,
    );
  }

  @override
  bool get isEncrypted => encrypted;

  FragmentRef? _fragmentAt(int offset) {
    var lo = 0;
    var hi = fragments.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (fragments[mid].end <= offset) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo >= fragments.length) return null;
    final fragment = fragments[lo];
    if (offset < fragment.offset || offset >= fragment.end) return null;
    return fragment;
  }

  Future<List<CencSample>> _ensureFragment(
    FragmentRef fragment, {
    CancelToken? cancel,
  }) {
    final cached = _fragmentSamples[fragment.index];
    if (cached != null) return Future.value(cached);
    final pending = _fragmentParsing[fragment.index];
    if (pending != null) return pending;
    final future = () async {
      final samples = await _parseFragment(fragment, cancel: cancel);
      _fragmentSamples[fragment.index] = samples;
      if (samples.any((sample) => sample.iv.isNotEmpty)) {
        encrypted = true;
      }
      return samples;
    }();
    _fragmentParsing[fragment.index] = future;
    future.whenComplete(() {
      _fragmentParsing.remove(fragment.index);
    });
    return future;
  }

  Future<List<CencSample>> _parseFragment(
    FragmentRef fragment, {
    CancelToken? cancel,
  }) async {
    final header = await reader.read(
      fragment.offset,
      math.min(16, fragment.size),
      cancel: cancel,
    );
    if (header.length < 8) throw const FormatException('moof 头部不完整');
    var moofSize = _u32(header, 0);
    if (moofSize == 1) {
      if (header.length < 16) throw const FormatException('moof 扩展头不完整');
      moofSize = _u64Num(header, 8);
    }
    if (moofSize < 8 || fragment.offset + moofSize > fragment.end) {
      throw const FormatException('moof 大小无效');
    }
    final moofBytes = await reader.read(
      fragment.offset,
      moofSize,
      cancel: cancel,
    );
    if (String.fromCharCodes(moofBytes, 4, 8) != 'moof') {
      throw const FormatException('分片缺少 moof');
    }
    // 找到紧接 moof 后的 mdat 数据起点。
    var mdatCursor = fragment.offset + moofSize;
    var mdatDataOffset = -1;
    var guard = 0;
    while (mdatCursor + 8 <= fragment.end && guard++ < 8) {
      final h = await reader.read(
        mdatCursor,
        math.min(16, fragment.end - mdatCursor),
        cancel: cancel,
      );
      if (h.length < 8) break;
      var size = _u32(h, 0);
      var hdr = 8;
      final type = String.fromCharCodes(h, 4, 8);
      if (size == 1) {
        if (h.length < 16) break;
        size = _u64Num(h, 8);
        hdr = 16;
      } else if (size == 0) {
        size = fragment.end - mdatCursor;
      }
      if (size < hdr) break;
      if (type == 'mdat') {
        mdatDataOffset = mdatCursor + hdr;
        break;
      }
      mdatCursor += size;
    }
    if (mdatDataOffset < 0) {
      throw const FormatException('分片缺少 mdat');
    }
    return _parseMoof(
      moofBytes,
      moofFileOffset: fragment.offset,
      mdatDataOffset: mdatDataOffset,
      tracks: init.tracks,
    );
  }

  List<CencSample> _parseMoof(
    Uint8List moofBytes, {
    required int moofFileOffset,
    required int mdatDataOffset,
    required Map<int, CencTrackInfo> tracks,
  }) {
    final moof = _parseBox(moofBytes, 0, moofBytes.length);
    if (moof == null || moof.type != 'moof') {
      throw const FormatException('moof 盒子无效');
    }
    final result = <CencSample>[];
    var missingDataOffset = mdatDataOffset;
    for (final traf in _childBoxes(moofBytes, moof.body, moof.end)) {
      if (traf.type != 'traf') continue;
      final tfhd = _findChild(moofBytes, traf, 'tfhd');
      if (tfhd == null || tfhd.body + 8 > tfhd.end) continue;
      final tfhdFlags = _u24(moofBytes, tfhd.body + 1);
      var cursor = tfhd.body + 4;
      final trackId = _u32(moofBytes, cursor);
      cursor += 4;
      int? baseDataOffset;
      if ((tfhdFlags & 0x000001) != 0) {
        if (cursor + 8 > tfhd.end) throw const FormatException('tfhd base 偏移');
        baseDataOffset = _u64Num(moofBytes, cursor);
        cursor += 8;
      }
      if ((tfhdFlags & 0x000002) != 0) cursor += 4;
      int? defaultDuration;
      if ((tfhdFlags & 0x000008) != 0) {
        defaultDuration = _u32(moofBytes, cursor);
        cursor += 4;
      }
      int? defaultSize;
      if ((tfhdFlags & 0x000010) != 0) {
        defaultSize = _u32(moofBytes, cursor);
        cursor += 4;
      }
      if ((tfhdFlags & 0x000020) != 0) cursor += 4;
      final track = tracks[trackId];
      final timescale = track?.timescale ?? 1000;
      final ivSize = (track != null && track.ivSize > 0) ? track.ivSize : 8;
      final tfdt = _findChild(moofBytes, traf, 'tfdt');
      var baseDecodeTime = 0;
      if (tfdt != null && tfdt.body + 8 <= tfdt.end) {
        if (moofBytes[tfdt.body] == 1 && tfdt.body + 12 <= tfdt.end) {
          baseDecodeTime = _u64Num(moofBytes, tfdt.body + 4);
        } else {
          baseDecodeTime = _u32(moofBytes, tfdt.body + 4);
        }
      }
      final trun = _findChild(moofBytes, traf, 'trun');
      final senc = _findChild(moofBytes, traf, 'senc');
      if (trun == null || trun.body + 8 > trun.end) continue;
      final trunFlags = _u24(moofBytes, trun.body + 1);
      final sampleCount = _u32(moofBytes, trun.body + 4);
      var tcur = trun.body + 8;
      var dataOffset = 0;
      if ((trunFlags & 0x000001) != 0) {
        if (tcur + 4 > trun.end) {
          throw const FormatException('trun data offset');
        }
        dataOffset = _i32(moofBytes, tcur);
        tcur += 4;
      }
      if ((trunFlags & 0x000004) != 0) tcur += 4;
      final baseOffset =
          baseDataOffset ??
          (((tfhdFlags & 0x020000) != 0) ? moofFileOffset : moofFileOffset);
      var sampleOffset = (trunFlags & 0x000001) != 0
          ? baseOffset + dataOffset
          : missingDataOffset;
      final ivs = <Uint8List>[];
      final subsamples = <List<CencSubsample>?>[];
      if (senc != null && senc.body + 8 <= senc.end) {
        final sencFlags = _u24(moofBytes, senc.body + 1);
        final sencCount = _u32(moofBytes, senc.body + 4);
        var scur = senc.body + 8;
        final hasSub = (sencFlags & 0x2) != 0;
        for (var i = 0; i < sencCount; i++) {
          if (scur + ivSize > senc.end) {
            throw const FormatException('senc 数据不完整');
          }
          ivs.add(Uint8List.fromList(moofBytes.sublist(scur, scur + ivSize)));
          scur += ivSize;
          if (hasSub) {
            if (scur + 2 > senc.end) throw const FormatException('senc 子样本');
            final subCount = _u16(moofBytes, scur);
            scur += 2;
            subsamples.add(
              _parseSubsamples(moofBytes, scur, senc.end, subCount),
            );
            scur += subCount * 6;
          } else {
            subsamples.add(null);
          }
        }
      }
      var time = baseDecodeTime;
      for (var i = 0; i < sampleCount; i++) {
        var duration = defaultDuration ?? 0;
        var size = defaultSize ?? 0;
        if ((trunFlags & 0x000100) != 0) {
          if (tcur + 4 > trun.end) throw const FormatException('trun 时长');
          duration = _u32(moofBytes, tcur);
          tcur += 4;
        }
        if ((trunFlags & 0x000200) != 0) {
          if (tcur + 4 > trun.end) throw const FormatException('trun 大小');
          size = _u32(moofBytes, tcur);
          tcur += 4;
        }
        if ((trunFlags & 0x000400) != 0) {
          if (tcur + 4 > trun.end) throw const FormatException('trun 标记');
          tcur += 4;
        }
        if ((trunFlags & 0x000800) != 0) {
          if (tcur + 4 > trun.end) throw const FormatException('trun cto');
          tcur += 4;
        }
        if (size <= 0) {
          throw const FormatException('分片样本大小无效');
        }
        final timeUs = timescale > 0 ? time * 1000000 ~/ timescale : 0;
        final iv = i < ivs.length
            ? ivs[i]
            : (ivs.isNotEmpty ? ivs.last : Uint8List(0));
        result.add(
          CencSample(
            offset: sampleOffset,
            size: size,
            iv: iv,
            timeUs: timeUs,
            subsamples: i < subsamples.length ? subsamples[i] : null,
            trackId: trackId,
          ),
        );
        sampleOffset += size;
        time += duration;
      }
      missingDataOffset = sampleOffset;
    }
    result.sort((a, b) => a.offset.compareTo(b.offset));
    return result;
  }

  @override
  Future<MediaSpan> nextSpan(
    int offset,
    int maxEnd, {
    CancelToken? cancel,
    int maxBatchBytes = 256 * 1024,
  }) async {
    if (offset >= totalSize) {
      return MediaSpan(start: offset, end: offset);
    }
    final limit = math.min(maxEnd, totalSize);
    if (offset >= moovOffset && offset < moovEnd) {
      final end = math.min(limit, moovEnd);
      return MediaSpan(
        start: offset,
        end: end,
        patched: Uint8List.sublistView(
          init.patchedMoov,
          offset - moovOffset,
          end - moovOffset,
        ),
      );
    }
    final fragment = _fragmentAt(offset);
    if (fragment == null) {
      var rawEnd = limit;
      for (final f in fragments) {
        if (f.offset > offset) {
          rawEnd = math.min(rawEnd, f.offset);
          break;
        }
      }
      if (moovOffset > offset && moovOffset < rawEnd) rawEnd = moovOffset;
      if (rawEnd <= offset) rawEnd = math.min(limit, offset + 1);
      return MediaSpan(start: offset, end: rawEnd);
    }
    final samples = await _ensureFragment(fragment, cancel: cancel);
    if (samples.isEmpty) {
      return MediaSpan(start: offset, end: math.min(limit, fragment.end));
    }
    var lo = 0;
    var hi = samples.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (samples[mid].end <= offset) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo >= samples.length || samples[lo].offset > offset) {
      var rawEnd = limit;
      if (lo < samples.length) rawEnd = math.min(rawEnd, samples[lo].offset);
      if (rawEnd <= offset) rawEnd = math.min(limit, offset + 1);
      return MediaSpan(start: offset, end: rawEnd);
    }
    final batch = <CencSample>[];
    final first = samples[lo];
    var rawEnd = first.end;
    var batchBytes = first.size;
    batch.add(first);
    for (var i = lo + 1; i < samples.length; i++) {
      final next = samples[i];
      if (next.offset != rawEnd) break;
      if (next.timeUs - first.timeUs > 2000000) break;
      if (batchBytes + next.size > maxBatchBytes) break;
      batch.add(next);
      rawEnd = next.end;
      batchBytes += next.size;
    }
    return MediaSpan(
      start: offset,
      end: rawEnd,
      samples: batch,
      rawStart: first.offset,
      rawEnd: rawEnd,
    );
  }

  @override
  Future<List<CencSample>> samplesUpTo(
    Duration duration, {
    CancelToken? cancel,
  }) async {
    final limitUs = duration.inMicroseconds;
    final result = <CencSample>[];
    for (final fragment in fragments) {
      if (fragment.startUs >= limitUs) break;
      final samples = await _ensureFragment(fragment, cancel: cancel);
      for (final sample in samples) {
        if (sample.timeUs < limitUs) result.add(sample);
      }
    }
    result.sort((a, b) => a.offset.compareTo(b.offset));
    return result;
  }
}

/// 服务器从媒体布局读取到的一段输出计划。
class MediaSpan {
  const MediaSpan({
    required this.start,
    required this.end,
    this.patched,
    this.samples,
    this.rawStart,
    this.rawEnd,
  });

  final int start;
  final int end;

  /// 已修复为明文格式的 moov / 头部字节。
  final Uint8List? patched;

  /// 位于 [rawStart, rawEnd) 内、需要解密的样本。
  final List<CencSample>? samples;
  final int? rawStart;
  final int? rawEnd;
}

/// 解密一个已经读入内存的加密样本，返回与输入等长的明文。
Uint8List decryptCencSample(
  Uint8List key,
  CencSample sample,
  Uint8List encrypted,
) {
  if (sample.iv.isEmpty) {
    throw const FormatException('加密样本缺少 IV');
  }
  final counter = Aes128Ctr(key, sample.iv);
  final subsamples = sample.subsamples;
  if (subsamples == null || subsamples.isEmpty) {
    return counter.process(encrypted);
  }
  final output = Uint8List(encrypted.length);
  var cursor = 0;
  for (final sub in subsamples) {
    final clear = math.min(sub.clearBytes, encrypted.length - cursor);
    if (clear > 0) {
      output.setRange(cursor, cursor + clear, encrypted, cursor);
      cursor += clear;
    }
    final enc = math.min(sub.encryptedBytes, encrypted.length - cursor);
    if (enc <= 0) continue;
    final plain = counter.process(
      Uint8List.sublistView(encrypted, cursor, cursor + enc),
    );
    output.setRange(cursor, cursor + enc, plain);
    cursor += enc;
  }
  if (cursor < encrypted.length) {
    output.setRange(cursor, encrypted.length, encrypted, cursor);
  }
  return output;
}
