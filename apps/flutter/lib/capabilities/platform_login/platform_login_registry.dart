import '../music_feed/sources/soda/soda_identity.dart';
import 'platform_login_types.dart';
import 'providers/bilibili/bilibili_login_provider.dart';
import 'providers/netease/netease_login_provider.dart';
import 'providers/qq/qq_login_provider.dart';
import 'providers/soda/soda_login_provider.dart';
import 'providers/youtube/youtube_login_provider.dart';

/// 平台登录提供方注册表：设置页「平台登录管理」按这里登记的提供方展示。
///
/// 新增平台时在 `providers/<id>/` 实现 [PlatformLoginProvider] 并在这里登记，
/// 不改登录管理页与扫码弹窗。
class PlatformLoginRegistry {
  PlatformLoginRegistry._();

  static List<PlatformLoginProvider> createDefaultProviders({
    PlatformLoginTransport? transport,
    SodaIdentityStore? sodaIdentityStore,
  }) => [
    SodaLoginProvider(transport: transport, identityStore: sodaIdentityStore),
    QqLoginProvider(transport: transport),
    NeteaseLoginProvider(transport: transport),
    BilibiliLoginProvider(transport: transport),
    YoutubeLoginProvider(transport: transport),
  ];
}
