import 'dart:convert';
import 'dart:io';

/// 桌面端的键值配置存储：直接读写 JSON 文件。
///
/// 为什么不用 `get_storage`：它的路径写死成 `<容器名>.gs`，后缀动不了，而
/// 我们要能读写 `GetStorage.ge`。自己管文件的另一个好处是格式完全一致，
/// 原来就是 JSON，前后兼容。
///
/// 这个类依赖 `dart:io`，只能在桌面端用。web 端走同目录的
/// `app_storage_file_stub.dart`，由 `app_storage_file.dart` 条件导入。
class AppStorageFile {
  /// [file] 是实际读写的文件；[fileName] 只在无法拿到目录时兜底用。
  ///
  /// 两个参数都保留是为了和 web 版构造签名一致，条件导入才能互换。
  AppStorageFile({File? file, String? fileName})
    : file = file ?? File(fileName ?? 'GetStorage.gs');

  /// 实际读写的文件。
  final File file;

  Map<String, dynamic>? _cache;

  /// 写入串行排队，避免并发写坏文件。
  Future<void> _writeChain = Future<void>.value();

  /// 配置文件路径，设置页显示用。
  String get path => file.path;

  /// 读一个值，不存在返回 null。
  T? read<T>(String key) {
    final value = _data()[key];
    if (value is T) {
      return value;
    }
    // JSON 里数字都是 int/double，和调用方声明的类型偶有出入，做一次宽松转换。
    if (T == double && value is num) {
      return value.toDouble() as T;
    }
    if (T == int && value is num) {
      return value.toInt() as T;
    }
    return value as T?;
  }

  /// 写一个值。立即进内存，落盘串行排队。
  Future<void> write(String key, dynamic value) {
    _data()[key] = value;
    return _flush();
  }

  /// 删除一个键。
  Future<void> remove(String key) {
    _data().remove(key);
    return _flush();
  }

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
      // 写失败不打断界面操作，下次写会重试。
    }
  }

  /// 懒加载并缓存；文件坏了当空配置处理，不抛异常。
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
