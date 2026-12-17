import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/home/home_edit_method.dart';
import '../../core/home/home_tile.dart';
import '../../ui/ui.dart';
import 'home_layout_store.dart';
import 'home_module.dart';

/// 首页磁贴网格：常用功能卡片，支持尺寸 / 形状调整与拖拽排序。
class HomeOverviewPage extends StatefulWidget {
  const HomeOverviewPage({
    super.key,
    required this.modules,
    required this.store,
    required this.onOpenModule,
  });

  final List<HomeModule> modules;
  final HomeLayoutStore store;
  final OpenHomeModule onOpenModule;

  @override
  State<HomeOverviewPage> createState() => _HomeOverviewPageState();
}

class _HomeOverviewPageState extends State<HomeOverviewPage> {
  bool _pulling = false;
  double _pullDistance = 0;

  HomeLayoutStore get store => widget.store;
  List<HomeModule> get modules => widget.modules;
  OpenHomeModule get onOpenModule => widget.onOpenModule;

  @override
  void didUpdateWidget(covariant HomeOverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) _resetPull();
  }

  void _resetPull() {
    _pulling = false;
    _pullDistance = 0;
  }

  bool _onScrollNotification(ScrollNotification notification, ThemeTokens t) {
    if (store.editing || !store.editMethods.contains(HomeEditMethod.pull)) {
      _resetPull();
      return false;
    }
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollStartNotification) {
      _pulling =
          notification.dragDetails != null &&
          notification.metrics.pixels <=
              notification.metrics.minScrollExtent + 0.5;
      _pullDistance = 0;
      return false;
    }
    if (!_pulling) return false;
    if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails == null) {
        _resetPull();
        return false;
      }
      final belowTop =
          notification.metrics.minScrollExtent - notification.metrics.pixels;
      if (belowTop <= 0) {
        _pullDistance = 0;
        if (notification.metrics.pixels >
            notification.metrics.minScrollExtent + 0.5) {
          _pulling = false;
        }
        return false;
      }
      _pullDistance = belowTop;
    } else if (notification is OverscrollNotification) {
      if (notification.dragDetails == null) return false;
      _pullDistance = math.max(0, _pullDistance - notification.overscroll);
    } else if (notification is ScrollEndNotification) {
      _resetPull();
      return false;
    }
    // 阈值按按钮高度推导，随主题缩放；拖到阈值直接进入编辑态。
    if (_pullDistance >= t.metrics.buttonHeight * 1.5) {
      _resetPull();
      store.setEditing(true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final modulesById = {for (final module in modules) module.id: module};
        final tiles = [
          for (final tile in store.tiles)
            if (modulesById.containsKey(tile.id)) tile,
        ];
        final selectedId =
            store.selectedId ?? (tiles.isEmpty ? null : tiles.first.id);
        HomeTile? selectedTile;
        for (final tile in tiles) {
          if (tile.id == selectedId) selectedTile = tile;
        }
        final activeTile = selectedTile;
        final selectedModule = activeTile == null
            ? null
            : modulesById[activeTile.id];
        final showEditButton =
            store.editing || store.editMethods.contains(HomeEditMethod.icon);
        final physics = store.editMethods.contains(HomeEditMethod.pull)
            ? ScrollConfiguration.of(context)
                  .getScrollPhysics(context)
                  .applyTo(const AlwaysScrollableScrollPhysics())
            : null;
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) =>
              _onScrollNotification(notification, t),
          child: ListView(
            physics: physics,
            padding: t.metrics.pagePadding.copyWith(top: t.metrics.xs),
            children: [
              if (showEditButton)
                Align(
                  alignment: Alignment.centerRight,
                  child: PixelIconButton(
                    key: const ValueKey('home-edit-toggle'),
                    icon: store.editing ? t.icons.check : t.icons.edit,
                    label: store.editing ? '完成' : '编辑首页',
                    accent: store.editing,
                    transparent: true,
                    onTap: () => store.setEditing(!store.editing),
                  ),
                ),
              if (store.editing &&
                  activeTile != null &&
                  selectedModule != null) ...[
                if (showEditButton) SizedBox(height: t.metrics.xs),
                PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              selectedModule.title,
                              style: t.type.heading,
                            ),
                          ),
                          PixelIconButton(
                            key: const ValueKey('home-reset-layout'),
                            icon: t.icons.refresh,
                            label: '重置布局',
                            flat: true,
                            onTap: store.reset,
                          ),
                        ],
                      ),
                      SizedBox(height: t.metrics.sm),
                      Text('尺寸', style: t.type.label),
                      SizedBox(height: t.metrics.sm),
                      _choiceGrid<HomeTileSize>(
                        t,
                        values: HomeTileSize.values,
                        label: _sizeLabel,
                        selected: (size) => activeTile.size == size,
                        onTap: (size) => store.setSize(activeTile.id, size),
                      ),
                      SizedBox(height: t.metrics.md),
                      Text('形状', style: t.type.label),
                      SizedBox(height: t.metrics.sm),
                      _choiceGrid<HomeTileShape>(
                        t,
                        values: t.homeShapes,
                        label: _shapeLabel,
                        selected: (shape) =>
                            store.resolveShape(activeTile, t.homeShapes) ==
                            shape,
                        onTap: (shape) => store.setShape(activeTile.id, shape),
                      ),
                    ],
                  ),
                ),
                if (tiles.isNotEmpty) SizedBox(height: t.metrics.md),
              ],
              if (tiles.isNotEmpty) ...[
                if (!store.editing && showEditButton)
                  SizedBox(height: t.metrics.xs),
                _grid(context, modulesById, tiles, selectedId),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _choiceGrid<T>(
    ThemeTokens t, {
    required List<T> values,
    required String Function(T value) label,
    required bool Function(T value) selected,
    required void Function(T value) onTap,
  }) {
    const columns = 4;
    final rows = <Widget>[];
    for (var start = 0; start < values.length; start += columns) {
      final cells = <Widget>[];
      for (var offset = 0; offset < columns; offset += 1) {
        final index = start + offset;
        if (offset > 0) cells.add(SizedBox(width: t.metrics.sm));
        cells.add(
          Expanded(
            child: index < values.length
                ? PixelButton(
                    label: label(values[index]),
                    primary: selected(values[index]),
                    onTap: () => onTap(values[index]),
                  )
                : const SizedBox.shrink(),
          ),
        );
      }
      if (rows.isNotEmpty) rows.add(SizedBox(height: t.metrics.sm));
      rows.add(Row(children: cells));
    }
    return Column(children: rows);
  }

  Widget _grid(
    BuildContext context,
    Map<String, HomeModule> modulesById,
    List<HomeTile> tiles,
    String? selectedId,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final t = context.tokens;
        const columns = 4;
        final gap = t.metrics.homeGridGap;
        final cellWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        final cellHeight = cellWidth;
        final placements = packHomeGrid(tiles, columns: columns);
        var rows = 0;
        for (final placement in placements) {
          rows = math.max(rows, placement.row + placement.rows);
        }
        final height = rows == 0 ? 0.0 : rows * cellHeight + (rows - 1) * gap;
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final placement in placements)
                _positionedTile(
                  context,
                  modulesById[placement.tile.id]!,
                  placement,
                  cellWidth: cellWidth,
                  cellHeight: cellHeight,
                  gap: gap,
                  selectedId: selectedId,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _positionedTile(
    BuildContext context,
    HomeModule module,
    HomeGridPlacement placement, {
    required double cellWidth,
    required double cellHeight,
    required double gap,
    required String? selectedId,
  }) {
    final width = placement.columns * cellWidth + (placement.columns - 1) * gap;
    final height = placement.rows * cellHeight + (placement.rows - 1) * gap;
    return Positioned(
      left: placement.column * (cellWidth + gap),
      top: placement.row * (cellHeight + gap),
      width: width,
      height: height,
      child: _tile(
        context,
        module,
        placement.tile,
        width: width,
        height: height,
        selectedId: selectedId,
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    HomeModule module,
    HomeTile tile, {
    required double width,
    required double height,
    required String? selectedId,
  }) {
    final t = context.tokens;
    final resolvedShape = store.resolveShape(tile, t.homeShapes);
    final selected = store.editing && selectedId == tile.id;
    final content = _tileContent(context, module, tile);
    if (!store.editing) {
      final longPressEnabled = store.editMethods.contains(
        HomeEditMethod.longPress,
      );
      return Semantics(
        button: true,
        label: module.title,
        child: _PressableTile(
          key: ValueKey('home-tile-${tile.id}'),
          tileId: tile.id,
          onTap: () => onOpenModule(tile.id, tileId: tile.id),
          onLongPress: longPressEnabled
              ? () {
                  store.setEditing(true);
                  store.select(tile.id);
                }
              : null,
          child: PixelTileCard(
            shape: resolvedShape,
            selected: false,
            child: content,
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: module.title,
      child: DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != tile.id,
        onAcceptWithDetails: (details) => store.moveTile(details.data, tile.id),
        builder: (context, candidates, rejected) {
          final card = PixelTileCard(
            shape: resolvedShape,
            selected: selected || candidates.isNotEmpty,
            child: content,
          );
          final feedback = SizedBox(
            width: width,
            height: height,
            child: Material(
              type: MaterialType.transparency,
              child: Opacity(
                opacity: t.metrics.disabledOpacity,
                child: PixelTileCard(
                  shape: resolvedShape,
                  selected: true,
                  child: content,
                ),
              ),
            ),
          );
          return LongPressDraggable<String>(
            data: tile.id,
            feedback: feedback,
            childWhenDragging: Opacity(
              opacity: t.metrics.disabledOpacity,
              child: card,
            ),
            onDragStarted: () => store.select(tile.id),
            child: GestureDetector(
              key: ValueKey('home-tile-${tile.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => store.select(tile.id),
              child: card,
            ),
          );
        },
      ),
    );
  }

  Widget _tileContent(BuildContext context, HomeModule module, HomeTile tile) {
    final t = context.tokens;
    final icon = module.icon(t);
    final wide = tile.size.columns >= 2;
    final visual = wide
        ? Row(
            children: [
              PixelIcon(icon, size: t.metrics.icon + 8, color: t.colors.accent),
              SizedBox(width: t.metrics.md),
              Expanded(
                child: Text(
                  module.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.type.heading,
                ),
              ),
            ],
          )
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PixelIcon(icon, size: t.metrics.icon + 6, color: t.colors.accent),
              SizedBox(height: t.metrics.sm),
              Text(
                module.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.type.label,
              ),
            ],
          );
    return Stack(
      children: [
        Positioned.fill(child: visual),
        if (store.editing)
          Positioned(
            top: 0,
            right: 0,
            child: PixelIcon(
              t.icons.dragHandle,
              size: t.metrics.iconSmall,
              color: t.colors.icon,
            ),
          ),
      ],
    );
  }
}

class _PressableTile extends StatefulWidget {
  const _PressableTile({
    super.key,
    required this.tileId,
    required this.onTap,
    required this.onLongPress,
    required this.child,
  });

  final String tileId;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  State<_PressableTile> createState() => _PressableTileState();
}

class _PressableTileState extends State<_PressableTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    // 卡片自身的按下动作取「卡片打开」整体动画里的卡片部分；
    // 成品未配置卡片动作时沿用默认按钮按下动画。
    final cardClip = effectiveCardOpenClip(context, tileId: widget.tileId);
    final pressClip = cardPressClipFor(cardClip);
    return MotionPress(
      pressed: _pressed,
      motionClip: pressClip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: widget.child,
      ),
    );
  }
}

String _sizeLabel(HomeTileSize size) => '${size.columns}×${size.rows}';

String _shapeLabel(HomeTileShape shape) => switch (shape) {
  HomeTileShape.rounded => '圆角',
  HomeTileShape.cut => '切角',
  HomeTileShape.pill => '胶囊',
  HomeTileShape.circle => '圆形',
};
