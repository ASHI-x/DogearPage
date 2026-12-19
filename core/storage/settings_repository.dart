import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_store.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:flutter/foundation.dart';

/// 设置读写。
///
/// 生效优先级：单书设置 > 全局设置 > 内置默认值（见《策划书》13）。
/// 覆盖粒度为按 key 逐项覆盖，不整组替换。
///
/// 全局设置载入内存，读取同步；写入先改内存再落存储（乐观更新），
/// 界面无需等待磁盘。
class SettingsRepository extends ChangeNotifier {
  SettingsRepository({required this.store, required this.clock});

  final SettingsStore store;
  final Clock clock;
  final TimeSource _time = const TimeSource();

  final Map<String, String> _global = <String, String>{};

  /// 最近一次全局写入失败的原因；根节点监听它弹提示，显示后置空。
  ///
  /// 内容是底层异常的 `toString()`，只用于排查；给用户看的文案由监听方
  /// 本地化，避免把数据库细节拼进界面。
  final ValueNotifier<String?> writeError = ValueNotifier<String?>(null);

  /// 从存储载入全局设置。未写入的项不落库，读取时取默认值。
  Future<void> load() async {
    final Map<String, String> values = await store.readAll();
    _global
      ..clear()
      ..addAll(values);
    notifyListeners();
  }

  /// 取全局设置值；未写入时返回该键的默认值。
  ///
  /// 库里的坏行（手工改过、旧版本写过）按「未写入」处理：回落该键默认值，
  /// 而不是 codec 的 0——`review.daily_new` 读成 0 会变成「不限」。
  T get<T>(SettingKey<T> key) {
    final String? raw = _global[key.id];
    if (raw == null) {
      return key.defaultValue;
    }
    return key.codec.tryDecode(raw) ?? key.defaultValue;
  }

  /// 是否被显式写过（用于判断"已覆盖"）。
  bool isExplicitlySet<T>(SettingKey<T> key) => _global.containsKey(key.id);

  /// 写入全局设置。同值不重复写。
  ///
  /// 先改内存并通知，再 `await` 落库：拖动滑块时每帧都会写一次，等磁盘
  /// 再通知会让界面卡在旧值上。写失败则回滚内存值、再通知一次，并把原因
  /// 交给 [writeError]。失败不向调用方抛出：调用点多为不 `await` 的 UI 回调，
  /// 抛出只会变成未处理异常，提示统一由根节点负责。
  Future<void> set<T>(SettingKey<T> key, T value) async {
    final String encoded = key.codec.encode(value);
    final String? previous = _global[key.id];
    if (previous == encoded) {
      return;
    }
    _global[key.id] = encoded;
    notifyListeners();
    try {
      await store.write(key.id, encoded, updatedAt: _time.iso(clock));
    } catch (error) {
      // 只有内存里仍是本次写入时才回滚：期间若有更新的写入，不能被旧值覆盖。
      if (_global[key.id] == encoded) {
        if (previous == null) {
          _global.remove(key.id);
        } else {
          _global[key.id] = previous;
        }
        notifyListeners();
      }
      writeError.value = '$error';
    }
  }

  /// 恢复为内置默认值（删除该行）。
  Future<void> reset<T>(SettingKey<T> key) async {
    if (!_global.containsKey(key.id)) {
      return;
    }
    await store.delete(key.id);
    _global.remove(key.id);
    notifyListeners();
  }

  /// 某本书的全部覆盖项。
  Future<Map<String, String>> bookOverrides(String bookId) =>
      store.readBookOverrides(bookId);

  /// 读取某本书生效的值：有覆盖取覆盖，否则取全局。
  Future<T> effectiveForBook<T>(SettingKey<T> key, String bookId) async {
    final Map<String, String> overrides = await store.readBookOverrides(bookId);
    final String? raw = overrides[key.id];
    if (raw == null) {
      return get(key);
    }
    return key.codec.tryDecode(raw) ?? key.defaultValue;
  }

  /// 写入单书覆盖。
  Future<void> setBookOverride<T>(
    String bookId,
    SettingKey<T> key,
    T value,
  ) async {
    await store.writeBookOverride(
      bookId,
      key.id,
      key.codec.encode(value),
      updatedAt: _time.iso(clock),
    );
    notifyListeners();
  }

  /// 取消某一项的覆盖，恢复为跟随全局。
  Future<void> clearBookOverride(String bookId, String keyId) async {
    await store.deleteBookOverride(bookId, keyId);
    notifyListeners();
  }

  /// 清除某本书的全部覆盖。
  Future<void> clearAllBookOverrides(String bookId) async {
    await store.deleteBookOverrides(bookId);
    notifyListeners();
  }

  /// 关闭底层存储。不覆盖 ChangeNotifier.dispose，另起名以免漏调父类。
  Future<void> close() => store.close();

  /// 让订阅者重建一次。
  ///
  /// 用于「设置以外、但影响设置界面显示」的共享状态：例如资源包字体回退链
  /// 是静态可变值、没有自己的通知源，装完字体包后设置页的预览要按新回退链
  /// 重画。只在确有需要时调用，不要拿它替代真正的写入。
  void refresh() => notifyListeners();

  @override
  void dispose() {
    writeError.dispose();
    super.dispose();
  }
}

/// 时间文本生成，集中在两处使用，避免格式漂移。
class TimeSource {
  const TimeSource();

  String iso(Clock clock) => clock.now().toUtc().toIso8601String();
}
