import '../../core/media/cancel.dart';
import 'clip_types.dart';

class UnsupportedClipRangeProxy implements ClipRangeProxy {
  const UnsupportedClipRangeProxy();

  @override
  bool get supported => false;

  @override
  Future<ClipProxySession> open({
    required ClipSource source,
    required CancelToken cancel,
    required void Function(int bytes) onBytes,
  }) async => throw const ClipProxyUnsupported('当前平台不支持分段下载');
}

ClipRangeProxy createClipRangeProxy() => const UnsupportedClipRangeProxy();
