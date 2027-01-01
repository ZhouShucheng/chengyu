import 'package:material_ui/material_ui.dart';

/// 动画曲线名 → Flutter Curve。
Curve? parseMotionCurve(String name) => switch (name.trim()) {
  'linear' => Curves.linear,
  'ease' => Curves.ease,
  'easeIn' => Curves.easeIn,
  'easeOut' => Curves.easeOut,
  'easeInOut' => Curves.easeInOut,
  'easeInCubic' => Curves.easeInCubic,
  'easeOutCubic' => Curves.easeOutCubic,
  'easeInOutCubic' => Curves.easeInOutCubic,
  'easeOutBack' => Curves.easeOutBack,
  'easeOutQuint' => Curves.easeOutQuint,
  'fastOutSlowIn' => Curves.fastOutSlowIn,
  _ => null,
};

/// 反向映射曲线名，用于序列化动画程序。
String motionCurveKey(Curve curve) {
  if (curve == Curves.linear) return 'linear';
  if (curve == Curves.ease) return 'ease';
  if (curve == Curves.easeIn) return 'easeIn';
  if (curve == Curves.easeOut) return 'easeOut';
  if (curve == Curves.easeInOut) return 'easeInOut';
  if (curve == Curves.easeInCubic) return 'easeInCubic';
  if (curve == Curves.easeOutCubic) return 'easeOutCubic';
  if (curve == Curves.easeInOutCubic) return 'easeInOutCubic';
  if (curve == Curves.easeOutBack) return 'easeOutBack';
  if (curve == Curves.easeOutQuint) return 'easeOutQuint';
  if (curve == Curves.fastOutSlowIn) return 'fastOutSlowIn';
  return 'easeOutCubic';
}
