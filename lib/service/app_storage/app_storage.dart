// 配置文件的存放方式：独立 / 沿用 .ge / 共用。
//
// 为什么要分平台：桌面版要按可执行目录生成专属文件名、还要做首次迁移，
// 这些都依赖 dart:io；浏览器里没有这些概念，条件导入把它挡在外面。
export 'package:oasx/service/app_storage/app_storage_models.dart';
export 'package:oasx/service/app_storage/app_storage_stub.dart'
    if (dart.library.io) 'package:oasx/service/app_storage/app_storage_io.dart';
