import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:oasx/config/app_colors.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/service/oas_restart/oas_restart.dart';

/// 顶栏的「重启 OAS」按钮：结束服务并重新拉起 OAS 进程。
///
/// 放在配置标签右侧，和「全部配置 / 新增 / 删除」同一排。点一次就走完整
/// 重启流程，过程中按钮转圈且不可重复点击——重复点会并发拉起几个 server.py，
/// 端口打架，比不点更糟。
class RestartOasButton extends StatelessWidget {
  const RestartOasButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<SettingsController>()
        ? Get.find<SettingsController>()
        : null;
    if (controller == null) {
      return const SizedBox.shrink();
    }
    return Obx(() {
      final busy = controller.isRestartingServer.value;
      final enabled = !busy;
      return Tooltip(
        message: busy ? '正在重启 OAS…' : '重启 OAS（结束服务后重新拉起进程）',
        waitDuration: const Duration(milliseconds: 350),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: enabled ? _handleTap : null,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Container(
              decoration: BoxDecoration(
                color: busy ? AppColors.tealDim : AppColors.surface3,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: busy
                      ? AppColors.teal.withValues(alpha: 0.55)
                      : AppColors.border,
                ),
              ),
              child: Center(
                child: busy
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.teal,
                        ),
                      )
                    : Icon(
                        Icons.restart_alt_rounded,
                        size: 17,
                        color: AppColors.text2,
                      ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Future<void> _handleTap() async {
    Tooltip.dismissAllToolTips();
    final controller = Get.find<SettingsController>();
    if (!await _confirmRestart()) {
      return;
    }
    // restartServer 自己负责 toast 与状态复位，这里不重复处理。
    await controller.restartServer();
  }

  /// 重启会打断正在跑的任务，先把这件事说清楚再动手。
  Future<bool> _confirmRestart() async {
    final context = Get.context ?? Get.key.currentContext;
    if (context == null) {
      return false;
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
    return confirmed ?? false;
  }
}

/// 重启结果的详情面板（逐条步骤），按钮流程失败时才有内容。
Future<void> showRestartOasResultDialog(
  BuildContext context,
  OasRestartResult result,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      clipBehavior: Clip.antiAlias,
      title: Text(result.success ? '重启 OAS' : '重启失败'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(result.message, style: const TextStyle(fontSize: 13)),
            if (result.steps.isNotEmpty) ...[
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final step in result.steps)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            '· $step',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.45,
                              color: AppColors.text3,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
