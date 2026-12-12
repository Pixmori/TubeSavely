import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 全局共享的 Riverpod 容器。
///
/// 在无 BuildContext 服务层与根部 UncontrolledProviderScope(container: appProviderContainer, ...) 中统一使用。
final ProviderContainer appProviderContainer = ProviderContainer();
