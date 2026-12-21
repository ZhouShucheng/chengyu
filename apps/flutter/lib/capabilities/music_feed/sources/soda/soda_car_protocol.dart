/// 汽水音乐车机开放平台（open.douyin.com /api/luna/v1/platform）公共参数。
const String sodaCarClientKey = 'aw4bbxfujo741d09';
const String sodaCarSignature = 'cf9024ea72d9c71813238b13ea107a3d';
const String sodaCarUserAgent = 'LunaOpenSDK/1.0.10';
const String sodaCarPlatformPrefix = '/api/luna/v1/platform';
const String sodaCarScope =
    'user_info,luna.openapi.platform.interaction,'
    'luna.openapi.platform.me_tab,luna.commerce.openapi_platform.vip_info';

Map<String, String> sodaCarPlatformParams(
  String deviceId, {
  required DateTime now,
  required int nonce,
}) {
  final timestamp = (now.millisecondsSinceEpoch ~/ 1000).toString();
  return {
    'aid': '765213',
    'app_id': '765213',
    'app_name': 'byte_autoservice_lite',
    'version_code': '100010',
    'version_name': '1.0.10',
    'channel': 'bydSong',
    'sdk_aid': '753999',
    'caller_name': 'luna_open_sdk',
    'sdk_version_code': '100000100',
    'sdk_version_name': '0.0.1',
    'sdk_channel': 'Test',
    'vehicle_type': 'BYD',
    'device_brand': 'BYD',
    'device_type': 'BYD',
    'device_platform': 'android',
    'resolution': '1920x1080',
    'os_version': '13',
    'ac': 'wifi',
    'device_id': deviceId,
    'did': deviceId,
    'iid': deviceId,
    'vehicle_id': 'qishui-$deviceId',
    '_timestamp': timestamp,
    '_nonce': '$nonce',
  };
}
