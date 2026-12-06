import 'dart:convert';
import 'dart:io';

/// 极简的键值配置存储，直接读写 JSON 文件。
///
/// 为什么不用 `get_storage`：它的文件路径写死成 `<容器名>.gs`，后缀动不了，
/// 而我们要能读写 `GetStorage.ge`（那是给第二个 OASX 副本打补丁时用的文件）。
/// 自己管文件的另一个好处是格式完全一致——原来就是 JSON，前后兼容。
///
/// 注意：这个文件依赖 `dart:io`，只能在 IO 平台用。web 端走
/// `app_storage_stub.dart` 里同名的内存实现。
class AppStorageFile {
  AppStorageFile({
    required this.file,
  });

  /// 实际读写的文件。
  final File file;

  Map<String, dynamic>? _cache;
  Future<void> _writeChain = Future<void>.value();

  /// 配置文件路径，给设置页显示。
  String get path => file.path;

  /// 读一个值，不存在返回 null。
  T? read<T>(String key) {
    final value = _data()[key];
    if (value is T) {
      return value;
    }
    // JSON 解码出来的数字统一是 int/double，和调用方声明的类型偶有出入
    // （比如 int 读成 double），这里做一次宽松转换，避免静默读到 null。
    if (T == double && value is num) {
      return value.toDouble() as T;
    }
    if (T == int && value is num) {
      return value.toInt() as T;
    }
    return value as T?;
  }

  /// 写一个值。立即进内存，落盘串行排队，避免并发写坏文件。
  Future<void> write(String key, dynamic value) {
    _data()[key] = value;
    return _flush();
  }

  /// 删除一个键。
  Future<void> remove(String key) {
    _data().remove(key);
    return _flush();
  }

  /// 落盘。
  Future<void> _flush() {
    _writeChain = _writeChain.then((_) => _writeNow());
    return _writeChain;
  }

  Future<void> _writeNow() async {
    try {
      final parent = file.parent;
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }
      await file.writeAsString(jsonEncode(_data()), flush: true);
    } catch (_) {
      // 写失败不应该打断界面操作，下次写会重试。
    }
  }

  /// 懒加载并缓存；文件坏了就当空配置，不抛异常。
  Map<String, dynamic> _data() {
    final cached = _cache;
    if (cached != null) {
      return cached;
    }
    var loaded = <String, dynamic>{};
    try {
      if (file.existsSync()) {
        final text = file.readAsStringSync().trim();
        if (text.isNotEmpty) {
          final decoded = jsonDecode(text);
          if (decoded is Map<String, dynamic>) {
            loaded = decoded;
          }
        }
      }
    } catch (_) {
      // 解析失败按空配置处理。
    }
    _cache = loaded;
    return loaded;
  }
}
