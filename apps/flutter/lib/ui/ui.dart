/// 设计系统统一入口。
///
/// 页面与功能模块优先只 import 这个文件：
/// `import '../../ui/ui.dart';`
///
/// 分层见 docs/theming.md 与 docs/motion.md：
/// - `theme/` 令牌、色板与动画配方模型
/// - `motion/` 动效运行时（作用域、效果与转场）
/// - `primitives/` 原子组件（不 import components / features）
/// - `components/` 组合组件（不 import features）
/// - `slots/` 插槽注册表
library;

export 'components/pixel_dialog.dart';
export 'components/pixel_color_picker.dart';
export 'components/pixel_list.dart';
export 'components/pixel_popover.dart';
export 'components/pixel_navigation.dart';
export 'components/pixel_page.dart';
export 'components/pixel_route.dart';
export 'components/pixel_states.dart';
export 'motion/motion_effect.dart';
export 'motion/motion_scope.dart';
export 'motion/motion_transition.dart';
export 'primitives/pixel_controls.dart';
export 'primitives/pixel_color_option.dart';
export 'primitives/pixel_display.dart';
export 'primitives/pixel_help.dart';
export 'primitives/pixel_icon.dart';
export 'primitives/pixel_panel.dart';
export 'primitives/pixel_pattern.dart';
export 'primitives/pixel_starfield.dart';
export 'slots/app_slots.dart';
export 'theme/app_theme.dart';
export 'theme/color_overrides.dart';
export 'theme/material_theme.dart';
export 'theme/motion_recipe.dart';
export 'theme/theme_icons.dart';
export 'theme/theme_svg.dart';
export 'theme/theme_resources.dart';
export 'theme/theme_color_role.dart';
export 'theme/themes/palette_theme.dart';
export 'theme/themes/registry.dart';
