/// 可选能力：读取应用目录里的二进制文件（主题包字体 / 背景 / 预览图）。
///
/// 与 [AppFiles] 分开，测试里的轻量假实现不需要为了主题资源补这个方法。
abstract interface class BinaryAppFiles {
  Future<List<int>?> readBytes(String path);

  /// 列出目录下的直接文件名（不递归）；目录不存在时返回空。
  Future<List<String>> listFiles(String path);
}
