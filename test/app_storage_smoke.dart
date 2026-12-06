import 'dart:convert';
import 'dart:io';

import 'package:oasx/service/app_storage/app_storage_file.dart';

/// 验证自管存储层的读写行为。不依赖 Flutter，用 dart run 直接跑。
void main() {
  final dir = Directory.systemTemp.createTempSync('oasx_storage_test');
  final geFile = File('${dir.path}${Platform.pathSeparator}GetStorage.ge');
  final gsFile = File('${dir.path}${Platform.pathSeparator}GetStorage.gs');

  // 模拟已有的 .ge（被打补丁那份，指向 easy-install）
  geFile.writeAsStringSync(jsonEncode({
    'rootPathServer': r'E:\Games\yys\OAS\OnmyojiAutoScript-easy-install',
    'dark': true,
    'language': 'zh-CN',
  }));

  final storage = AppStorageFile(file: geFile);

  // 1) 读已有值
  _check(
    storage.read<String>('rootPathServer') ==
        r'E:\Games\yys\OAS\OnmyojiAutoScript-easy-install',
    'read .ge rootPathServer',
  );
  _check(storage.read<bool>('dark') == true, 'read .ge dark');
  _check(storage.read<String>('missing') == null, 'read missing key -> null');

  // 2) 写新值并立即读回（内存）
  storage.write('address', '127.0.0.1:22288');
  _check(storage.read<String>('address') == '127.0.0.1:22288', 'write then read');

  // 3) 落盘后重新打开应该还在
  Future<void>(() async {}).then((_) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final reopened = AppStorageFile(file: geFile);
    _check(
      reopened.read<String>('address') == '127.0.0.1:22288',
      'persisted to disk',
    );
    _check(
      reopened.read<String>('rootPathServer') ==
          r'E:\Games\yys\OAS\OnmyojiAutoScript-easy-install',
      'existing keys preserved after write',
    );

    // 4) 关键：写 .ge 不能碰 .gs
    _check(!gsFile.existsSync(), '.gs untouched (not created)');

    // 5) 两个文件并存，各存各的
    gsFile.writeAsStringSync(jsonEncode({
      'rootPathServer': r'E:\Games\yys\OAS\OnmyojiAutoScript-easy-install_dev',
    }));
    final gsStorage = AppStorageFile(file: gsFile);
    _check(
      gsStorage.read<String>('rootPathServer') ==
          r'E:\Games\yys\OAS\OnmyojiAutoScript-easy-install_dev',
      'gs keeps its own rootPath',
    );
    _check(
      AppStorageFile(file: geFile).read<String>('rootPathServer') ==
          r'E:\Games\yys\OAS\OnmyojiAutoScript-easy-install',
      'ge unaffected by gs',
    );

    dir.deleteSync(recursive: true);
    print(_failed == 0 ? '\nALL PASS ($_passed)' : '\n$_failed FAILED');
    exit(_failed == 0 ? 0 : 1);
  });
}

int _passed = 0;
int _failed = 0;

void _check(bool ok, String label) {
  if (ok) {
    _passed++;
    print('  PASS  $label');
  } else {
    _failed++;
    print('  FAIL  $label');
  }
}
