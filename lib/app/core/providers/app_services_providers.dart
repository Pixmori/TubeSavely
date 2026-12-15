import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/api_provider.dart';
import '../../data/providers/storage_provider.dart';
import '../../routes/app_router.dart';
import '../../data/repositories/download_repository.dart';
import '../../data/repositories/feedback_repository.dart';
import '../../data/repositories/task_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../data/repositories/video_converter_repository.dart';
import '../../data/repositories/video_player_repository.dart';
import '../../data/repositories/video_repository.dart';
import '../../services/download_service.dart';
import '../../services/init_services.dart';
import '../../services/record_service.dart';
import '../../services/user_service.dart';
import '../../services/video_compress_service.dart';
import '../../services/video_converter_service.dart';
import '../../services/video_parser_service.dart';
import '../../services/video_player_service.dart';

// ==================== Core Providers ====================

final storageProvider = Provider<StorageProvider>((ref) => StorageProvider());

final apiProvider = Provider<ApiProvider>((ref) {
  final storage = ref.read(storageProvider);
  return ApiProvider(
    storageProvider: storage,
    onUnauthorizedNavigate: () => redirectExpiredSession(appRouter),
  );
});

// ==================== Service Providers (KeepAlive Singletons) ====================

final videoParserServiceProvider = Provider<VideoParserService>((ref) {
  return VideoParserService();
});

final videoCompressServiceProvider = Provider<VideoCompressService>((ref) {
  return VideoCompressService(storageProvider: ref.read(storageProvider));
});

final recordServiceProvider = Provider<RecordService>((ref) {
  return RecordService(storageProvider: ref.read(storageProvider));
});

final downloadServiceProvider = Provider<DownloadService>((ref) {
  return DownloadService(
    storageProvider: ref.read(storageProvider),
    recordService: ref.read(recordServiceProvider),
  );
});

final videoConverterServiceProvider = Provider<VideoConverterService>((ref) {
  return VideoConverterService(
    storageProvider: ref.read(storageProvider),
    recordService: ref.read(recordServiceProvider),
  );
});

final videoPlayerServiceProvider = Provider<VideoPlayerService>((ref) {
  return VideoPlayerService();
});

final userServiceProvider = Provider<UserService>((ref) {
  return UserService(
    apiProvider: ref.read(apiProvider),
    storageProvider: ref.read(storageProvider),
  );
});

// ==================== Repository Providers ====================

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return UserRepository(
    apiProvider: ref.read(apiProvider),
    storageProvider: ref.read(storageProvider),
  );
});

final videoRepositoryProvider = Provider<VideoRepository>((ref) {
  return VideoRepository(
    apiProvider: ref.read(apiProvider),
    storageProvider: ref.read(storageProvider),
    videoParserService: ref.read(videoParserServiceProvider),
    recordService: ref.read(recordServiceProvider),
  );
});

final downloadRepositoryProvider = Provider<DownloadRepository>((ref) {
  return DownloadRepository(
    downloadService: ref.read(downloadServiceProvider),
    storageProvider: ref.read(storageProvider),
  );
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepository(
    apiProvider: ref.read(apiProvider),
  );
});

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  return FeedbackRepository(
    apiProvider: ref.read(apiProvider),
  );
});

final videoConverterRepositoryProvider =
    Provider<VideoConverterRepository>((ref) {
  return VideoConverterRepository(
    videoConverterService: ref.read(videoConverterServiceProvider),
  );
});

final videoPlayerRepositoryProvider = Provider<VideoPlayerRepository>((ref) {
  return VideoPlayerRepository(
    videoPlayerService: ref.read(videoPlayerServiceProvider),
  );
});

// ==================== Bootstrap Provider ====================

final appBootstrapProvider = FutureProvider<void>((ref) async {
  await servicesReady;
});
