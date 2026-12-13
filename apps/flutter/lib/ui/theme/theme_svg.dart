import 'dart:convert';
import 'dart:typed_data';

/// 主题包只接受有限、静态的 SVG 图标；不做完整 SVG 1.1。
const int maxThemeSvgBytes = 256 * 1024;
const int maxThemeSvgElements = 4000;

/// 校验主题包里的 SVG 图标，拒绝外部引用、脚本与高开销特性。
///
/// 只做保守的白名单式拒绝：返回 false 时整包导入失败，调用方给出错误提示，
/// 不会把不可信的矢量静默交给渲染器。
bool isSafeThemeSvg(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > maxThemeSvgBytes) return false;
  final String text;
  try {
    text = utf8.decode(bytes);
  } catch (_) {
    return false;
  }
  final lower = text.toLowerCase();
  if (!lower.contains('<svg')) return false;
  if (lower.contains('<!doctype') || lower.contains('<!entity')) return false;

  for (final tag in const [
    'script',
    'foreignobject',
    'image',
    'filter',
    'animate',
    'animatemotion',
    'animatetransform',
    'set',
  ]) {
    if (RegExp('<\\s*$tag\\b').hasMatch(lower)) return false;
  }
  if (RegExp(r'\son[a-z]+\s*=').hasMatch(lower)) return false;
  if (lower.contains('@import')) return false;

  for (final match in RegExp(
    r'''(?:xlink:)?href\s*=\s*["']?([^"'\s>]+)''',
    caseSensitive: false,
  ).allMatches(lower)) {
    if (!(match.group(1) ?? '').startsWith('#')) return false;
  }
  for (final match in RegExp(
    r'''url\(\s*["']?([^)"']+)''',
    caseSensitive: false,
  ).allMatches(lower)) {
    if (!(match.group(1) ?? '').trim().startsWith('#')) return false;
  }
  if (RegExp(r'<\s*[a-z][^>]*>').allMatches(text).length >
      maxThemeSvgElements) {
    return false;
  }
  return true;
}
