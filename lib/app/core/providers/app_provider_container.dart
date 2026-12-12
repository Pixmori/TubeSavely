import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 全局共享的 Riverpod 容器。
///
/// 在 GetX -> Riverpod 渐进迁移期间与无 BuildContext 服务层中统一使用，
/// 根部通过 UncontrolledProviderScope(container: appProviderContainer, ...) 注入。
final ProviderContainer appProviderContainer = ProviderContainer();
