/// 常用输入校验工具，替代 GetUtils。
class AppValidators {
  AppValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^(([^<>()[\]\\.,;:\s@\"]+(\.[^<>()[\]\\.,;:\s@\"]+)*)|(\".+\"))@((\[[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\])|(([a-zA-Z\-0-9]+\.)+[a-zA-Z]{2,}))$',
  );

  static bool isEmail(String? value) {
    if (value == null || value.isEmpty) return false;
    return _emailRegex.hasMatch(value.trim());
  }
}
