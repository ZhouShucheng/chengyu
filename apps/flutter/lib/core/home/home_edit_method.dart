/// 首页进入编辑态的方式；设置页多选且至少保留一种。
enum HomeEditMethod {
  icon('icon'),
  pull('pull'),
  longPress('longPress');

  const HomeEditMethod(this.id);

  final String id;

  static HomeEditMethod? parse(Object? raw) {
    final value = '${raw ?? ''}'.trim();
    for (final method in values) {
      if (method.id == value || method.name == value) return method;
    }
    return null;
  }
}
