import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'home_layout_store.dart';

typedef HomeModuleIcon = ThemeIcon Function(ThemeTokens tokens);

typedef HomeModulePageBuilder = Widget Function(
  BuildContext context,
  HomeModuleScope scope,
);

/// 首页顶部一个功能模块：标题、图标与页面构造器。
class HomeModule {
  const HomeModule({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
  });

  final String id;
  final String title;
  final HomeModuleIcon icon;
  final HomeModulePageBuilder builder;
}

/// 打开首页模块；从卡片打开时带来源卡片 id，用于播放该卡片的专属打开动画。
typedef OpenHomeModule = void Function(String id, {String? tileId});

/// 模块页构造时可见的共享上下文；模块之间不直接互相 import 页面。
class HomeModuleScope {
  const HomeModuleScope({
    required this.modules,
    required this.store,
    required this.openModule,
    this.bottomInset = 0,
  });

  final List<HomeModule> modules;
  final HomeLayoutStore store;
  final OpenHomeModule openModule;

  /// 底部额外滚动避让（例如首页标签页的悬浮快捷主题按钮）。
  final double bottomInset;
}
