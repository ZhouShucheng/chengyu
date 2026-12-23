import 'music_feed_source.dart';
import 'music_feed_types.dart';
import 'sources/bilibili/bilibili_identity.dart';
import 'sources/bilibili/bilibili_source.dart';
import 'sources/custom/custom_contract_source.dart';
import 'sources/local/local_source.dart';
import 'sources/netease/netease_identity.dart';
import 'sources/netease/netease_source.dart';
import 'sources/qq/qq_identity.dart';
import 'sources/qq/qq_source.dart';
import 'sources/soda/soda_identity.dart';
import 'sources/soda/soda_source.dart';
import 'sources/youtube/youtube_identity.dart';
import 'sources/youtube/youtube_source.dart';

/// 内置推荐音源注册表：设置页与控制器只通过这里发现 / 创建音源。
///
/// 新增平台时，在 `sources/<platform>/` 实现 [MusicFeedSource] 并在这里登记，
/// 不改播放器与已有平台目录。
class MusicFeedRegistry {
  MusicFeedRegistry._();

  /// 本地来源由客户端把本地音乐库与已下载音频合并成推荐队列，不发起网络请求。
  static const MusicFeedSourceInfo localSourceInfo = LocalMusicFeedSource.info;

  static const List<MusicFeedSourceInfo> descriptors = [
    localSourceInfo,
    SodaMusicFeedSource.sourceInfo,
    QqMusicFeedSource.sourceInfo,
    NeteaseMusicFeedSource.sourceInfo,
    BilibiliMusicFeedSource.sourceInfo,
    YoutubeMusicFeedSource.sourceInfo,
    CustomContractSource.sourceInfo,
  ];

  static MusicFeedSourceInfo descriptor(String id) {
    for (final descriptor in descriptors) {
      if (descriptor.id == id) return descriptor;
    }
    return localSourceInfo;
  }

  static MusicFeedSource create(
    String id, {
    String baseUrl = '',
    String token = '',
    MusicFeedTransport? transport,
    SodaIdentityStore? sodaIdentityStore,
    String sodaCredential = '',
    QqIdentityStore? qqIdentityStore,
    String qqCredential = '',
    String Function()? qqCredentialProvider,
    NeteaseIdentityStore? neteaseIdentityStore,
    String neteaseCredential = '',
    String Function()? neteaseCredentialProvider,
    BilibiliIdentityStore? bilibiliIdentityStore,
    String bilibiliCredential = '',
    String Function()? bilibiliCredentialProvider,
    YoutubeIdentityStore? youtubeIdentityStore,
    String youtubeCredential = '',
    String Function()? youtubeCredentialProvider,
    String youtubeSignUrl = '',
    String youtubeSignToken = '',
  }) {
    switch (id) {
      case 'custom':
        return CustomContractSource(
          baseUrl: baseUrl,
          token: token,
          transport: transport,
        );
      case 'soda':
        return SodaMusicFeedSource(
          transport: transport,
          identityStore: sodaIdentityStore,
          sodaCredential: sodaCredential,
        );
      case 'qq':
        return QqMusicFeedSource(
          transport: transport,
          identityStore: qqIdentityStore,
          qqCredential: qqCredential,
          credentialProvider: qqCredentialProvider,
        );
      case 'netease':
        return NeteaseMusicFeedSource(
          transport: transport,
          identityStore: neteaseIdentityStore,
          neteaseCredential: neteaseCredential,
          credentialProvider: neteaseCredentialProvider,
        );
      case 'bilibili':
        return BilibiliMusicFeedSource(
          transport: transport,
          identityStore: bilibiliIdentityStore,
          bilibiliCredential: bilibiliCredential,
          credentialProvider: bilibiliCredentialProvider,
        );
      case 'youtube':
        return YoutubeMusicFeedSource(
          transport: transport,
          identityStore: youtubeIdentityStore,
          youtubeCredential: youtubeCredential,
          credentialProvider: youtubeCredentialProvider,
          youtubeSignUrl: youtubeSignUrl,
          youtubeSignToken: youtubeSignToken,
        );
      default:
        throw UnsupportedError('推荐源 $id 不支持在线加载');
    }
  }
}
