import 'system_navigation_types.dart';

/// Web 等平台不拦截系统返回。
SystemNavigation createSystemNavigation() => const NoopSystemNavigation();
