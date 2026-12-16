import 'package:material_ui/material_ui.dart';

/// 组件预留的扩展点（插槽）。
///
/// 为什么需要插槽：主题只能改 token，不能改布局；但「在下载结果卡底部加一个
/// 收藏按钮」「在设置页追加一块插件面板」这类需求，不能靠改组件源码实现。
/// 组件在固定位置留出命名插槽，功能模块通过 [AppUiSlots] 注入自己的 widget，
/// 组件本身仍然只负责布局与样式。
///
/// 约束：
/// - 插槽只决定「放在哪」，注入的 widget 同样必须只用 [ThemeTokens]；
/// - 插槽不能替换组件的核心结构（标题、主按钮、列表行），只能追加；
/// - 主题包（`.tooltheme`）是纯 JSON，不能注入代码，插槽只给内置功能模块用。
enum AppSlot {
  /// 页面标题右侧，在固定动作按钮之后追加。
  pageHeaderActions,

  /// 解析结果卡底部，在「开始下载 / 查看任务」之后追加。
  resultCardFooter,

  /// 设置页解析面板之后追加。
  settingsSections,

  /// 下载任务页列表底部追加。
  tasksFooter,

  /// 空状态文案下方追加。
  emptyStateActions,

  /// 侧边栏顶部、内容区与底部追加。
  drawerHeader,
  drawerBody,
  drawerFooter,
}

/// 一条插槽贡献。
class AppSlotContribution {
  const AppSlotContribution({
    required this.slot,
    required this.builder,
    this.order = 0,
  });

  final AppSlot slot;
  final WidgetBuilder builder;

  /// 数字小的排前面；相同顺序按注册顺序。
  final int order;
}

/// 插槽注册表。默认空表，页面在没有注入时行为完全不变。
class AppUiSlots {
  const AppUiSlots([this.contributions = const []]);

  static const empty = AppUiSlots();

  final List<AppSlotContribution> contributions;

  bool has(AppSlot slot) =>
      contributions.any((contribution) => contribution.slot == slot);

  /// 取出某个插槽的全部 widget，按 [AppSlotContribution.order] 排序。
  List<Widget> build(BuildContext context, AppSlot slot) {
    final matched =
        contributions
            .where((contribution) => contribution.slot == slot)
            .toList(growable: false)
          ..sort((a, b) => a.order.compareTo(b.order));
    return [for (final contribution in matched) contribution.builder(context)];
  }

  /// 渲染成一组带统一间距的列；没有贡献时什么都不画（零高度）。
  Widget buildColumn(BuildContext context, AppSlot slot, {double spacing = 0}) {
    final widgets = build(context, slot);
    if (widgets.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < widgets.length; index += 1) ...[
          if (index > 0) SizedBox(height: spacing),
          widgets[index],
        ],
      ],
    );
  }
}

/// 把插槽表挂到 widget 树上。根节点注入一次，页面按需读取。
class AppUiScope extends InheritedWidget {
  const AppUiScope({super.key, required this.slots, required super.child});

  final AppUiSlots slots;

  static AppUiSlots of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppUiScope>()?.slots ??
        AppUiSlots.empty;
  }

  @override
  bool updateShouldNotify(AppUiScope oldWidget) =>
      !identical(oldWidget.slots, slots);
}

extension AppUiSlotsContext on BuildContext {
  AppUiSlots get uiSlots => AppUiScope.of(this);
}
