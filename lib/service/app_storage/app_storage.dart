// 配置文件的读写入口：选哪份文件、怎么读写。
//
// 平台差异由内部的条件导入处理，调用方只 import 这一个文件即可。
export 'package:oasx/service/app_storage/app_storage_models.dart';
export 'package:oasx/service/app_storage/app_storage_file.dart';
export 'package:oasx/service/app_storage/app_storage_stub.dart'
    if (dart.library.io) 'package:oasx/service/app_storage/app_storage_io.dart';
