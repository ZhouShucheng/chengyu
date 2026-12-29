import 'package:flutter/services.dart';

import '../files/app_files.dart';
import 'share_types.dart';

/// `chengyu/share`：Android 侧用 FileProvider 把文件交给系统分享面板。
class ChannelMediaShare implements MediaShare {
  const ChannelMediaShare();

  static const MethodChannel _channel = MethodChannel('chengyu/share');

  @override
  bool get supported => true;

  @override
  Future<void> shareFile(DownloadLocation location, {String? title}) async {
    await _channel.invokeMethod<void>('shareFile', {
      'uri': location.value,
      'isContentUri': location.isContentUri,
      'title': title ?? '',
    });
  }
}

MediaShare createMediaShare() => const ChannelMediaShare();
