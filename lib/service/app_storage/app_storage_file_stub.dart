/// 网页端的键值配置存储：内存 Map。
///
/// 浏览器没有本地文件，也没有多个副本要隔离的概念，所以不碰 `dart:io`
/// （web 编译会直接失败）。行为和改造前一致：本次会话能读写，刷新就没了。
class AppStorageFile {
  /// 网页端没有文件，两个参数都只是为了和桌面版构造签名一致。
  AppStorageFile({Object? file, String? fileName});

  final Map<String, dynamic> _data = <String, dynamic>{};

  /// 网页端没有真实文件路径。
  String get path => '(浏览器内存存储)';

  /// 读一个值，不存在返回 null。
  T? read<T>(String key) {
    final value = _data[key];
    if (value is T) {
      return value;
    }
    if (T == double && value is num) {
      return value.toDouble() as T;
    }
    if (T == int && value is num) {
      return value.toInt() as T;
    }
    return value as T?;
  }

  /// 写一个值。
  Future<void> write(String key, dynamic value) async {
    _data[key] = value;
  }

  /// 删除一个键。
  Future<void> remove(String key) async {
    _data.remove(key);
  }
}
