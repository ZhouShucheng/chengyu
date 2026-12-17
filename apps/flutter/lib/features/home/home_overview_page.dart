import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/home/home_tile.dart';
import '../../ui/ui.dart';
import 'home_layout_store.dart';
import 'home_module.dart';

/// 首页磁贴网格：常用功能卡片，支持尺寸 / 形状调整与拖拽排序。
class HomeOverviewPage extends StatelessWidget {
  const HomeOverviewPage({
    super.key,
    required this.modules,
    required this.store,
    required this.onOpenModule,
    this.bottomInset = 0,
  });

  final List<HomeModule> modules;
  final HomeLayoutStore store;
  final OpenHomeModule onOpenModule;

  /// 底部额外滚动避让，用于悬浮快捷按钮。
  final double bottomInset;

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
        return ListView(
          padding: t.metrics.pagePadding.copyWith(
            bottom: math.max(t.metrics.pagePadding.bottom, bottomInset),
          ),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (store.editing) ...[
                  PixelButton(label: '重置', onTap: store.reset),
                  SizedBox(width: t.metrics.sm),
                ],
                PixelButton(
                  label: store.editing ? '完成' : '编辑',
                  primary: store.editing,
                  onTap: () => store.setEditing(!store.editing),
                ),
              ],
            ),
            if (store.editing &&
                activeTile != null &&
                selectedModule != null) ...[
              SizedBox(height: t.metrics.md),
              PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(selectedModule.title, style: t.type.heading),
                    SizedBox(height: t.metrics.sm),
                    Text('尺寸', style: t.type.label),
                    SizedBox(height: t.metrics.sm),
                    Wrap(
                      spacing: t.metrics.sm,
                      runSpacing: t.metrics.sm,
                      children: [
                        for (final size in HomeTileSize.values)
                          PixelButton(
                            label: _sizeLabel(size),
                            primary: activeTile.size == size,
                            onTap: () => store.setSize(activeTile.id, size),
                          ),
                      ],
                    ),
                    SizedBox(height: t.metrics.md),
                    Text('形状', style: t.type.label),
                    SizedBox(height: t.metrics.sm),
                    Wrap(
                      spacing: t.metrics.sm,
                      runSpacing: t.metrics.sm,
                      children: [
                        for (final shape in t.homeShapes)
                          PixelButton(
                            label: _shapeLabel(shape),
                            primary:
                                store.resolveShape(activeTile, t.homeShapes) ==
                                shape,
                            onTap: () => store.setShape(activeTile.id, shape),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (tiles.isNotEmpty) ...[
              SizedBox(height: t.metrics.md),
              _grid(context, modulesById, tiles, selectedId),
            ],
          ],
        );
      },
    );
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
        const columns = 2;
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
      return Semantics(
        button: true,
        label: module.title,
        child: _PressableTile(
          key: ValueKey('home-tile-${tile.id}'),
          tileId: tile.id,
          onTap: () => onOpenModule(tile.id, tileId: tile.id),
          onLongPress: () {
            store.setEditing(true);
            store.select(tile.id);
          },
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
    final wide =
        tile.size == HomeTileSize.wide || tile.size == HomeTileSize.large;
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
  final VoidCallback onLongPress;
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

String _sizeLabel(HomeTileSize size) => switch (size) {
  HomeTileSize.small => '1×1',
  HomeTileSize.wide => '2×1',
  HomeTileSize.tall => '1×2',
  HomeTileSize.large => '2×2',
};

String _shapeLabel(HomeTileShape shape) => switch (shape) {
  HomeTileShape.rounded => '圆角',
  HomeTileShape.cut => '切角',
  HomeTileShape.pill => '胶囊',
  HomeTileShape.circle => '圆形',
};
