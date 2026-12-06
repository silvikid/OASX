import 'package:oasx/service/app_storage/app_storage_models.dart';

/// 浏览器端的配置存储：内存 Map。
///
/// 网页端没有本地配置文件，也不碰 dart:io（web 编译会直接失败）。
/// 行为和改造前一致：这次会话里能读写，刷新就没了。
class AppStorageFile {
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

/// 网页端固定按 `.ge` 显示，和桌面版默认一致。
StorageProfile get currentStorageProfile => StorageProfile.defaultValue;

AppStorageFile? _storage;

/// 统一的配置访问入口。
AppStorageFile appStorage() => _storage ??= AppStorageFile();

/// 浏览器里无需解析档位。
Future<String> resolveAppStorageContainer() async => 'web';

/// 浏览器里切换档位不生效。
Future<bool> writeStorageProfile(StorageProfile profile) async => false;

/// 浏览器里没有本地文件路径。
Future<String?> currentStorageFilePath() async => null;

/// 浏览器里没有可选文件。
Future<String?> storagePathFor(StorageProfile profile) async => null;
