import 'dart:math';

/// 本地记录 ID。
///
/// 不引入 uuid 依赖：16 字节随机数的十六进制表示足够避免本地碰撞，
/// 前缀让日志里一眼看出是什么对象。
class Id {
  Id._();

  static final Random _random = Random.secure();

  /// 生成 `<prefix>_<24 位十六进制>`。
  static String next(String prefix) {
    final List<int> bytes = List<int>.generate(12, (_) => _random.nextInt(256));
    final String hex = bytes
        .map((int b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${prefix}_$hex';
  }
}
