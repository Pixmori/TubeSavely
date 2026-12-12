import 'package:get/get.dart';
import '../controllers/workspace_controller.dart';
import '../../history/controllers/history_controller.dart';
import '../../profile/controllers/profile_controller.dart';
import '../../video/convert/controllers/convert_controller.dart';

class MainBinding extends Bindings {
  @override
  void dependencies() {
    Get.put<WorkspaceController>(
      WorkspaceController(),
      permanent: true,
    );

    // 预先加载核心标签页与工具控制器
    Get.put<HistoryController>(
      HistoryController(),
      permanent: true,
    );

    Get.put<ProfileController>(
      ProfileController(),
      permanent: true,
    );

    Get.lazyPut<ConvertController>(
      () => ConvertController(),
      fenix: true,
    );
  }
}
