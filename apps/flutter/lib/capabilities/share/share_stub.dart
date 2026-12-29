import '../files/app_files.dart';
import 'share_types.dart';

class UnsupportedMediaShare implements MediaShare {
  const UnsupportedMediaShare();

  @override
  bool get supported => false;

  @override
  Future<void> shareFile(DownloadLocation location, {String? title}) =>
      Future.error(UnsupportedError('当前平台不支持分享文件'));
}

MediaShare createMediaShare() => const UnsupportedMediaShare();
