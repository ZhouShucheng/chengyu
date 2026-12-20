import 'music_feed_source.dart';
import 'music_feed_types.dart';
import 'sources/custom/custom_contract_source.dart';
import 'sources/soda/soda_source.dart';

/// 内置推荐音源注册表：设置页与控制器只通过这里发现 / 创建音源。
///
/// 以后新增 QQ 音乐、网易云音乐时，在 `sources/<platform>/` 实现
/// [MusicFeedSource] 并在这里登记，不改播放器与已有平台目录。
class MusicFeedRegistry {
  MusicFeedRegistry._();

  static const List<MusicFeedSourceInfo> descriptors = [
    SodaMusicFeedSource.sourceInfo,
    CustomContractSource.sourceInfo,
  ];

  static MusicFeedSourceInfo descriptor(String id) {
    for (final descriptor in descriptors) {
      if (descriptor.id == id) return descriptor;
    }
    return SodaMusicFeedSource.sourceInfo;
  }

  static MusicFeedSource create(
    String id, {
    String baseUrl = '',
    String token = '',
    MusicFeedTransport? transport,
  }) {
    switch (id) {
      case 'custom':
        return CustomContractSource(
          baseUrl: baseUrl,
          token: token,
          transport: transport,
        );
      case 'soda':
      default:
        return SodaMusicFeedSource(transport: transport);
    }
  }
}
