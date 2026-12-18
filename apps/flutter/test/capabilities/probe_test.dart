import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/probe/probe.dart';

void main() {
  test('解析 PNG 宽高', () {
    final data = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // signature
      0x00, 0x00, 0x00, 0x0D, // length
      0x49, 0x48, 0x44, 0x52, // IHDR
      0x00, 0x00, 0x06, 0xA0, // width 1696
      0x00, 0x00, 0x0A, 0x00, // height 2560
    ];
    final info = probeImageDimensions(data)!;
    expect(info.width, 1696);
    expect(info.height, 2560);
  });

  test('解析 GIF 宽高', () {
    final data = <int>[
      ...'GIF89a'.codeUnits,
      0xA0, 0x06, // width 1696
      0x00, 0x0A, // height 2560
    ];
    final info = probeImageDimensions(data)!;
    expect(info.width, 1696);
    expect(info.height, 2560);
  });

  test('解析 JPEG 宽高', () {
    final data = <int>[
      0xFF, 0xD8,
      0xFF, 0xC0, 0x00, 0x11, 0x08,
      0x0A, 0x00, // height 2560
      0x06, 0xA0, // width 1696
      0x03, 0x01, 0x22, 0x00,
    ];
    final info = probeImageDimensions(data)!;
    expect(info.width, 1696);
    expect(info.height, 2560);
  });

  test('解析 WebP VP8X 宽高', () {
    final data = <int>[
      ...'RIFF'.codeUnits, 0x1A, 0, 0, 0,
      ...'WEBP'.codeUnits,
      ...'VP8X'.codeUnits, 0x0A, 0, 0, 0,
      0x00, 0x00, 0x00, 0x00,
      0x9F, 0x06, 0x00, // width - 1 = 1695
      0xFF, 0x09, 0x00, // height - 1 = 2559
    ];
    final info = probeImageDimensions(data)!;
    expect(info.width, 1696);
    expect(info.height, 2560);
  });

  test('不认识的格式返回 null', () {
    expect(probeImageDimensions([1, 2, 3, 4]), isNull);
  });
}
