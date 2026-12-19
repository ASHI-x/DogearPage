/// 构建信息。
///
/// 版本号与 `pubspec.yaml` 的 `version` 必须一致（有测试校验）；
/// 构建号只用于区分候选版，不进版本号本体。
class BuildInfo {
  const BuildInfo._();

  /// 版本号：主.次.修订，三段纯数字。
  static const String version = '0.44.0';

  /// 构建号。
  static const String buildNumber = '67';

  /// 构建日期。
  static const String buildDate = '2026-12-12';
}
