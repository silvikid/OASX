import 'package:oasx/service/oas_restart/oas_restart_models.dart';

/// 浏览器里没有本地进程可以拉起来，重启 OAS 只能是桌面版的能力。
///
/// 这里保持和 [OasRestartRunner.restart] 完全相同的签名，调用方不用关心平台。
class OasRestartRunner {
  const OasRestartRunner();

  /// 当前平台是否支持重启 OAS。
  bool get isSupported => false;

  /// 浏览器里固定返回「不支持」，不抛异常。
  Future<OasRestartResult> restart({
    required String rootPath,
    Future<bool> Function()? killServer,
    Future<bool> Function()? probeAddress,
    Duration startupTimeout = const Duration(seconds: 60),
  }) async {
    return OasRestartResult.unsupported();
  }
}
