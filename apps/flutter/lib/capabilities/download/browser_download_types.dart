import 'download_types.dart';

enum BrowserSaveOutcome { saved, opened }

/// 打包成 ZIP 的一个浏览器可保存资源。
class BrowserZipItem {
  const BrowserZipItem({
    required this.fileName,
    this.fetchUrl,
    this.openUrl,
    this.size,
  });

  final String fileName;
  final String? fetchUrl;
  final String? openUrl;
  final int? size;
}

/// 浏览器直接下载能力：Web 没有任务队列和虚拟下载目录，点击下载时直接
/// fetch 成 Blob 保存（小文件）或在新标签打开（大文件 / 跨域受限地址）。
abstract interface class BrowserDownloader {
  bool get supported;

  Future<BrowserSaveOutcome> saveOrOpen({
    required String fileName,
    String? fetchUrl,
    String? openUrl,
    int? size,
    DownloadProgress? onProgress,
    CancelToken? cancel,
  });

  Future<void> saveZip({
    required String fileName,
    required List<BrowserZipItem> items,
    void Function(int done, int total)? onProgress,
    CancelToken? cancel,
  });

  Future<void> openUrl(String url);
}

/// 非 Web 平台不使用浏览器直存。
class NoopBrowserDownloader implements BrowserDownloader {
  const NoopBrowserDownloader();

  @override
  bool get supported => false;

  @override
  Future<BrowserSaveOutcome> saveOrOpen({
    required String fileName,
    String? fetchUrl,
    String? openUrl,
    int? size,
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async => throw const DownloadFailure(
    'DOWNLOAD_FAILED',
    '当前平台不支持浏览器下载',
    retryable: false,
  );

  @override
  Future<void> saveZip({
    required String fileName,
    required List<BrowserZipItem> items,
    void Function(int done, int total)? onProgress,
    CancelToken? cancel,
  }) async => throw const DownloadFailure(
    'DOWNLOAD_FAILED',
    '当前平台不支持浏览器打包',
    retryable: false,
  );

  @override
  Future<void> openUrl(String url) async {}
}

BrowserDownloader createBrowserDownloader() => const NoopBrowserDownloader();
