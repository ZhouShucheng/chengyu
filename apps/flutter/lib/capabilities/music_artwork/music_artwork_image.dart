/// 音乐封面图片加载：IO 平台用可覆盖请求头的实现（`headers.set` 可替换默认
/// `User-Agent`，Flutter 内置 `NetworkImage` 用 `add` 写头，覆盖单值
/// `user-agent` 会抛异常）；Web 委托浏览器 `NetworkImage`。
library;

export 'music_artwork_image_web.dart'
    if (dart.library.io) 'music_artwork_image_io.dart';
