import '../core/widgets/app_slots.dart';

/// 内置功能模块向 UI 插槽注册的贡献点。
///
/// 这里是「组件化 + 插槽」的汇合处：页面组件只留命名插槽，功能模块（例如以后
/// 的批量收藏、插件面板）在这里注册 widget，而不是改页面源码。主题包是纯 JSON，
/// 不会、也不能往这里注册代码。
AppUiSlots buildAppUiSlots() => const AppUiSlots();
