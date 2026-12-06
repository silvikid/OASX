import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:oasx/modules/home/tool_view.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/modules/settings/oas_card_extra.dart';
import 'package:oasx/modules/settings/widgets/setting_card.dart';
import 'package:oasx/modules/settings/widgets/setting_item.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/utils/platform_utils.dart';

class OasSettingsCard extends StatelessWidget {
  const OasSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingCard(
      title: 'OAS${I18n.setting.tr}',
      items: [
        SettingItem(
          left: Text(I18n.notifyTest.tr),
          right: const Icon(Icons.input_rounded),
          onTap: notifyTest,
        ),
        SettingItem(
          left: Text(I18n.autoRunScript.tr),
          right: const AutoScriptButton(),
        ),
        if (PlatformUtils.isDesktop)
          SettingItem(
            left: Text(I18n.setupDeploy.tr),
            right: const Icon(Icons.input_rounded),
            onTap: openDeploySetting,
          ),
        if (PlatformUtils.isDesktop)
          SettingItem(
            left: Text(I18n.autoDeploy.tr),
            right: const DeploySwitcher(),
          ),
        if (PlatformUtils.isDesktop)
          SettingItem(
            left: Text(I18n.autoLoginAfterDeploy.tr),
            right: const LoginAfterDeploySwitcher(),
          ),
        SettingItem(
          left: Text(I18n.updater.tr),
          right: const Icon(Icons.input_rounded),
          onTap: updater,
        ),
        SettingItem(
          left: Text(I18n.killOasServer.tr),
          right: const Icon(Icons.input_rounded),
          onTap: killServer,
        ),
        const SettingItem(
          left: Row(
            children: [
              Text('重启OAS服务'),
              SizedBox(width: 5),
              Tooltip(
                message: '结束当前 OAS 进程后重新拉起，不执行部署和更新',
                child: Icon(Icons.help_outline, size: 16),
              ),
            ],
          ),
          right: RestartOasSettingButton(),
        ),
        const SettingItem(
          left: Row(
            children: [
              Text('屏保自动进入'),
              SizedBox(width: 5),
              Tooltip(
                message: '无操作若干分钟后自动进入屏保（大时钟 + 任务状态）；关掉则不自动进入',
                child: Icon(Icons.help_outline, size: 16),
              ),
            ],
          ),
          right: ScreensaverIdleSelector(),
        ),
        const SettingItem(
          left: Row(
            children: [
              Text('配置文件'),
              SizedBox(width: 5),
              Tooltip(
                message:
                    '选择读写哪个配置文件。两个 OASX 副本用不同的文件，'
                    'OAS 根路径就不会互相覆盖。切换后需重启生效。',
                child: Icon(Icons.help_outline, size: 16),
              ),
            ],
          ),
          right: StorageProfileSelector(),
        ),
        const SettingItem(
          left: Text('首页日期分布起始'),
          right: DashboardWeekOrderSelector(),
        ),
      ],
    );
  }
}

/// 选择首页「任务日期分布」从星期几开始排。
class DashboardWeekOrderSelector extends StatelessWidget {
  const DashboardWeekOrderSelector({super.key});

  static const _options = <String, String>{
    'today': '今天在最前',
    'monday': '周一在最前',
    'sunday': '周日在最前',
  };

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsController>();
    return Obx(() {
      final value = controller.dashboardWeekOrder.value;
      return DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _options.containsKey(value) ? value : 'today',
          isDense: true,
          borderRadius: BorderRadius.circular(9),
          items: [
            for (final entry in _options.entries)
              DropdownMenuItem<String>(
                value: entry.key,
                child: Text(entry.value, style: const TextStyle(fontSize: 13)),
              ),
          ],
          onChanged: (next) {
            if (next != null) {
              controller.updateDashboardWeekOrder(next);
            }
          },
        ),
      );
    });
  }
}

void notifyTest() {
  final navigatorContext = Get.context ?? Get.key.currentContext;
  if (navigatorContext == null) {
    return;
  }
  showDialog<void>(
    context: navigatorContext,
    builder: (dialogContext) {
      return AlertDialog(
        clipBehavior: Clip.antiAlias,
        title: Text(I18n.notifyTest.tr),
        content: const NotifyTest(),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(I18n.cancel.tr),
          ),
        ],
      );
    },
  );
}

void openDeploySetting() {
  Get.toNamed('/server');
}

class DeploySwitcher extends StatelessWidget {
  const DeploySwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final settingsController = Get.find<SettingsController>();
    return Obx(
      () => Switch(
        value: settingsController.autoDeploy.value,
        onChanged: (nv) => settingsController.updateAutoDeploy(nv),
      ),
    );
  }
}

class LoginAfterDeploySwitcher extends StatelessWidget {
  const LoginAfterDeploySwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsController>();
    return Obx(
      () => Switch(
        value: controller.autoLoginAfterDeploy.value,
        onChanged: (nv) => controller.updateAutoLoginAfterDeploy(nv),
      ),
    );
  }
}
