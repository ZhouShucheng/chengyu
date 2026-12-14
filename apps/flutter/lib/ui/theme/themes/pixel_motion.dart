/// 像素主题的动效配方：进页、删项、轻提示用 8 帧步进，保留老游戏的顿挫感。
///
/// 浅色 / 深色两套默认主题保持平滑缓动；只有像素主题演示步进差异。
const Map<String, Object> pixelStepMotionEffects = {
  'pageEnter': {'steps': 8},
  'itemRemoved': {'steps': 8},
  'toastShow': {'steps': 8},
};
