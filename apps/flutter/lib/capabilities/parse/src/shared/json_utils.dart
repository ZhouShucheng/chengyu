/// 解析动态 JSON 的小工具：语义对应 TS 里的可选链与宽松字段读取。
Map<String, dynamic>? asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  return null;
}

List<Object?> asList(Object? value) {
  if (value is List) return value;
  return const [];
}

String? asStringOrNull(Object? value) => value is String ? value : null;

String asString(Object? value, [String fallback = '']) =>
    value is String ? value : fallback;

int? asIntOrNull(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? asDoubleOrNull(Object? value) => value is num ? value.toDouble() : null;

bool asBool(Object? value) => value == true;
