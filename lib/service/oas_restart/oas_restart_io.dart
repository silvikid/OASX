import 'dart:async';
import 'dart:io';

import 'package:oasx/modules/server/models/deploy_python_config.dart';
import 'package:oasx/modules/server/models/oas_pythonw_cleaner.dart';
import 'package:oasx/service/oas_restart/oas_restart_models.dart';

/// 桌面版「重启 OAS」：结束服务 → 杀掉本目录的 pythonw.exe → 直接拉起 server.py。
///
/// 和 ServerController.run() 的区别是**不跑** deploy.installer：那条流程会拉
/// git、装依赖，动辄几十秒到几分钟，不适合当"重启"按钮。这里的语义是
/// "把进程重来一遍"，部署/更新仍然走 Server 页。
class OasRestartRunner {
  const OasRestartRunner();

  /// 桌面平台都支持（Windows 走 pythonw.exe，其它平台基本用不到 OAS）。
  bool get isSupported => Platform.isWindows;

  /// 执行一次重启。
  ///
  /// [killServer] 走 OAS 的 `/home/kill_server` 接口，让它自己收尾（关 image /
  /// OCR 服务）；接口不通也无所谓，后面按进程路径兜底。返回 false 只表示这次
  /// 接口没成功，不代表不能继续。
  ///
  /// [probeAddress] 用来在拉起后轮询服务是否就绪；不传就只等进程起来。
  Future<OasRestartResult> restart({
    required String rootPath,
    Future<bool> Function()? killServer,
    Future<bool> Function()? probeAddress,
    Duration startupTimeout = const Duration(seconds: 90),
  }) async {
    final steps = <String>[];
    final root = rootPath.trim();
    if (root.isEmpty) {
      return const OasRestartResult(
        supported: true,
        success: false,
        connected: false,
        message: '还没有设置 OAS 根目录',
        steps: <String>['rootPathServer 为空'],
      );
    }

    final pythonConfig = _readPythonConfig(root, steps);
    if (pythonConfig == null) {
      return OasRestartResult(
        supported: true,
        success: false,
        connected: false,
        message: '读不到 deploy.yaml 里的 Python 配置',
        steps: steps,
      );
    }

    // 1) 让 OAS 自己优雅退出；失败继续，下一步按进程路径兜底。
    if (killServer != null) {
      final killed = await _tryStep(
        steps,
        '调用 /home/kill_server 结束服务',
        killServer,
      );
      if (!killed) {
        steps.add('kill_server 接口不可用，改由进程清理兜底');
      }
    }

    // 2) 只清理这个 OAS 目录下的 pythonw.exe，不碰机器上别的 Python 程序。
    await _stopOwnedProcesses(root, pythonConfig, steps);

    // 3) 等服务真正释放端口，否则新进程会因端口占用直接退出。
    final released = await _waitUntilNoOwnedProcess(
      root,
      pythonConfig,
      const Duration(seconds: 15),
    );
    steps.add(released ? '旧进程已全部退出' : '10 秒内仍有旧进程残留，继续尝试启动');

    // 4) 拉起 server.py。
    final started = await _startServer(root, pythonConfig, steps);
    if (!started) {
      return OasRestartResult(
        supported: true,
        success: false,
        connected: false,
        message: 'OAS 进程没能启动，看看 OAS 自己的 log',
        steps: steps,
      );
    }

    // 5) 等它就绪。连不上也算"进程已拉起"，只是提示语气不同。
    final connected = probeAddress == null
        ? false
        : await _waitUntilConnected(probeAddress, startupTimeout, steps);

    return OasRestartResult(
      supported: true,
      success: true,
      connected: connected,
      message: connected
          ? 'OAS 已重启并连上'
          : (probeAddress == null
                ? 'OAS 进程已启动'
                : 'OAS 进程已启动，但还没连上（可能仍在初始化）'),
      steps: steps,
    );
  }

  /// 读取 deploy.yaml；文件缺失或 YAML 坏了都在 [steps] 里留痕。
  DeployPythonConfig? _readPythonConfig(String root, List<String> steps) {
    try {
      final config = DeployPythonConfig.read(root);
      final pythonPath = config.getPythonPath(root);
      final pythonwPath = config.getPythonwPath(root);
      steps.add('python: $pythonPath');
      steps.add('pythonw: $pythonwPath');
      if (!File(pythonwPath).existsSync()) {
        steps.add('警告：pythonw.exe 不存在，启动可能失败');
      }
      return config;
    } catch (e) {
      steps.add('读取 deploy.yaml 失败: $e');
      return null;
    }
  }

  /// 结束本目录所有的 pythonw.exe（含它们的子进程）。
  Future<void> _stopOwnedProcesses(
    String root,
    DeployPythonConfig pythonConfig,
    List<String> steps,
  ) async {
    try {
      final cleaner = OasPythonwCleaner(
        rootPath: root,
        pythonwPath: pythonConfig.getPythonwPath(root),
      );
      final result = await cleaner.cleanup();
      if (!result.supported) {
        steps.add('当前平台不支持 pythonw.exe 清理');
        return;
      }
      if (result.failure != null) {
        steps.add('进程清理未完成: ${result.failure}');
        return;
      }
      if (result.killed.isEmpty) {
        steps.add('没有找到属于本目录的 pythonw.exe 进程');
        return;
      }
      steps.add('已结束 ${result.killed.length} 个 pythonw.exe: '
          '${result.killed.join(', ')}');
    } catch (e) {
      steps.add('进程清理异常: $e');
    }
  }

  /// 轮询等待旧进程全部消失。
  Future<bool> _waitUntilNoOwnedProcess(
    String root,
    DeployPythonConfig pythonConfig,
    Duration timeout,
  ) async {
    final deadline = DateTime.now().add(timeout);
    final cleaner = OasPythonwCleaner(
      rootPath: root,
      pythonwPath: pythonConfig.getPythonwPath(root),
    );
    while (DateTime.now().isBefore(deadline)) {
      final result = await cleaner.cleanup();
      if (!result.supported || result.failure != null) {
        return true;
      }
      if (result.killed.isEmpty) {
        return true;
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return false;
  }

  /// 用 pythonw.exe 拉起 server.py，转后台运行、不占用本进程。
  Future<bool> _startServer(
    String root,
    DeployPythonConfig pythonConfig,
    List<String> steps,
  ) async {
    final pythonwPath = pythonConfig.getPythonwPath(root);
    if (!File(pythonwPath).existsSync()) {
      steps.add('启动失败：找不到 $pythonwPath');
      return false;
    }
    if (!File('$root\\server.py').existsSync()) {
      steps.add('启动失败：$root\\server.py 不存在');
      return false;
    }
    try {
      await Process.start(
        pythonwPath,
        const <String>['server.py'],
        workingDirectory: root,
        environment: _buildEnvironment(root),
        mode: ProcessStartMode.detached,
        runInShell: false,
      );
      steps.add('已启动: $pythonwPath server.py');
      return true;
    } catch (e) {
      steps.add('启动失败: $e');
      return false;
    }
  }

  /// 和 ServerController 里手动部署时用的 PATH 保持一致。
  Map<String, String> _buildEnvironment(String root) {
    final basePath = Platform.environment['PATH'] ?? '';
    final extra = <String>[
      root,
      '$root\\toolkit\\Git\\mingw64\\bin',
      '$root\\toolkit',
      '$root\\toolkit\\Lib\\site-packages\\adbutils\\binaries',
      '$root\\toolkit\\Scripts',
    ];
    final separator = Platform.isWindows ? ';' : ':';
    final path = basePath.isEmpty
        ? extra.join(separator)
        : '$basePath$separator${extra.join(separator)}';
    return <String, String>{'PATH': path};
  }

  /// 轮询 [probe] 直到连通或超时。
  Future<bool> _waitUntilConnected(
    Future<bool> Function() probe,
    Duration timeout,
    List<String> steps,
  ) async {
    final deadline = DateTime.now().add(timeout);
    var attempt = 0;
    while (DateTime.now().isBefore(deadline)) {
      attempt += 1;
      try {
        if (await probe()) {
          steps.add('第 $attempt 次探测已连通');
          return true;
        }
      } catch (_) {
        // 探测失败只是"还没起来"，继续等。
      }
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    steps.add('等了 ${timeout.inSeconds} 秒仍未连通');
    return false;
  }

  /// 执行一个可能失败的步骤，只记录结果、不抛出。
  Future<bool> _tryStep(
    List<String> steps,
    String label,
    Future<bool> Function() action,
  ) async {
    try {
      final ok = await action();
      steps.add(ok ? '$label：成功' : '$label：返回失败');
      return ok;
    } catch (e) {
      steps.add('$label：异常 $e');
      return false;
    }
  }
}
