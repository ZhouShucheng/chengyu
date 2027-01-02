/// 设计系统统一入口。
///
/// 页面与功能模块优先只 import 这个文件：
/// `import '../../ui/ui.dart';`
///
/// 分层见 docs/theming.md 与 docs/motion.md：
/// - `theme/` 令牌与色板
/// - `motion/` 动效模型与运行时（事件、效果、配方、范围与转场）
/// - `primitives/` 原子组件（不 import components / features）
/// - `components/` 组合组件（不 import features）
/// - `slots/` 插槽注册表
library;

export 'components/pixel_dialog.dart';
export 'components/pixel_drawer.dart';
export 'components/pixel_motion_visual.dart';
export 'components/pixel_image_preview.dart';
export 'components/pixel_color_picker.dart';
export 'components/pixel_list.dart';
export 'components/pixel_list_reveal.dart';
export 'components/pixel_popover.dart';
export 'components/pixel_navigation.dart';
export 'components/pixel_page.dart';
export 'components/pixel_route.dart';
export 'components/pixel_shared_thumb.dart';
export 'components/pixel_states.dart';
export 'components/pixel_tile_card.dart';
export 'components/pixel_top_tabs.dart';
export 'motion/effects/motion_effect.dart';
export 'motion/effects/motion_effect_kind.dart';
export 'motion/effects/motion_particles.dart';
export 'motion/effects/motion_starfield.dart';
export 'motion/events/motion_driver.dart';
export 'motion/model/built_in_motion_profile.dart';
export 'motion/model/motion_binding.dart';
export 'motion/model/motion_curve.dart';
export 'motion/model/motion_program.dart';
export 'motion/model/motion_profile.dart';
export 'motion/model/motion_spring.dart';
export 'motion/model/motion_target.dart';
export 'motion/model/motion_trigger.dart';
export 'motion/model/motion_visual.dart';
export 'motion/preset/motion_preset.dart';
export 'motion/recipe/built_in_motion_presets.dart';
export 'motion/recipe/motion_recipe.dart';
export 'motion/runtime/motion_auto_dismiss.dart';
export 'motion/runtime/motion_press.dart';
export 'motion/runtime/motion_progress.dart';
export 'motion/runtime/motion_reorder.dart';
export 'motion/runtime/motion_replay.dart';
export 'motion/runtime/motion_scope.dart';
export 'motion/runtime/motion_screen_tap.dart';
export 'motion/runtime/motion_surface.dart';
export 'motion/runtime/motion_tap_feedback.dart';
export 'motion/runtime/motion_transition.dart';
export 'primitives/pixel_chip_tabs.dart';
export 'primitives/pixel_controls.dart';
export 'primitives/pixel_color_option.dart';
export 'primitives/pixel_display.dart';
export 'primitives/pixel_help.dart';
export 'primitives/pixel_icon.dart';
export 'primitives/pixel_index_bar.dart';
export 'primitives/pixel_menu_button.dart';
export 'primitives/pixel_panel.dart';
export 'primitives/pixel_pattern.dart';
export 'primitives/pixel_pressable.dart';
export 'primitives/pixel_skeleton.dart';
export 'primitives/pixel_toast.dart';
export 'slots/app_slots.dart';
export 'theme/ambient_image.dart';
export 'theme/app_theme.dart';
export 'theme/color_overrides.dart';
export 'theme/cover_tint.dart';
export 'theme/material_theme.dart';
export 'theme/theme_icons.dart';
export 'theme/theme_svg.dart';
export 'theme/theme_resources.dart';
export 'theme/theme_color_role.dart';
export 'theme/themes/palette_theme.dart';
export 'theme/themes/registry.dart';
