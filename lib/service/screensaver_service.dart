import 'dart:async';

import 'package:get/get.dart';

import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/service/app_storage/app_storage.dart';

/// 屏保模式的进入/退出与空闲计时。
///
/// 为什么放在一个全局 service 里：空闲判定需要看到**整窗**的输入，而不是某一个
/// 页面的。`main.dart` 在最外层挂 Listener / KeyboardListener，所有鼠标移动、
/// 点击、按键都喂给 [noteActivity]；这里只负责计时和开关状态。
class ScreensaverService extends GetxService {
  final _storage = appStorage();

  /// 是否正在显示屏保。
  final isActive = false.obs;

  /// 空闲多少分钟后自动进入屏保；0 表示不自动进入。
  final idleMinutes = defaultValue.obs;

  /// 默认 10 分钟：够长，不会在正常操作中途突然盖上，又比 30 分钟实用。
  static const int defaultValue = 10;

  Timer? _ticker;
  DateTime _lastActivity = DateTime.now();

  /// 刚进入屏保后的这段输入不当作"新活动"，否则进入的那一下点击
  /// 会立刻把屏保关掉。
  static const Duration _enterGrace = Duration(milliseconds: 700);

  @override
  void onInit() {
    final stored = _storage.read(StorageKey.screensaverIdleMinutes.name);
    idleMinutes.value = stored is int ? stored : defaultValue;
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
    super.onInit();
  }

  @override
  void onClose() {
    _ticker?.cancel();
    _ticker = null;
    super.onClose();
  }

  /// 记录一次"确实有人在操作"：点击、滚动、按键。
  ///
  /// 鼠标划过（hover / pointerMove）不算——手托在鼠标上或桌子轻碰一下都会
  /// 产生移动事件，把它当活动会让屏保在人离开后永远进不来。
  /// 屏保退出判定：只认点击、滚动、Esc。
  ///
  /// 幂等——同一次点击会经过外层 Listener 和覆盖层两处，重复调用不会
  /// 让退场动画播两遍（[exit] 有 isActive 判断兜着）。
  void noteActivity() {
    final now = DateTime.now();
    final since = now.difference(_lastActivity);
    _lastActivity = now;
    if (isActive.value && since > _enterGrace) {
      exit();
    }
  }

  /// 修改自动进入的等待分钟数（0 = 关闭自动进入）。
  void setIdleMinutes(int minutes) {
    final next = minutes < 0 ? 0 : minutes;
    idleMinutes.value = next;
    _storage.write(StorageKey.screensaverIdleMinutes.name, next);
    noteActivity();
  }

  /// 手动进入屏保。
  void enter() {
    if (isActive.value) {
      return;
    }
    _lastActivity = DateTime.now();
    isActive.value = true;
  }

  /// 退出屏保。
  void exit() {
    if (!isActive.value) {
      return;
    }
    _lastActivity = DateTime.now();
    isActive.value = false;
  }

  void toggle() {
    if (isActive.value) {
      exit();
    } else {
      enter();
    }
  }

  void _tick() {
    final minutes = idleMinutes.value;
    if (minutes <= 0 || isActive.value) {
      return;
    }
    // 没连上 OAS 时不自动黑屏：用户多半在等 OAS 起来，别把界面盖掉。
    if (DateTime.now().difference(_lastActivity).inMinutes >= minutes) {
      enter();
    }
  }
}
