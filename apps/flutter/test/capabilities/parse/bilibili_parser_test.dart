import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/src/bilibili/api.dart';
import 'package:chengyu_app/capabilities/parse/src/bilibili/direct.dart';
import 'package:chengyu_app/capabilities/parse/src/bilibili/resolve.dart';
import 'package:chengyu_app/capabilities/parse/src/bilibili/url.dart';

DashStream _stream({
  int id = 1,
  int bandwidth = 1000,
  int width = 640,
  int height = 360,
  int codecid = 7,
}) {
  return DashStream(
    id: id,
    baseUrl: 'https://cdn.bilivideo.com/video.m4s',
    bandwidth: bandwidth,
    width: width,
    height: height,
    codecid: codecid,
  );
}

void main() {
  test('解析 BV / av / 分 P / 动态 / opus', () {
    expect(
      parseTarget(
        Uri.parse('https://www.bilibili.com/video/BV1GJ411x7h7/?p=2'),
      ),
      const BilibiliTarget.video(bvid: 'BV1GJ411x7h7', page: 2),
    );
    expect(
      parseTarget(Uri.parse('https://m.bilibili.com/video/av80433022')),
      const BilibiliTarget.video(aid: 80433022, page: 1),
    );
    expect(
      parseTarget(
        Uri.parse('https://www.bilibili.com/video/BV1GJ411x7h7/?p=bad'),
      ),
      const BilibiliTarget.video(bvid: 'BV1GJ411x7h7', page: 1),
    );
    expect(
      parseTarget(
        Uri.parse('https://t.bilibili.com/1231980045693616162?share=1'),
      ),
      const BilibiliTarget.dynamic('1231980045693616162'),
    );
    expect(
      parseTarget(
        Uri.parse('https://www.bilibili.com/opus/610741557766543149'),
      ),
      const BilibiliTarget.dynamic('610741557766543149'),
    );
    expect(extractUrl('【标题】 https://b23.tv/abc 复制此链接'), 'https://b23.tv/abc');
    expect(extractUrl('https://example.com/video/BV1'), null);
    expect(isBilibiliVideoHost('cn-gdgz-gd-bcache-10.bilivideo.com'), true);
    expect(isBilibiliVideoHost('upos-sz-mirrorakam.akamaized.net'), true);
    expect(isBilibiliVideoHost('bf488.v.smtcdns.com'), true);
    expect(isBilibiliVideoHost('b-baaa.edge.mountaintoys.cn'), true);
    expect(isBilibiliImageHost('i0.hdslb.com'), true);
    expect(isBilibiliImageHost('evil.example.com'), false);
    expect(safeBaseName('#辣妹穿搭', 'bilibili_1'), '辣妹穿搭');
    expect(
      normalizeMediaUrl('http://i0.hdslb.com/a.jpg'),
      'https://i0.hdslb.com/a.jpg',
    );
    expect(bilibiliDirectNotice, 'B 站 1080P 及以上需要完整版软件合流下载');
  });

  test('DASH 选流：分辨率、档位、编码与音频码率', () {
    final best = pickDashVideo([
      _stream(width: 1920, height: 1080, bandwidth: 900, codecid: 12),
      _stream(width: 1920, height: 1080, bandwidth: 800, codecid: 7),
      _stream(width: 1280, height: 720, bandwidth: 1200, codecid: 7),
    ]);
    expect(best?.width, 1920);
    expect(best?.codecid, 7);
    expect(best?.bandwidth, 800);
    final streams = [
      _stream(width: 3840, height: 2160, bandwidth: 5000, codecid: 12),
      _stream(width: 1920, height: 1080, bandwidth: 900, codecid: 7),
      _stream(width: 1280, height: 720, bandwidth: 700, codecid: 7),
    ];
    expect(pickDashVideo(streams, 1080)?.height, 1080);
    expect(pickDashVideo(streams, 720)?.height, 720);
    expect(pickDashVideo(streams, 2160)?.height, 2160);
    expect(pickDashVideo(streams)?.height, 2160);
    expect(
      pickDashVideo([
        _stream(width: 1920, height: 1080),
        _stream(width: 1280, height: 720),
      ], 480)?.height,
      720,
    );
    final vertical = [
      _stream(width: 1080, height: 1920, bandwidth: 900),
      _stream(width: 720, height: 1280, bandwidth: 600),
    ];
    expect(pickDashVideo(vertical, 720)?.height, 1280);
    expect(pickDashVideo(vertical, 1080)?.height, 1920);
    final audio = pickDashAudio([
      _stream(id: 30216, bandwidth: 43962),
      _stream(id: 30280, bandwidth: 203786),
    ]);
    expect(audio?.id, 30280);
    final avc = pickDashVideo([
      _stream(id: 80, width: 1920, height: 1080, bandwidth: 3000, codecid: 13),
      _stream(id: 80, width: 1920, height: 1080, bandwidth: 2000, codecid: 12),
      _stream(id: 80, width: 1920, height: 1080, bandwidth: 1000, codecid: 7),
    ]);
    expect(avc?.codecid, 7);
    final qn = pickDashVideo([
      _stream(id: 116, width: 1920, height: 1080, bandwidth: 900, codecid: 12),
      _stream(id: 80, width: 1920, height: 1080, bandwidth: 800, codecid: 7),
    ]);
    expect(qn?.id, 116);
    expect(qn?.codecid, 12);
  });

  test('动态图片过滤非 B 站域名并去重', () {
    const major = DynamicMajor(
      draw: DynamicDraw(
        items: [
          DynamicImage(
            src: 'http://i0.hdslb.com/a.png',
            width: 100,
            height: 200,
          ),
          DynamicImage(
            src: 'http://i0.hdslb.com/a.png',
            width: 100,
            height: 200,
          ),
          DynamicImage(
            src: 'https://evil.example.com/b.png',
            width: 1,
            height: 1,
          ),
        ],
      ),
      opus: DynamicOpus(
        pics: [
          DynamicImage(
            url: 'https://i1.hdslb.com/c.jpg',
            width: 300,
            height: 400,
          ),
        ],
      ),
    );
    final images = collectDynamicImages(major);
    expect(images.map((image) => image.url), [
      'http://i0.hdslb.com/a.png',
      'https://i1.hdslb.com/c.jpg',
    ]);
  });
}
