import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Web Service Worker 首次安装即预缓存离线首屏关键资源', () {
    final sw = File('web/sw.js').readAsStringSync();
    for (final asset in const [
      './index.html',
      './flutter_bootstrap.js',
      './flutter.js',
      './main.dart.js',
      './canvaskit/canvaskit.js',
      './canvaskit/canvaskit.wasm',
      './canvaskit/chromium/canvaskit.js',
      './canvaskit/chromium/canvaskit.wasm',
      './assets/FontManifest.json',
      './assets/fonts/MaterialIcons-Regular.otf',
      './assets/assets/fonts/fusion-pixel-12px-proportional-sc.ttf',
    ]) {
      expect(sw, contains("'$asset'"), reason: 'sw.js 应预缓存 $asset');
    }
    expect(sw, contains('url.origin !== self.location.origin'));
  });

  test('自定义 bootstrap 不注册 Flutter 已废弃的默认 Service Worker', () {
    final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();
    expect(bootstrap, contains('{{flutter_js}}'));
    expect(bootstrap, contains('{{flutter_build_config}}'));
    expect(bootstrap, isNot(contains('serviceWorkerSettings')));
    expect(bootstrap, isNot(contains('flutter_service_worker.js')));

    final index = File('web/index.html').readAsStringSync();
    expect(index, contains("register('sw.js')"));
    expect(index, contains('flutter_bootstrap.js'));
  });

  test('Pages Worker 从部署环境读取解析服务地址，不写死后端域名', () {
    final worker = File('web/_worker.js').readAsStringSync();
    expect(worker, contains('env.RESOLVER_BASE_URL'));
    expect(worker, isNot(contains('onrender.com')));
    expect(worker, isNot(contains('RESOLVER_FALLBACK')));
  });
}
