// AppStorageFile 的平台选择：桌面读写文件，浏览器用内存。
//
// 业务代码只 import 这个文件拿类型，不用关心平台。
export 'package:oasx/service/app_storage/app_storage_file_stub.dart'
    if (dart.library.io) 'package:oasx/service/app_storage/app_storage_file_io.dart';
