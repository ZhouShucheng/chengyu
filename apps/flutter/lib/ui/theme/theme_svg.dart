import 'dart:convert';
import 'dart:typed_data';

/// 主题包只接受有限、静态的 SVG；不做完整 SVG 1.1。
const int maxThemeSvgBytes = 256 * 1024;
const int maxThemeSvgElements = 4000;

/// 背景 / 预览图允许更大的画布与更多元素，但仍然拒绝高开销特性。
const int maxThemeSvgArtBytes = 1024 * 1024;
const int maxThemeSvgArtElements = 16000;

/// 校验主题包里的 SVG，拒绝外部引用、脚本与高开销特性。
///
/// 只做保守的白名单式拒绝：返回 false 时整包导入失败，调用方给出错误提示，
/// 不会把不可信的矢量静默交给渲染器。图标与背景共用同一套规则，只放宽体积与
/// 元素数量。
bool isSafeThemeSvg(
  Uint8List bytes, {
  int maxBytes = maxThemeSvgBytes,
  int maxElements = maxThemeSvgElements,
}) {
  if (bytes.isEmpty || bytes.length > maxBytes) return false;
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
  if (RegExp(r'<\s*[a-z][^>]*>').allMatches(text).length > maxElements) {
    return false;
  }
  return true;
}
