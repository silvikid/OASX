// 「重启 OAS」的结果类型与平台实现。
//
// 浏览器里没有本地进程，重启 OAS 只能由桌面版执行；用条件导入把 dart:io
// 那份实现挡在 web 编译之外，调用方只认这一份接口。
export 'package:oasx/service/oas_restart/oas_restart_models.dart';
export 'package:oasx/service/oas_restart/oas_restart_stub.dart'
    if (dart.library.io) 'package:oasx/service/oas_restart/oas_restart_io.dart';
