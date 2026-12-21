import '../music_feed/music_feed_types.dart';

/// 平台登录与手动导入登录态的通用数据契约。
///
/// 具体平台的接口实现放在 `providers/<platform>/`，界面与控制器只依赖这里的
/// 抽象，不依赖某个音乐平台或推荐源。
class PlatformLoginException implements Exception {
  const PlatformLoginException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

class PlatformAccountProfile {
  const PlatformAccountProfile({
    this.id = '',
    this.nickname = '',
    this.isVip = false,
    this.vipStage = '',
  });

  final String id;
  final String nickname;
  final bool isVip;
  final String vipStage;

  String get displayName {
    final trimmed = nickname.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final accountId = id.trim();
    return accountId.isEmpty ? '已登录' : accountId;
  }
}

/// 手动导入并校验成功后的平台登录凭据与账号资料。
class PlatformImportedCredential {
  const PlatformImportedCredential({
    required this.credential,
    required this.profile,
  });

  /// 规范化后的不透明登录凭据，由控制器保存到本机保险库。
  final String credential;

  final PlatformAccountProfile profile;
}

/// 一个平台登录提供方：手动导入登录态、校验凭据与读取账号资料。
abstract interface class PlatformLoginProvider {
  String get id;
  String get name;

  /// 导入弹窗输入框的提示文案。
  String get importHint;

  /// 解析并校验用户粘贴的登录信息，返回规范化凭据与账号资料。
  Future<PlatformImportedCredential> importCredential(String raw);

  Future<PlatformAccountProfile> fetchProfile(String credential);

  Future<void> close();
}

/// 供平台实现复用的底层网络请求类型（与推荐音源共用匿名 JSON 传输层）。
typedef PlatformLoginHttpRequest = MusicFeedHttpRequest;
typedef PlatformLoginHttpResponse = MusicFeedHttpResponse;
typedef PlatformLoginTransport = MusicFeedTransport;
