/// 事件由什么驱动：决定配方进度如何解释、渲染器怎么用这个进度。
enum MotionDriver {
  enter('进入'),
  exit('退出'),
  replay('重播'),
  state('状态'),
  progress('进度'),
  ambient('环境'),
  gesture('手势'),
  loop('循环');

  const MotionDriver(this.label);

  final String label;
}
