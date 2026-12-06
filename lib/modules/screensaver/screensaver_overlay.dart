import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:get/get.dart';

import 'package:oasx/config/app_skin.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/models/dashboard_task_helpers.dart';
import 'package:oasx/modules/screensaver/models/screensaver_snapshot.dart';
import 'package:oasx/service/screensaver_service.dart';
import 'package:oasx/service/script_service.dart';

/// 进入屏保。真正的覆盖层由 `main.dart` 的 `_ScreensaverHost` 统一挂载——
/// 这样手动入口和"空闲自动进入"走的是同一条渲染路径。
void enterScreensaver() {
  Get.find<ScreensaverService>().enter();
}

/// 一套屏保配色，由当前皮肤推导出来。
///
/// 屏保不走 `Theme.of`：它是覆盖在应用最上层的一层，需要一套能在各种皮肤下
/// 都成立的高对比配色。所以这里从皮肤自己的语义槽里取色，皮肤换成吉卜力
/// 就是暖木色、换成夜航玻璃就是深蓝、换成纸墨就是米色纸感——各自保留特色，
/// 而不是所有皮肤都用同一块深蓝渐变。
class _ScreensaverPalette {
  const _ScreensaverPalette({
    required this.background,
    required this.glow,
    required this.cardFill,
    required this.cardBorder,
    required this.primaryText,
    required this.secondaryText,
    required this.faintText,
    required this.accent,
  });

  final List<Color> background;
  final Color glow;
  final Color cardFill;
  final Color cardBorder;
  final Color primaryText;
  final Color secondaryText;
  final Color faintText;
  final Color accent;

  /// 从当前皮肤与明暗档推导配色。
  ///
  /// 屏保始终用**深色档**：它的用途是夜里没人操作时挂在屏幕上，取浅色档
  /// 会变成一整片亮底，既刺眼也不像屏保。皮肤没有深色档时退回它自己那份。
  factory _ScreensaverPalette.of(AppSkin skin) {
    final tone = skin.toneFor(Brightness.dark);
    final base = skin.backdropBase ?? tone.bg;
    // 用皮肤自己的强调色当光晕，而不是固定的青蓝。
    final glowColor = tone.accent;
    return _ScreensaverPalette(
      background: <Color>[
        Color.lerp(base, Colors.black, 0.45)!,
        Color.lerp(base, Colors.black, 0.18)!,
      ],
      glow: glowColor,
      cardFill: Colors.white.withValues(alpha: skin.isGlass ? 0.06 : 0.045),
      cardBorder: Colors.white.withValues(alpha: 0.09),
      primaryText: Colors.white.withValues(alpha: 0.95),
      secondaryText: Colors.white.withValues(alpha: 0.72),
      faintText: Colors.white.withValues(alpha: 0.45),
      accent: glowColor,
    );
  }
}

/// 全屏屏保：中间一个大时钟，下方小块区域显示当前与接下来的任务。
///
/// 退出方式：**点击、滚动、按 Esc**。
///
/// 刻意不认鼠标移动——从别的屏幕把鼠标挪到这块屏上，本身就会产生大量
/// hover 事件，早先"划过即退出"的规则导致屏保一出现就消失。
class ScreensaverOverlay extends StatefulWidget {
  const ScreensaverOverlay({super.key});

  @override
  State<ScreensaverOverlay> createState() => _ScreensaverOverlayState();
}

class _ScreensaverOverlayState extends State<ScreensaverOverlay> {
  late Timer _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // 时钟对齐到整点秒，秒数才不会跳字跳得忽快忽慢。
    _clockTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final next = DateTime.now();
      if (mounted && next.second != _now.second) {
        setState(() => _now = next);
      }
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    super.dispose();
  }

  void _close() {
    Get.find<ScreensaverService>().exit();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _ScreensaverPalette.of(AppSkins.active);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _close,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.transparent,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            // 点击与滚动退出。onPointerSignal 覆盖滚轮，onPointerDown 覆盖点击。
            onPointerDown: (_) => _close(),
            onPointerSignal: (_) => _close(),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette.background,
                ),
              ),
              child: Stack(
                children: [
                  // 皮肤色光斑：换了皮肤这块跟着变，屏保才有各自的特色。
                  Positioned.fill(
                    child: _BreathingGlow(color: palette.glow),
                  ),
                  Positioned.fill(
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(40, 32, 40, 32),
                        child: _buildBody(context, palette),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, _ScreensaverPalette palette) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(flex: 2),
            _BigClock(now: _now, palette: palette),
            const SizedBox(height: 10),
            _DateLine(now: _now, palette: palette),
            const Spacer(flex: 2),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: _TaskStatusCard(compact: compact, palette: palette),
            ),
            const Spacer(flex: 1),
            _ExitHint(palette: palette),
          ],
        );
      },
    );
  }
}

/// 屏保上的大时钟：`HH:mm`，秒用小字跟在旁边。
class _BigClock extends StatelessWidget {
  const _BigClock({required this.now, required this.palette});

  final DateTime now;
  final _ScreensaverPalette palette;

  @override
  Widget build(BuildContext context) {
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    final second = now.second.toString().padLeft(2, '0');
    // 字号跟窗口高度走，1080p 全屏大约 180pt，小窗也不会把布局撑破。
    final height = MediaQuery.sizeOf(context).height;
    final size = (height * 0.20).clamp(64.0, 200.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          '$hour:$minute',
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w200,
            height: 1,
            letterSpacing: 2,
            color: palette.primaryText,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          second,
          style: TextStyle(
            fontSize: size * 0.22,
            fontWeight: FontWeight.w300,
            height: 1,
            color: palette.faintText,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

const List<String> _kWeekdays = <String>[
  '周一',
  '周二',
  '周三',
  '周四',
  '周五',
  '周六',
  '周日',
];

/// 时钟下面的日期行：`2026年12月6日 周日`。
class _DateLine extends StatelessWidget {
  const _DateLine({required this.now, required this.palette});

  final DateTime now;
  final _ScreensaverPalette palette;

  @override
  Widget build(BuildContext context) {
    final weekday = _kWeekdays[now.weekday - 1];
    return Text(
      '${now.year}年${now.month}月${now.day}日  $weekday',
      style: TextStyle(
        fontSize: 16,
        letterSpacing: 3,
        color: palette.faintText,
      ),
    );
  }
}

/// 任务区：当前在跑的任务 + 接下来几项。
class _TaskStatusCard extends StatelessWidget {
  const _TaskStatusCard({required this.compact, required this.palette});

  final bool compact;
  final _ScreensaverPalette palette;

  @override
  Widget build(BuildContext context) {
    final scriptService = Get.find<ScriptService>();
    final controller = Get.isRegistered<HomeDashboardController>()
        ? Get.find<HomeDashboardController>()
        : null;

    return Obx(() {
      // 读一遍响应式源：脚本状态、任务列表、连接状态任一变化都要重算。
      final offline = controller == null
          ? false
          : controller.isStartupConnectionFailed.value ||
                controller.isStartupChecking.value;
      final snapshot = buildScreensaverSnapshot(
        models: scriptService.scriptModelMap,
        scriptOrder: scriptService.scriptOrderList,
        offline: offline,
        maxUpcoming: compact ? 4 : 5,
      );
      return Container(
        padding: EdgeInsets.fromLTRB(
          compact ? 16 : 24,
          compact ? 14 : 18,
          compact ? 16 : 24,
          compact ? 14 : 18,
        ),
        decoration: BoxDecoration(
          color: palette.cardFill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(snapshot),
            const SizedBox(height: 12),
            if (snapshot.offline)
              _CardHint(text: '连不上 OAS 服务，任务状态暂不可用', palette: palette)
            else if (snapshot.runningScripts.isEmpty)
              _CardHint(text: '当前没有运行中的配置', palette: palette)
            else ...[
              for (final row in snapshot.running)
                _ScreensaverTaskLine(
                  row: row,
                  emphasize: true,
                  palette: palette,
                ),
              if (snapshot.running.isNotEmpty && snapshot.upcoming.isNotEmpty)
                const SizedBox(height: 8),
              for (final row in snapshot.upcoming)
                _ScreensaverTaskLine(
                  row: row,
                  emphasize: false,
                  palette: palette,
                ),
            ],
          ],
        ),
      );
    });
  }

  /// 标题行直接列**正在运行的配置名**。
  ///
  /// 原来写的是"运行中 1 / 11 个配置"，那个 1/11 的信息量很低——总数对屏保
  /// 没用，真正想知道的是"哪个配置在跑"。多个配置同时在跑就按顺序排开。
  Widget _buildHeader(ScreensaverSnapshot snapshot) {
    final runningScripts = snapshot.runningScripts;
    final idle = runningScripts.isEmpty;
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: snapshot.offline
                ? palette.faintText
                : (idle ? palette.faintText : const Color(0xFF4ADE80)),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            snapshot.offline
                ? '未连接 OAS'
                : (idle ? '已连接，当前没有运行中的配置' : runningScripts.join('、')),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: idle || snapshot.offline ? 12.5 : 14,
              fontWeight: idle || snapshot.offline
                  ? FontWeight.w500
                  : FontWeight.w600,
              color: snapshot.offline || idle
                  ? palette.secondaryText
                  : palette.primaryText,
            ),
          ),
        ),
      ],
    );
  }
}

/// 一行任务：状态色点 + 任务中文名 + 时间。
class _ScreensaverTaskLine extends StatelessWidget {
  const _ScreensaverTaskLine({
    required this.row,
    required this.emphasize,
    required this.palette,
  });

  final ScreensaverTaskRow row;
  final bool emphasize;
  final _ScreensaverPalette palette;

  @override
  Widget build(BuildContext context) {
    final color = switch (row.type) {
      DashboardTaskType.running => const Color(0xFF4ADE80),
      DashboardTaskType.pending => const Color(0xFFFBBF24),
      DashboardTaskType.waiting => palette.faintText,
    };
    return Padding(
      padding: EdgeInsets.symmetric(vertical: emphasize ? 4 : 3),
      child: Row(
        children: [
          Container(
            width: emphasize ? 7 : 5,
            height: emphasize ? 7 : 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              // 任务名走全局翻译：后端下发的是 `WantedQuests` 这类键名。
              row.name.tr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: emphasize ? 14.5 : 13,
                fontWeight: emphasize ? FontWeight.w600 : FontWeight.w400,
                color: emphasize ? palette.primaryText : palette.secondaryText,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            row.timeText,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: emphasize ? FontWeight.w600 : FontWeight.w400,
              color: emphasize ? color : palette.faintText,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardHint extends StatelessWidget {
  const _CardHint({required this.text, required this.palette});

  final String text;
  final _ScreensaverPalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: TextStyle(fontSize: 13, color: palette.faintText),
      ),
    );
  }
}

/// 底部一行提示：怎么退出。
class _ExitHint extends StatelessWidget {
  const _ExitHint({required this.palette});

  final _ScreensaverPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      '按 Esc、点击或滚动退出屏保',
      style: TextStyle(
        fontSize: 11.5,
        letterSpacing: 1.2,
        color: palette.faintText.withValues(alpha: 0.62),
      ),
    );
  }
}

/// 缓慢明暗变化的背景光斑，取当前皮肤的强调色。
class _BreathingGlow extends StatefulWidget {
  const _BreathingGlow({required this.color});

  final Color color;

  @override
  State<_BreathingGlow> createState() => _BreathingGlowState();
}

class _BreathingGlowState extends State<_BreathingGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.35, -0.55),
              radius: 1.4,
              colors: <Color>[
                widget.color.withValues(alpha: 0.10 + 0.06 * t),
                Colors.transparent,
              ],
            ),
          ),
        );
      },
    );
  }
}
