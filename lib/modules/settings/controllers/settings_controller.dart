import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/config/global.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/service/oas_restart/oas_restart.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/utils/check_version.dart';
import 'package:oasx/utils/platform_utils.dart';
import 'package:oasx/utils/app_toast.dart';
import 'package:oasx/service/app_storage/app_storage.dart';

class SettingsController extends GetxController {
  final storage = appStorage();

  late String temporaryDirectory;
  final autoLoginAfterDeploy = false.obs;
  final autoDeploy = false.obs;

  /// 正在执行「重启 OAS」时为 true，界面据此禁用按钮、显示转圈。
  final isRestartingServer = false.obs;
  bool _loginConfigChanged = false;

  final address = ''.obs;
  final updateProxyUrl = ''.obs;
  final username = ''.obs;
  final password = ''.obs;

  /// 首页「任务日期分布」的起始星期：today / monday / sunday。
  final dashboardWeekOrder = 'today'.obs;

  @override
  void onInit() {
    autoLoginAfterDeploy.value =
        storage.read(StorageKey.autoLoginAfterDeploy.name) ?? false;
    autoDeploy.value = (storage.read(StorageKey.autoDeploy.name) ?? false) &&
        PlatformUtils.isDesktop;
    address.value = storage.read(StorageKey.address.name) ?? '';
    updateProxyUrl.value = storage.read(StorageKey.updateProxyUrl.name) ?? '';
    username.value = storage.read(StorageKey.username.name) ?? '';
    password.value = storage.read(StorageKey.password.name) ?? '';
    dashboardWeekOrder.value =
        storage.read(StorageKey.dashboardWeekOrder.name) ?? 'today';

    initTemporaryDirectory();
    getCurrentVersion().then((value) {
      GlobalVar.version = value;
    });
    _syncApiAddress();
    super.onInit();
  }

  void initTemporaryDirectory() {
    final cachedDirectory = storage.read(StorageKey.temporaryDirectory.name);
    if (cachedDirectory is String && cachedDirectory.isNotEmpty) {
      temporaryDirectory = cachedDirectory;
      return;
    }

    temporaryDirectory = kIsWeb ? 'web_cache' : Directory.systemTemp.path;
    storage.write(StorageKey.temporaryDirectory.name, temporaryDirectory);
  }

  void updateAutoLoginAfterDeploy(bool nv) {
    autoLoginAfterDeploy.value = nv;
    storage.write(StorageKey.autoLoginAfterDeploy.name, nv);
  }

  void updateAutoDeploy(bool nv) {
    autoDeploy.value = nv;
    storage.write(StorageKey.autoDeploy.name, nv);
  }

  /// 更新「任务日期分布」的起始星期。
  void updateDashboardWeekOrder(String value) {
    dashboardWeekOrder.value = value;
    storage.write(StorageKey.dashboardWeekOrder.name, value);
  }

  void updateAddress(String value) {
    final next = value.trim();
    if (address.value == next) {
      return;
    }
    address.value = next;
    storage.write(StorageKey.address.name, address.value);
    _syncApiAddress();
    _loginConfigChanged = true;
  }

  void updateUpdateProxyUrl(String value) {
    final next = value.trim();
    if (updateProxyUrl.value == next) {
      return;
    }
    updateProxyUrl.value = next;
    storage.write(StorageKey.updateProxyUrl.name, next);
  }

  void updateUsername(String value) {
    final next = value.trim();
    if (username.value == next) {
      return;
    }
    username.value = next;
    storage.write(StorageKey.username.name, username.value);
    _loginConfigChanged = true;
  }

  void updatePassword(String value) {
    if (password.value == value) {
      return;
    }
    password.value = value;
    storage.write(StorageKey.password.name, password.value);
    _loginConfigChanged = true;
  }

  bool consumeLoginConfigChanged() {
    final changed = _loginConfigChanged;
    _loginConfigChanged = false;
    return changed;
  }

  void _syncApiAddress() {
    if (address.value.isEmpty) {
      if (PlatformUtils.isWeb) {
        ApiClient().clearAddress();
        return;
      }
      ApiClient().resetAddress();
      return;
    }
    final normalized = address.value.startsWith('http://') ||
            address.value.startsWith('https://')
        ? address.value
        : 'http://${address.value}';
    ApiClient().setAddress(normalized);
  }

  Future<bool> killServer({
    bool showTip = true,
    bool resetDashboardToDisconnected = true,
  }) async {
    final success = await ApiClient().killServer();
    if (success) {
      if (resetDashboardToDisconnected) {
        unawaited(_resetDashboardAfterKillServer());
      }
    } else if (showTip) {
      showToast(I18n.killServerFailure.tr, I18n.killServerFailureMsg.tr);
    }
    return success;
  }

  /// 「重启 OAS」：结束服务 + 重新拉起，不跑部署/更新。
  ///
  /// 复用 [killServer] 的收尾逻辑（把首页标记成未连接），拉起后再调
  /// [HomeDashboardController.refreshAfterExternalConnected] 把配置列表接回来。
  /// 浏览器里没有本地进程，返回 supported=false 的结果由界面提示。
  Future<OasRestartResult> restartServer({bool showTip = true}) async {
    if (isRestartingServer.value) {
      return const OasRestartResult(
        supported: true,
        success: false,
        connected: false,
        message: '正在重启中，请稍候',
      );
    }

    final rootPath =
        (storage.read(StorageKey.rootPathServer.name) as String?)?.trim() ?? '';
    isRestartingServer.value = true;
    try {
      const runner = OasRestartRunner();
      if (!runner.isSupported) {
        if (showTip) {
          showToast('无法重启', OasRestartResult.unsupported().message);
        }
        return OasRestartResult.unsupported();
      }

      final result = await runner.restart(
        rootPath: rootPath,
        killServer: () => ApiClient().killServer(),
        probeAddress: () => ApiClient().testAddress(),
      );

      // 探测已经连通说明服务回来了，把首页状态接回来（失败不影响重启结论）。
      if (result.connected) {
        unawaited(_reconnectDashboardAfterRestart());
      }

      if (showTip) {
        if (result.success) {
          showToast('重启 OAS', result.message);
        } else {
          showToast('重启失败', result.message);
        }
      }
      return result;
    } finally {
      isRestartingServer.value = false;
    }
  }

  /// 重启完成后重新拉取脚本列表，让首页回到"已连接"。
  Future<void> _reconnectDashboardAfterRestart() async {
    if (!Get.isRegistered<HomeDashboardController>()) {
      return;
    }
    try {
      await Get.find<HomeDashboardController>()
          .refreshAfterExternalConnected()
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      // 连上之后的刷新失败不该让重启判定变成失败。
    }
  }

  Future<void> _resetDashboardAfterKillServer() async {
    if (Get.isRegistered<HomeDashboardController>()) {
      Get.find<HomeDashboardController>().markConnectionFailedFromKillServer();
    }
    if (Get.isRegistered<ScriptService>()) {
      try {
        await Get.find<ScriptService>()
            .resetDashboardState()
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  }
}
