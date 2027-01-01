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
    this.initialModuleId = 'home',
    this.onOpenExternalModule,
  });

  final List<HomeModule> modules;
  final HomeLayoutStore layoutStore;
  final String initialModuleId;

  /// 点击不在顶部模块条里的磁贴时交给外壳处理（例如跳到「音乐」底部 tab）。
  final void Function(String id, {String? tileId})? onOpenExternalModule;

  @override
  State<HomeHub> createState() => _HomeHubState();
}

class _HomeHubState extends State<HomeHub> {
  late final PageController _controller;
  late final List<int> _pageTriggers;
  late final List<String?> _pageTileIds;
  late int _index;
  int _revealSeq = 0;

  List<HomeModule> get _visibleModules => [
    for (final module in widget.modules)
      if (module.showInTabs) module,
  ];

  @override
  void initState() {
    super.initState();
    final visible = _visibleModules;
    final initial = visible.indexWhere(
      (module) => module.id == widget.initialModuleId,
    );
    _index = initial < 0 ? 0 : initial;
    _controller = PageController(initialPage: _index);
    _pageTriggers = List<int>.filled(visible.length, -1);
    _pageTileIds = List<String?>.filled(visible.length, null);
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

  void _openModule(String id, {String? tileId}) {
    final visible = _visibleModules;
    final index = visible.indexWhere((module) => module.id == id);
    if (index < 0) {
      widget.onOpenExternalModule?.call(id, tileId: tileId);
      return;
    }
    if (id != 'home' && widget.layoutStore.editing) {
      widget.layoutStore.setEditing(false);
    }
    if (index == _index) return;
    _revealSeq += 1;
    setState(() {
      _index = index;
      _pageTriggers[index] = _revealSeq;
      _pageTileIds[index] = tileId;
    });
    if (_controller.hasClients) _controller.jumpToPage(index);
  }

  void _onPageChanged(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    final visible = _visibleModules;
    if (index < visible.length &&
        visible[index].id != 'home' &&
        widget.layoutStore.editing) {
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
    final visible = _visibleModules;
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
              // 菜单按钮由 AppShell 叠在侧边栏之上统一驱动三横线 / X 动画，
              // 标题栏左侧只保留同宽占位。
              SizedBox(width: t.metrics.buttonHeight + t.metrics.xs),
              Expanded(
                child: PixelTopTabs(
                  labels: [for (final module in visible) module.title],
                  selected: _index,
                  onChanged: (index) => _openModule(visible[index].id),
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
              for (var index = 0; index < visible.length; index += 1)
                _KeepAlive(
                  key: ValueKey('module-${visible[index].id}'),
                  child: MotionReplay(
                    trigger: MotionTriggerKind.routeEnter,
                    target: _pageTileIds[index] == null
                        ? const MotionTarget(anchorId: MotionAnchorIds.homeCard)
                        : MotionTarget(
                            instanceId: 'homeCard.${_pageTileIds[index]}',
                            anchorId: MotionAnchorIds.homeCard,
                          ),
                    signal: _pageTriggers[index],
                    playOnMount: _pageTriggers[index] != -1,
                    child: visible[index].builder(context, scope),
                  ),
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
