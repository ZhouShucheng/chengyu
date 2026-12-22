import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:qr/qr.dart';

/// 新版 PC 客户端扫码登录二维码内容：`st.music.163.com/st/platform/scanlogin`。
///
/// `chainId` 携带设备标识与时间戳，避免手机端把本次扫码识别为旧网页登录或
/// 提示设备环境异常。
String neteaseScanLoginUrl({
  required String unikey,
  required String deviceId,
  required DateTime now,
}) {
  return Uri.https('st.music.163.com', '/st/platform/scanlogin', {
    'codekey': unikey,
    'chainId': 'v1_${deviceId}_pc_login_${now.millisecondsSinceEpoch}',
    'hdw_device': 'pc',
    'hdw_appid': 'pc',
    'hitExp': '1',
  }).toString();
}

/// 把文本编码成二维码 PNG（灰度、带白边），返回 `data:image/png;base64,...`。
///
/// 网易云扫码登录只提供二维码内容（登录页地址），由客户端本地生成图片，
/// 不请求第三方二维码服务。
String neteaseQrPngDataUrl(String text, {int scale = 8, int margin = 4}) {
  final code = QrCode(
    payload: QrPayload.fromString(text),
    errorCorrectLevel: QrErrorCorrectLevel.medium,
  );
  final image = QrImage(code);
  final modules = image.moduleCount;
  final size = (modules + margin * 2) * scale;
  final raw = Uint8List((size + 1) * size);
  var offset = 0;
  for (var y = 0; y < size; y += 1) {
    raw[offset] = 0; // PNG filter: none
    offset += 1;
    final moduleY = y ~/ scale - margin;
    for (var x = 0; x < size; x += 1) {
      final moduleX = x ~/ scale - margin;
      final dark =
          moduleY >= 0 &&
          moduleY < modules &&
          moduleX >= 0 &&
          moduleX < modules &&
          image.isDark(moduleY, moduleX);
      raw[offset] = dark ? 0 : 255;
      offset += 1;
    }
  }
  final compressed = const ZLibEncoder().encode(raw);
  final png = _encodePng(size, size, compressed);
  return 'data:image/png;base64,${base64Encode(png)}';
}

Uint8List _encodePng(int width, int height, List<int> idat) {
  final builder = BytesBuilder(copy: false);
  builder.add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  final ihdr = BytesBuilder(copy: false);
  ihdr.add(_uint32(width));
  ihdr.add(_uint32(height));
  ihdr.add(const [8, 0, 0, 0, 0]); // 8-bit grayscale, no interlace
  _writeChunk(builder, 'IHDR', ihdr.takeBytes());
  _writeChunk(builder, 'IDAT', idat);
  _writeChunk(builder, 'IEND', const []);
  return builder.takeBytes();
}

void _writeChunk(BytesBuilder out, String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  out.add(_uint32(data.length));
  out.add(typeBytes);
  out.add(data);
  final crcInput = Uint8List(typeBytes.length + data.length)
    ..setRange(0, typeBytes.length, typeBytes)
    ..setRange(typeBytes.length, typeBytes.length + data.length, data);
  out.add(_uint32(getCrc32(crcInput) & 0xffffffff));
}

List<int> _uint32(int value) => [
  (value >> 24) & 0xff,
  (value >> 16) & 0xff,
  (value >> 8) & 0xff,
  value & 0xff,
];
