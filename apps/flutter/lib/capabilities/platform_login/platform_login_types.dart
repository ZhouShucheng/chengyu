import 'dart:convert';
import 'dart:typed_data';

import '../music_feed/music_feed_types.dart';

/// 平台登录与扫码流程的通用数据契约。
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

class PlatformQrLogin {
  const PlatformQrLogin({
    required this.token,
    required this.imageDataUrl,
    required this.expireAt,
    this.title = '扫码登录',
    this.description = '请使用对应 App 扫码验证',
  });

  final String token;

  /// 平台返回的二维码图片 data URL（例如 `data:image/png;base64,...`）。
  final String imageDataUrl;

  /// 二维码过期时间；有效期内二维码不变，可截图后去平台 App 扫码。
  final DateTime expireAt;
  final String title;
  final String description;
}

enum PlatformQrStatusKind {
  waiting,
  scanned,
  confirmed,
  expired,
  cancelled,
  failed,
}

/// 平台登录成功或资料刷新后的不透明凭据与账号资料。
class PlatformLoginResult {
  const PlatformLoginResult({required this.credential, required this.profile});

  /// 由平台 provider 解析的不透明凭据字符串，只保存到本机保险库。
  final String credential;

  final PlatformAccountProfile profile;
}

class PlatformQrStatus {
  const PlatformQrStatus(this.kind, {this.result, this.message = ''});

  const PlatformQrStatus.waiting() : this(PlatformQrStatusKind.waiting);

  const PlatformQrStatus.scanned() : this(PlatformQrStatusKind.scanned);

  const PlatformQrStatus.confirmed(PlatformLoginResult result)
    : this(PlatformQrStatusKind.confirmed, result: result);

  const PlatformQrStatus.expired() : this(PlatformQrStatusKind.expired);

  const PlatformQrStatus.cancelled() : this(PlatformQrStatusKind.cancelled);

  const PlatformQrStatus.failed(String message)
    : this(PlatformQrStatusKind.failed, message: message);

  final PlatformQrStatusKind kind;
  final PlatformLoginResult? result;
  final String message;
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

/// 平台登录所属分类：设置 → 平台登录管理按此分 Tab 展示。
enum PlatformLoginCategory { parse, music }

/// 一个平台登录提供方：二维码创建、状态轮询与账号资料读取。
abstract interface class PlatformLoginProvider {
  String get id;
  String get name;
  PlatformLoginCategory get category;

  Future<PlatformQrLogin> createQrLogin();

  Future<PlatformQrStatus> pollQrLogin(PlatformQrLogin login);

  /// 读取账号资料；凭据需要续期时返回更新后的凭据。
  ///
  /// [forceRefresh] 为 true 时即使未临近过期也先换取新票据（账号接口返回
  /// 登录失效错误时使用一次）。
  Future<PlatformLoginResult> fetchProfile(
    String credential, {
    bool forceRefresh = false,
  });

  /// 本机保存的凭据是否仍符合当前登录协议；旧格式会在初始化时清理。
  bool acceptsCredential(String credential);

  void cancelQrLogin(PlatformQrLogin login);

  Future<void> close();
}

/// 可选能力：无法扫码时手动粘贴平台凭据（例如浏览器登录后的 Cookie）登录。
abstract interface class PlatformManualLoginProvider {
  /// 登录入口与弹窗标题文案。
  String get manualLoginLabel;

  /// 输入框下方的使用说明。
  String get manualLoginHint;

  /// 输入框占位提示。
  String get manualLoginInputHint;

  /// 校验并换取登录结果；输入无效或过期时抛出 [PlatformLoginException]。
  Future<PlatformLoginResult> loginWithManualCredential(String input);
}

/// 可选能力：只支持粘贴凭据登录，不提供二维码扫码。
///
/// 登录管理页与通用登录弹窗据此直接打开手动登录入口，不请求二维码。
abstract interface class PlatformManualOnlyLoginProvider {}

/// 解析 `data:image/...;base64,...` 二维码图片；非图片或损坏返回 null。
Uint8List? decodePlatformQrImage(String dataUrl) {
  final comma = dataUrl.indexOf(',');
  if (comma <= 0) return null;
  final header = dataUrl.substring(0, comma).toLowerCase();
  if (!header.startsWith('data:image/') || !header.contains(';base64')) {
    return null;
  }
  try {
    final bytes = base64Decode(dataUrl.substring(comma + 1).trim());
    return bytes.isEmpty ? null : Uint8List.fromList(bytes);
  } catch (_) {
    return null;
  }
}

/// 供平台实现复用的底层网络请求类型（与推荐音源共用匿名 JSON 传输层）。
typedef PlatformLoginHttpRequest = MusicFeedHttpRequest;
typedef PlatformLoginHttpResponse = MusicFeedHttpResponse;
typedef PlatformLoginTransport = MusicFeedTransport;
