import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:styled_widget/styled_widget.dart';

import 'package:oasx/modules/home/updater_view.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/service/app_storage/app_storage.dart';
import 'package:oasx/service/screensaver_service.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/utils/app_toast.dart';

class AutoScriptButton extends StatelessWidget {
  const AutoScriptButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () {
        Get.defaultDialog(
          title: I18n.autoRunScriptList.tr,
          content: const SingleChildScrollView(
            child: AutoScriptDialogContent(),
          ).constrained(maxHeight: 250).card(),
        );
      },
      icon: const Icon(Icons.settings_rounded),
    );
  }
}

void updater() {
  final screenWidth = Get.width;
  final screenHeight = Get.height;
  final proportionalWidth = screenWidth * 0.8;
  final proportionalHeight = screenHeight * 0.7;
  const contentIdealMaxWidth = 700.0;
  final finalMaxWidth = min(contentIdealMaxWidth, proportionalWidth);
  final finalMaxHeight = proportionalHeight;

  Get.defaultDialog(
    title: I18n.updater.tr,
    content: const UpdaterView()
        .constrained(maxWidth: finalMaxWidth, maxHeight: finalMaxHeight),
  );
}

void killServer() {
  final settingsController = Get.find<SettingsController>();
  final isKilling = false.obs;

  Get.dialog(
    Obx(() {
      final killing = isKilling.value;
      return AlertDialog(
        clipBehavior: Clip.antiAlias,
        title: Text(I18n.areYouSureKill.tr),
        actions: [
          TextButton(
            onPressed: killing
                ? null
                : () {
                    if (Get.isDialogOpen ?? false) {
                      Get.back();
                    }
                  },
            child: Text(I18n.cancel.tr),
          ),
          FilledButton(
            onPressed: killing
                ? null
                : () async {
                    isKilling.value = true;
                    var closedByTimeout = false;
                    final autoCloseTimer =
                        Timer(const Duration(seconds: 5), () {
                      closedByTimeout = true;
                      if (Get.isDialogOpen ?? false) {
                        Get.back();
                      }
                    });
                    try {
                      final success = await settingsController.killServer();
                      if (success) {
                        if (!closedByTimeout && (Get.isDialogOpen ?? false)) {
                          Get.back();
                        }
                        return;
                      }
                      if (!closedByTimeout) {
                        isKilling.value = false;
                      }
                    } finally {
                      autoCloseTimer.cancel();
                    }
                  },
            child: killing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(I18n.confirm.tr),
          ),
        ],
      );
    }),
    barrierDismissible: false,
  );
}

/// 设置页的「重启 OAS」按钮：走和顶栏同一个 [SettingsController.restartServer]。
class RestartOasSettingButton extends StatelessWidget {
  const RestartOasSettingButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsController>();
    return Obx(() {
      final busy = controller.isRestartingServer.value;
      return OutlinedButton.icon(
        onPressed: busy ? null : _confirmAndRestart,
        icon: busy
            ? const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.restart_alt_rounded, size: 15),
        label: Text(busy ? '重启中…' : '重启'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
      );
    });
  }

  Future<void> _confirmAndRestart() async {
    final context = Get.context ?? Get.key.currentContext;
    if (context == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        clipBehavior: Clip.antiAlias,
        title: const Text('重启 OAS 服务？'),
        content: const Text(
          '会结束当前的 OAS 进程再重新拉起，运行中的脚本任务会被中断。'
          '不执行部署和更新，通常十几秒到一分钟。',
          style: TextStyle(fontSize: 13, height: 1.55),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('重启'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await Get.find<SettingsController>().restartServer();
    }
  }
}

/// 屏保自动进入的等待分钟数；0 = 不自动进入。
class ScreensaverIdleSelector extends StatelessWidget {
  const ScreensaverIdleSelector({super.key});

  /// 10 分钟是默认值，和 [ScreensaverService.defaultValue] 保持一致。
  static const Map<int, String> _options = <int, String>{
    0: '关闭',
    1: '1 分钟',
    3: '3 分钟',
    5: '5 分钟',
    10: '10 分钟（默认）',
    15: '15 分钟',
    30: '30 分钟',
  };

  @override
  Widget build(BuildContext context) {
    final service = Get.find<ScreensaverService>();
    return Obx(() {
      final value = service.idleMinutes.value;
      return DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _options.containsKey(value) ? value : ScreensaverService.defaultValue,
          isDense: true,
          borderRadius: BorderRadius.circular(9),
          items: [
            for (final entry in _options.entries)
              DropdownMenuItem<int>(
                value: entry.key,
                child: Text(entry.value, style: const TextStyle(fontSize: 13)),
              ),
          ],
          onChanged: (next) {
            if (next != null) {
              service.setIdleMinutes(next);
            }
          },
        ),
      );
    });
  }
}

/// 配置文件选择：`.ge`（默认，自己用）或 `.gs`（原版用）。
///
/// 两个 OASX 各读一份，OAS 根路径就不会互相覆盖。切换后重启生效。
class StorageProfileSelector extends StatelessWidget {
  const StorageProfileSelector({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: currentStorageFilePath(),
      builder: (context, snapshot) {
        final activePath = snapshot.data ?? '';
        final activeName = activePath.isEmpty
            ? currentStorageProfile.fileName
            : activePath.split(RegExp(r'[\\/]')).last;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonHideUnderline(
              child: DropdownButton<StorageProfile>(
                value: currentStorageProfile,
                isDense: true,
                borderRadius: BorderRadius.circular(9),
                items: [
                  for (final profile in StorageProfile.values)
                    DropdownMenuItem<StorageProfile>(
                      value: profile,
                      child: Text(
                        profile.label,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                ],
                onChanged: (next) => _onChanged(context, next),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '当前：$activeName（改完需重启）',
              style: const TextStyle(fontSize: 11),
            ),
          ],
        );
      },
    );
  }

  Future<void> _onChanged(BuildContext context, StorageProfile? next) async {
    if (next == null || next == currentStorageProfile) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        clipBehavior: Clip.antiAlias,
        title: const Text('切换配置文件？'),
        content: Text(
          '改用 ${next.label}。\n\n'
          '两个文件各自保留，不会删除或覆盖。需要重启 OASX 才生效，'
          '重启后 OAS 根路径会跟着变成那份配置里的值。',
          style: const TextStyle(fontSize: 13, height: 1.55),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('切换'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    final ok = await writeStorageProfile(next);
    if (!context.mounted) {
      return;
    }
    showToast(
      ok ? '已切换' : '切换失败',
      ok ? '${next.label}，重启 OASX 后生效' : '写配置失败，检查文档目录权限',
    );
  }
}

class AutoScriptDialogContent extends StatelessWidget {
  const AutoScriptDialogContent({super.key});

  @override
  Widget build(BuildContext context) {
    final scriptService = Get.find<ScriptService>();
    final scriptList = scriptService.scriptModelMap.keys.toList()..sort();
    return scriptList
        .map((item) {
          return Obx(() {
            return <Widget>[
              Expanded(
                child: Text(item, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Checkbox(
                value: scriptService.autoScriptList.contains(item),
                onChanged: (nv) => scriptService.updateAutoScript(item, nv),
              ),
            ]
                .toRow(mainAxisAlignment: MainAxisAlignment.spaceBetween)
                .paddingSymmetric(vertical: 4, horizontal: 8);
          });
        })
        .toList()
        .toColumn(mainAxisSize: MainAxisSize.min);
  }
}
