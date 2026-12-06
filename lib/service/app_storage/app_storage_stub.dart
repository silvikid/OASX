import 'package:oasx/service/app_storage/app_storage_file.dart';
import 'package:oasx/service/app_storage/app_storage_models.dart';

/// 网页端固定按默认档位显示，和桌面版保持一致。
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
