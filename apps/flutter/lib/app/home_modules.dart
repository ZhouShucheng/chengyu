import '../core/home/home_tile.dart';
import '../features/home/coming_soon_page.dart';
import '../features/home/home_module.dart';
import '../features/home/home_overview_page.dart';
import '../features/media/media_page.dart';
import '../features/settings/media_settings.dart';
import '../ui/ui.dart';

/// 首页模块的组合根：顶部顺序为 笔记 / 首页 / 解析 / 音乐 / 记账，
/// 首页磁贴默认顺序为 解析 / 音乐 / 记账 / 笔记。
class HomeModuleCatalog {
  const HomeModuleCatalog({
    required this.modules,
    required this.defaultTiles,
    required this.homeIndex,
  });

  final List<HomeModule> modules;
  final List<HomeTile> defaultTiles;
  final int homeIndex;
}

HomeModuleCatalog buildHomeModuleCatalog({
  required MediaSettingsStore settings,
}) {
  final modules = <HomeModule>[
    HomeModule(
      id: 'notes',
      title: '笔记',
      icon: (tokens) => tokens.icons.notes,
      builder: (context, scope) =>
          ComingSoonPage(title: '笔记', icon: context.tokens.icons.notes),
    ),
    HomeModule(
      id: 'home',
      title: '首页',
      icon: (tokens) => tokens.icons.home,
      builder: (context, scope) => HomeOverviewPage(
        modules: scope.modules,
        store: scope.store,
        onOpenModule: scope.openModule,
        bottomInset: scope.bottomInset,
      ),
    ),
    HomeModule(
      id: 'parse',
      title: '解析',
      icon: (tokens) => tokens.icons.link,
      builder: (context, scope) =>
          MediaPage(settings: settings, bottomInset: scope.bottomInset),
    ),
    HomeModule(
      id: 'music',
      title: '音乐',
      icon: (tokens) => tokens.icons.music,
      builder: (context, scope) =>
          ComingSoonPage(title: '音乐', icon: context.tokens.icons.music),
    ),
    HomeModule(
      id: 'ledger',
      title: '记账',
      icon: (tokens) => tokens.icons.ledger,
      builder: (context, scope) =>
          ComingSoonPage(title: '记账', icon: context.tokens.icons.ledger),
    ),
  ];
  const defaultTiles = <HomeTile>[
    HomeTile(id: 'parse', size: HomeTileSize.wide),
    HomeTile(id: 'music'),
    HomeTile(id: 'ledger', shape: HomeTileShape.cut),
    HomeTile(id: 'notes', size: HomeTileSize.wide),
  ];
  return HomeModuleCatalog(
    modules: List.unmodifiable(modules),
    defaultTiles: defaultTiles,
    homeIndex: modules.indexWhere((module) => module.id == 'home'),
  );
}
