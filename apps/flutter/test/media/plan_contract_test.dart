import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/core/media/plan.dart';

Map<String, dynamic> _fullPlanJson() => {
  'planVersion': 1,
  'platform': 'bilibili',
  'kind': 'video',
  'title': '固定样本',
  'desc': '作品描述',
  'author': '作者',
  'cover': 'https://example.com/cover.jpg',
  'coverFileName': '固定样本_封面.jpg',
  'durationMs': 12000,
  'publishedAt': 1700000000000,
  'format': 'dash',
  'requiresMerge': true,
  'authRequired': false,
  'expiresAt': 1800000000000,
  'archiveBase': 'B站_作者_固定样本',
  'notices': ['提示一', '提示二'],
  'qualityFallback': true,
  'live': {
    'detected': true,
    'motionAvailable': true,
    'provider': 'local',
    'reason': 'NO_CREDENTIAL',
  },
  'assets': [
    {
      'index': 0,
      'role': 'video',
      'label': '1920×1080',
      'fileName': '固定样本.mp4',
      'url': 'https://example.com/video.mp4',
      'fetchUrl': 'https://example.com/video.mp4',
      'backupUrls': ['https://example.com/backup.mp4'],
      'segmentUrls': ['https://example.com/segment.m4s'],
      'size': 1024,
      'width': 1920,
      'height': 1080,
      'codec': 'avc1',
      'bitrate': 1200000,
      'headers': {'referer': 'https://www.bilibili.com/'},
      'hasAudio': true,
      'extractFromIndex': 0,
      'unavailableReason': 'NO_CORS',
    },
  ],
};

Set<String> _enumOf(Object? schemaNode) {
  final map = (schemaNode as Map).cast<String, dynamic>();
  return (map['enum'] as List).cast<String>().toSet();
}

void main() {
  final schema = jsonDecode(
    File('../../packages/contract/schema/media-plan.schema.json')
        .readAsStringSync(),
  ) as Map<String, dynamic>;
  final rootProps = (schema['properties'] as Map).cast<String, dynamic>();
  final definitions = (schema['definitions'] as Map).cast<String, dynamic>();
  final assetSchema = (definitions['asset'] as Map).cast<String, dynamic>();
  final assetProps = (assetSchema['properties'] as Map).cast<String, dynamic>();
  final liveSchema = (rootProps['live'] as Map).cast<String, dynamic>();
  final liveProps = (liveSchema['properties'] as Map).cast<String, dynamic>();

  test('全字段样本覆盖 schema 顶层、live 与 asset 字段', () {
    final plan = _fullPlanJson();
    expect(plan.keys.toSet(), rootProps.keys.toSet());
    expect((plan['live'] as Map).keys.toSet(), liveProps.keys.toSet());
    final asset = (plan['assets'] as List).single as Map;
    expect(asset.keys.toSet(), assetProps.keys.toSet());
  });

  test('Dart fromJson/toJson 覆盖 schema 全部字段', () {
    final plan = MediaPlan.fromJson(_fullPlanJson());
    final out = plan.toJson();

    expect(out.keys.toSet(), rootProps.keys.toSet());
    expect((out['live'] as Map).keys.toSet(), liveProps.keys.toSet());
    final asset = (out['assets'] as List).single as Map;
    expect(asset.keys.toSet(), assetProps.keys.toSet());

    expect(out['planVersion'], 1);
    expect(out['coverFileName'], '固定样本_封面.jpg');
    expect(out['expiresAt'], 1800000000000);
    expect(out['qualityFallback'], isTrue);
    expect(asset['backupUrls'], ['https://example.com/backup.mp4']);
    expect(asset['segmentUrls'], ['https://example.com/segment.m4s']);
    expect(asset['extractFromIndex'], 0);
    expect(asset['unavailableReason'], 'NO_CORS');
  });

  test('Dart 模型枚举值与 schema 枚举一致', () {
    expect(
      MediaPlanKind.values.map((value) => value.name).toSet(),
      _enumOf(rootProps['kind']),
    );
    expect(
      MediaAssetRole.values.map((value) => value.name).toSet(),
      _enumOf(assetProps['role']),
    );
    expect({
      MediaPlanFormat.progressive,
      MediaPlanFormat.dash,
      MediaPlanFormat.image,
      MediaPlanFormat.live,
    }, _enumOf(rootProps['format']));

    for (final kind in _enumOf(rootProps['kind'])) {
      final parsed = MediaPlan.fromJson({..._fullPlanJson(), 'kind': kind});
      expect(parsed.kind.name, kind);
    }
    for (final role in _enumOf(assetProps['role'])) {
      final json = _fullPlanJson();
      final assets = (json['assets'] as List).cast<Map<String, dynamic>>();
      json['assets'] = [
        {...assets.single, 'role': role},
      ];
      final parsed = MediaPlan.fromJson(json);
      expect(parsed.assets.single.role.name, role);
    }
  });
}
