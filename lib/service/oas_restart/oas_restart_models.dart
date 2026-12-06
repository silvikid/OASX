/// 「重启 OAS」按钮的结果，界面只关心这三件事：成没成、连没连上、要说什么。
///
/// 单独成文件是为了让 web 与桌面两条实现共用同一份类型定义——两边的
/// 实现文件里各自的 `dart:io` 依赖不能出现在这里。
class OasRestartResult {
  const OasRestartResult({
    required this.supported,
    required this.success,
    required this.connected,
    required this.message,
    this.steps = const <String>[],
  });

  /// 当前平台能不能重启 OAS（浏览器里拉不起进程，固定 false）。
  final bool supported;

  /// 关闭 + 拉起两个动作是否都执行成功。
  final bool success;

  /// 拉起之后是否已经能连上 OAS 服务。
  final bool connected;

  /// 给用户看的一句话结论。
  final String message;

  /// 逐条过程记录，界面上按需展开，出问题时能看出卡在哪一步。
  final List<String> steps;

  /// 浏览器预览里用的占位结果。
  factory OasRestartResult.unsupported() {
    return const OasRestartResult(
      supported: false,
      success: false,
      connected: false,
      message: '浏览器里无法拉起 OAS 进程，请用桌面版 OASX 重启',
    );
  }
}
