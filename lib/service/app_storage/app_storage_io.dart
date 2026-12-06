import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:oasx/service/app_storage/app_storage_file.dart';
import 'package:oasx/service/app_storage/app_storage_models.dart';

/// 当前档位，启动时定一次。
StorageProfile _profile = StorageProfile.defaultValue;

/// 当前存储实例。
AppStorageFile? _storage;

/// 文档目录，启动时缓存。
Directory? _cachedDir;

/// 取当前档位。
StorageProfile get currentStorageProfile => _profile;

/// 统一的配置访问入口。
///
/// 所有读写配置的地方都走它。不要再直接 `GetStorage()`——那个会绕回固定的
/// `GetStorage.gs`，把档位判断架空。
AppStorageFile appStorage() {
  final existing = _storage;
  if (existing != null) {
    return existing;
  }
  final dir = _cachedDir;
  if (dir == null) {
    // 正常路径下 resolveAppStorageContainer 已建好；这里兜底避免空指针。
    return AppStorageFile(file: File(StorageProfile.defaultValue.fileName));
  }
  return _storage = AppStorageFile(file: _fileFor(_profile, dir));
}

/// 启动时先调它，确定读哪份配置。
///
/// 返回实际文件路径。
Future<String> resolveAppStorageContainer() async {
  _cachedDir = await getApplicationDocumentsDirectory();
  _profile = await _readProfile(_cachedDir!);
  _storage = AppStorageFile(file: _fileFor(_profile, _cachedDir!));
  return _storage!.path;
}

/// 切档位。只写一个记录文件，不动任何配置内容——`.gs` 和 `.ge` 各自留着。
Future<bool> writeStorageProfile(StorageProfile profile) async {
  try {
    final dir = _cachedDir ?? await getApplicationDocumentsDirectory();
    _profileFile(dir).writeAsStringSync(
      jsonEncode(<String, dynamic>{'profile': profile.value}),
      flush: true,
    );
    return true;
  } catch (_) {
    return false;
  }
}

/// 某个档位对应的文件路径，设置页里显示用。
Future<String?> storagePathFor(StorageProfile profile) async {
  try {
    final dir = _cachedDir ?? await getApplicationDocumentsDirectory();
    return _fileFor(profile, dir).path;
  } catch (_) {
    return null;
  }
}

/// 当前实际在用的文件路径。
Future<String?> currentStorageFilePath() async => _storage?.path;

/// 档位记录文件。
///
/// 不能存在配置文件里（那要先知道读哪个文件才能读出来，鸡生蛋），
/// 所以单独一个小 JSON，和配置文件同目录。
File _profileFile(Directory dir) =>
    File('${dir.path}${Platform.pathSeparator}oasx_storage_profile.json');

File _fileFor(StorageProfile profile, Directory dir) {
  return File('${dir.path}${Platform.pathSeparator}${profile.fileName}');
}

Future<StorageProfile> _readProfile(Directory dir) async {
  try {
    final file = _profileFile(dir);
    if (!file.existsSync()) {
      return StorageProfile.defaultValue;
    }
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is Map<String, dynamic>) {
      return StorageProfile.parse('${decoded['profile'] ?? ''}');
    }
  } catch (_) {
    // 坏文件按默认档位。
  }
  return StorageProfile.defaultValue;
}
