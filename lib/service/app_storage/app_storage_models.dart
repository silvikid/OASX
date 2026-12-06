/// 配置文件档位。
///
/// 需求很明确：两个 OASX，一个读 `.gs`，一个读 `.ge`，各管各的 OAS，互不干扰。
/// 所以只有两档，没有第三种花样。
///
/// 为什么能直接指定 `.ge`：`get_storage` 的文件名后缀在它源码里写死成 `.gs`，
/// 改不了；这里不用它，自己读写 JSON 文件，文件名随便定。
enum StorageProfile {
  /// `GetStorage.ge`：自己这份 OASX 用的。**默认值**。
  ge,

  /// `GetStorage.gs`：原版 OASX 用的，保持不动。
  gs;

  /// 默认读 `.ge`。
  static const StorageProfile defaultValue = StorageProfile.ge;

  static StorageProfile parse(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'gs' => gs,
      _ => ge,
    };
  }

  String get value => switch (this) {
    StorageProfile.ge => 'ge',
    StorageProfile.gs => 'gs',
  };

  /// 文件名，直接就是磁盘上的名字。
  String get fileName => switch (this) {
    StorageProfile.ge => 'GetStorage.ge',
    StorageProfile.gs => 'GetStorage.gs',
  };

  String get label => fileName;
}
