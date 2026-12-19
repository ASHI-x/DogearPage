import 'package:dogearpage/core/failures.dart';

/// 显式的成功/失败返回值。
///
/// 约定：可预期的失败用 [Result] 表达，不靠异常控制流程；
/// 只有真正非预期的错误才抛出，由启动层统一兜底。
sealed class Result<T> {
  const Result();

  /// 成功。
  const factory Result.ok(T value) = Ok<T>;

  /// 失败。
  const factory Result.err(AppFailure failure) = Err<T>;

  bool get isOk => this is Ok<T>;

  bool get isErr => this is Err<T>;

  T? get valueOrNull => switch (this) {
    Ok<T>(:final T value) => value,
    Err<T>() => null,
  };

  AppFailure? get failureOrNull => switch (this) {
    Ok<T>() => null,
    Err<T>(:final AppFailure failure) => failure,
  };

  /// 成功时映射值，失败时保持失败。
  Result<R> map<R>(R Function(T value) transform) => switch (this) {
    Ok<T>(:final T value) => Ok<R>(transform(value)),
    Err<T>(:final AppFailure failure) => Err<R>(failure),
  };

  /// 成功时继续返回 [Result]，失败时保持失败。
  Result<R> flatMap<R>(Result<R> Function(T value) transform) => switch (this) {
    Ok<T>(:final T value) => transform(value),
    Err<T>(:final AppFailure failure) => Err<R>(failure),
  };

  /// 成功时返回值，失败时返回兜底值。
  T getOrElse(T fallback) => switch (this) {
    Ok<T>(:final T value) => value,
    Err<T>() => fallback,
  };
}

/// 成功。
final class Ok<T> extends Result<T> {
  const Ok(this.value);

  final T value;
}

/// 失败。
final class Err<T> extends Result<T> {
  const Err(this.failure);

  final AppFailure failure;
}
