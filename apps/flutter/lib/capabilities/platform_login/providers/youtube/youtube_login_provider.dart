import '../../../music_feed/music_feed_http.dart';
import '../../../music_feed/music_feed_types.dart';
import '../../../music_feed/sources/youtube/youtube_account.dart';
import '../../../music_feed/sources/youtube/youtube_credential.dart';
import '../../platform_login_types.dart';

/// YouTube 音乐账号登录：只支持粘贴浏览器 Cookie（含 `SAPISID`）。
///
/// 音乐账号凭据只保存到本机保险库 `platform_login:youtube`，与解析页的平台
/// Cookie 互不影响；凭据不打印、不回显。
class YoutubeLoginProvider
    implements
        PlatformLoginProvider,
        PlatformManualLoginProvider,
        PlatformManualOnlyLoginProvider {
  YoutubeLoginProvider({
    PlatformLoginTransport? transport,
    DateTime Function()? now,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now;

  static const String providerId = 'youtube';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;

  @override
  String get id => providerId;

  @override
  String get name => 'YouTube';

  @override
  PlatformLoginCategory get category => PlatformLoginCategory.music;

  @override
  String get manualLoginLabel => '粘贴 Cookie 登录';

  @override
  String get manualLoginHint =>
      '在浏览器打开 youtube.com 登录后，复制包含 SAPISID、SID、HSID、SSID、APISID 以及 __Secure-1PSIDTS / __Secure-3PSIDTS 的完整 Cookie 粘贴到这里';

  @override
  String get manualLoginInputHint => 'SAPISID=...; SID=...; HSID=...';

  @override
  Future<PlatformQrLogin> createQrLogin() async {
    throw const PlatformLoginException(
      'UNSUPPORTED',
      'YouTube 仅支持粘贴 Cookie 登录',
    );
  }

  @override
  Future<PlatformQrStatus> pollQrLogin(PlatformQrLogin login) async {
    return const PlatformQrStatus.expired();
  }

  @override
  Future<PlatformLoginResult> loginWithManualCredential(String input) async {
    final credential = parseYoutubeCookieHeader(input);
    if (credential == null) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '需要粘贴包含 SAPISID 的 YouTube Cookie',
      );
    }
    try {
      final result = await _fetchProfileWithCredential(credential);
      return PlatformLoginResult(
        credential: result.$1.toJsonString(),
        profile: result.$2,
      );
    } on PlatformLoginException catch (failure) {
      if (failure.code == 'AUTH_EXPIRED' ||
          failure.code == 'INVALID_CREDENTIAL') {
        throw const PlatformLoginException(
          'INVALID_CREDENTIAL',
          'Cookie 无效或已过期，请重新获取',
        );
      }
      rethrow;
    }
  }

  @override
  Future<PlatformLoginResult> fetchProfile(
    String credential, {
    bool forceRefresh = false,
  }) async {
    final parsed = YoutubeCredential.tryParse(credential);
    if (parsed == null || !parsed.isValid) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '登录状态无效，请重新粘贴 Cookie',
      );
    }
    final result = await _fetchProfileWithCredential(parsed);
    return PlatformLoginResult(
      credential: result.$1.toJsonString(),
      profile: result.$2,
    );
  }

  Future<(YoutubeCredential, PlatformAccountProfile)>
  _fetchProfileWithCredential(YoutubeCredential credential) async {
    final api = YoutubeAccountApi(
      transport: _transport,
      credential: credential,
      now: _now,
    );
    try {
      final profile = await api.fetchProfile();
      final updated = credential.copyWith(
        channelId: profile.channelId,
        nickname: profile.nickname,
        avatarUrl: profile.avatarUrl,
      );
      return (
        updated,
        PlatformAccountProfile(
          id: profile.channelId,
          nickname: profile.nickname,
        ),
      );
    } on MusicFeedException catch (failure) {
      switch (failure.code) {
        case 'AUTH_EXPIRED':
        case 'AUTH_REQUIRED':
          throw const PlatformLoginException(
            'AUTH_EXPIRED',
            '登录状态已失效，请重新粘贴 Cookie',
          );
        case 'TIMEOUT':
          throw const PlatformLoginException('TIMEOUT', '请求超时，请检查网络后重试');
        case 'NETWORK':
          throw const PlatformLoginException('NETWORK', '网络连接失败，请检查网络后重试');
        case 'BAD_RESPONSE':
          throw const PlatformLoginException('BAD_RESPONSE', '账号资料读取失败，请稍后重试');
        default:
          throw const PlatformLoginException('UPSTREAM', 'YouTube 暂时不可用，请稍后重试');
      }
    } catch (_) {
      throw const PlatformLoginException('NETWORK', '网络连接失败，请检查网络后重试');
    }
  }

  @override
  bool acceptsCredential(String credential) {
    final parsed = YoutubeCredential.tryParse(credential);
    return parsed != null && parsed.isValid;
  }

  @override
  void cancelQrLogin(PlatformQrLogin login) {}

  @override
  Future<void> close() async {
    if (_ownsTransport) await _transport.close();
  }
}
