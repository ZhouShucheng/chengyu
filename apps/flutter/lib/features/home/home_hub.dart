import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'home_layout_store.dart';
import 'home_module.dart';

/// 首页模块容器：顶部三横线菜单 + 可滑动标题栏 + 内容 PageView。
class HomeHub extends StatefulWidget {
  const HomeHub({
    super.key,
    required this.modules,
    required this.layoutStore,
    required this.onOpenMenu,
    this.initialModuleId = 'home',
  });

  final List<HomeModule> modules;
  final HomeLayoutStore layoutStore;
  final VoidCallback onOpenMenu;
  final String initialModuleId;

  @override
  State<HomeHub> createState() => _HomeHubState();
}

class _HomeHubState extends State<HomeHub> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    final initial = widget.modules.indexWhere(
      (module) => module.id == widget.initialModuleId,
    );
    _index = initial < 0 ? 0 : initial;
    _controller = PageController(initialPage: _index);
    widget.layoutStore.addListener(_onLayoutChanged);
  }

  @override
  void didUpdateWidget(HomeHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layoutStore != widget.layoutStore) {
      oldWidget.layoutStore.removeListener(_onLayoutChanged);
      widget.layoutStore.addListener(_onLayoutChanged);
    }
  }

  void _onLayoutChanged() {
    if (mounted) setState(() {});
  }

  void _openModule(String id) {
    final index = widget.modules.indexWhere((module) => module.id == id);
    if (index < 0) return;
    if (id != 'home' && widget.layoutStore.editing) {
      widget.layoutStore.setEditing(false);
    }
    if (index == _index) return;
    setState(() => _index = index);
    if (_controller.hasClients) {
      final t = context.tokens;
      _controller.animateToPage(
        index,
        duration: t.motion.base,
        curve: t.motion.standard,
      );
    }
  }

  void _onPageChanged(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    if (widget.modules[index].id != 'home' && widget.layoutStore.editing) {
      widget.layoutStore.setEditing(false);
    }
  }

  @override
  void dispose() {
    widget.layoutStore.removeListener(_onLayoutChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final scope = HomeModuleScope(
      modules: widget.modules,
      store: widget.layoutStore,
      openModule: _openModule,
    );
    final physics = widget.layoutStore.editing
        ? const NeverScrollableScrollPhysics()
        : const PageScrollPhysics();
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
          child: Row(
            children: [
              // 标签文字在「文字 + 下划线」列里居中，因此文字中心比整栏中心高
              // 半个（间距 + 下划线）；菜单按钮同步上移，上下与标题文字对齐。
              Padding(
                padding: EdgeInsets.only(
                  bottom: t.metrics.xs + t.metrics.homeTabIndicatorHeight,
                ),
                child: PixelMenuButton(
                  key: const ValueKey('open-menu'),
                  label: '打开菜单',
                  onTap: widget.onOpenMenu,
                ),
              ),
              SizedBox(width: t.metrics.xs),
              Expanded(
                child: PixelTopTabs(
                  labels: [for (final module in widget.modules) module.title],
                  selected: _index,
                  onChanged: (index) => _openModule(widget.modules[index].id),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: PageView(
            controller: _controller,
            physics: physics,
            onPageChanged: _onPageChanged,
            children: [
              for (final module in widget.modules)
                _KeepAlive(
                  key: ValueKey('module-${module.id}'),
                  child: module.builder(context, scope),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({super.key, required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
