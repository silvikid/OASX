import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/config/app_colors.dart';
import 'package:oasx/config/app_skin.dart';
import 'package:oasx/config/theme.dart' show darkTheme, lightTheme, themeFor;
import 'package:oasx/modules/common/widgets/skin_backdrop.dart';
import 'package:oasx/modules/screensaver/screensaver_overlay.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/service/app_exit_service.dart';
import 'package:oasx/service/autostart_service.dart';
import 'package:oasx/service/app_update_service.dart';
import 'package:oasx/service/app_storage/app_storage.dart';
import 'package:oasx/service/locale_service.dart';
import 'package:oasx/service/screensaver_service.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/service/system_tray_service.dart';
import 'package:oasx/service/theme_service.dart';
import 'package:oasx/service/websocket_service.dart';
import 'package:oasx/service/window_service.dart';
import 'package:oasx/translation/i18n.dart';
import 'package:oasx/utils/logger.dart';
import 'package:oasx/utils/platform_utils.dart';
import 'package:oasx/routes.dart';
import 'package:responsive_builder/responsive_builder.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initService();

  runApp(
    DevicePreview(
      enabled: !kReleaseMode && PlatformUtils.isWindows,
      builder: (context) => const OASXApp(),
    ),
  );
}

class OASXApp extends StatelessWidget {
  const OASXApp({super.key});

  @override
  Widget build(BuildContext context) {
    final localeService = Get.find<LocaleService>();

    return ResponsiveApp(
      builder: (context) {
        return GetMaterialApp(
          debugShowCheckedModeBanner: false,
          scrollBehavior: GlobalBehavior(),
          translations: Messages(),
          locale: localeService.currentLocale,
          fallbackLocale: localeService.fallbackLocale,
          title: 'OASX',
          initialRoute: Routes.initial,
          getPages: Routes.routes,
          theme: lightTheme,
          darkTheme: darkTheme,
          // 界面里大量取色是 AppColors / Get.isDarkMode 这类静态值，切换时瞬间生效；
          // 而 MaterialApp 内部对 ThemeData 做 200ms 补间，两者不同步就会出现
          // 「先白后黑」的闪一下。这里在 builder 里显式给一份"最终"主题，
          // 让所有 Theme.of 的读取也立刻拿到新值，整屏一次性翻转。
          //
          // 包一层 Obx 是为了换皮肤：皮肤的色值不在 MaterialApp 的 theme 里，
          // 换皮肤只改静态取值器的来源，需要这里主动重建才能整屏刷新。
          builder: (context, child) {
            final themeService = Get.isRegistered<ThemeService>()
                ? Get.find<ThemeService>()
                : null;
            return DevicePreview.appBuilder(
              context,
              Obx(() {
                final resolved = themeFor(
                  (themeService?.isDarkMode ?? false)
                      ? Brightness.dark
                      : Brightness.light,
                );
                // 玻璃皮肤的页面底色是透明的（要让背后的光斑透上来），
                // 这里换成它真正的不透明底色，避免淡入层闪白。
                // 页面底色现在统一由 SkinBackdrop 画，Scaffold 是透明的，
                // 所以淡入层要自己取一个不透明底色。
                final background = AppColors.bg == Colors.transparent
                    ? (AppSkins.active.backdropBase ??
                          const Color(0xFF000000))
                    : AppColors.bg;
                return SkinBackdrop(
                  child: _ActivityWatcher(
                    child: _ScreensaverHost(
                      child: _ThemeFadeOverlay(
                        brightness: resolved.brightness,
                        background: background,
                        child: Theme(
                          data: resolved,
                          child: child ?? const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            );
          },
        );
      },
    );
  }
}

/// 主题切换时的柔和过渡：整屏先铺一层新主题的底色，再用 160ms 淡出，
/// 让"瞬间翻转"看起来像一次柔和的淡入。
///
/// 为什么不直接对页面做 cross-fade：新旧两帧都会用同一份新主题重建，
/// 交叉淡入淡出时看到的仍是新配色，白边反而会在两帧叠加时透出来。
class _ThemeFadeOverlay extends StatefulWidget {
  const _ThemeFadeOverlay({
    required this.brightness,
    required this.background,
    required this.child,
  });

  final Brightness brightness;
  final Color background;
  final Widget child;

  @override
  State<_ThemeFadeOverlay> createState() => _ThemeFadeOverlayState();
}

class _ThemeFadeOverlayState extends State<_ThemeFadeOverlay> {
  int _fadeToken = 0;

  @override
  void didUpdateWidget(covariant _ThemeFadeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brightness != widget.brightness) {
      _fadeToken++;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_fadeToken > 0)
          IgnorePointer(
            child: _FadeAway(
              key: ValueKey<int>(_fadeToken),
              color: widget.background,
            ),
          ),
      ],
    );
  }
}

class _FadeAway extends StatelessWidget {
  const _FadeAway({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 1, end: 0),
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      builder: (context, value, _) => ColoredBox(
        color: color.withValues(alpha: value),
      ),
    );
  }
}

/// 把整窗的输入转发给 [ScreensaverService]，用于屏保的空闲计时与自动退出。
///
/// 挂在这一层（而不是某个页面）是因为空闲判定要看全局输入：切到设置页、
/// 拖动窗口、弹窗里点按钮都算"有人在用"。桌面版额外监听按键，网页预览里
/// 键盘同样有效，两处都用同一个 [PointerScanner] 之外的轻量 Listener。
class _ActivityWatcher extends StatefulWidget {
  const _ActivityWatcher({required this.child});

  final Widget child;

  @override
  State<_ActivityWatcher> createState() => _ActivityWatcherState();
}

class _ActivityWatcherState extends State<_ActivityWatcher> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'screensaver-activity');
  ScreensaverService? _service;

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<ScreensaverService>()) {
      _service = Get.find<ScreensaverService>();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_service == null) {
      return widget.child;
    }
    // 这层结构必须恒定，不能根据 isActive 换分支。
    //
    // 之前这里包了个 Obx：屏保开着时直接返回 child，关掉时返回
    // Listener(child)。两种分支的 widget 类型不同，Flutter 会认为这是两棵
    // 不同的树，把 child 整个卸载重建——于是 _ScreensaverHost 的 State 被
    // 丢掉，退场动画还没开始播就没了。
    //
    // 现在不管开没开屏保，都是同一个 Listener 包着，State 活得下来。
    // 屏保开着时的点击由覆盖层自己的 Listener 处理，外层这个也会收到，
    // 两边都调 noteActivity，是幂等的。
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _service!.noteActivity(),
      onPointerSignal: (_) => _service!.noteActivity(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          // 只把**用户拖动**产生的滚动算作活动。
          //
          // 日志面板在任务运行时会把新日志自动滚到底部（jumpTo/animateTo），
          // 那些滚动同样会发出 ScrollNotification。以前这里不区分来源，
          // 结果任务一跑、日志一滚，屏保就莫名退出了。
          //
          // dragDetails 只有真实拖拽（拖动滚动条、触摸拖动）才非空；
          // 程序化滚动它是 null。鼠标滚轮走 onPointerSignal，不经过这里。
          if (notification is ScrollUpdateNotification &&
              notification.dragDetails != null) {
            _service!.noteActivity();
          }
          return false;
        },
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: (node, event) {
            _service!.noteActivity();
            return KeyEventResult.ignored;
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// 屏保的挂载点：`isActive` 一开就把 [ScreensaverOverlay] 盖在整个应用上面。
///
/// 放在这里而不是 `showDialog`，是因为屏保有两种进入方式（点时间、空闲自动
/// 进入）。走全局开关就只有一条渲染路径，也不会在路由栈里留一层 dialog。
///
/// 退出时不能立刻把覆盖层摘掉——那样动画还没开始就没东西可画了。所以这里
/// 自己压住"可见"状态，等反向动画播完再卸载。
class _ScreensaverHost extends StatefulWidget {
  const _ScreensaverHost({required this.child});

  final Widget child;

  @override
  State<_ScreensaverHost> createState() => _ScreensaverHostState();
}

class _ScreensaverHostState extends State<_ScreensaverHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  ScreensaverService? _service;
  Worker? _activeWorker;
  bool _visible = false;

  /// 正在往外播退场动画。退场期间覆盖层不接输入，否则拖动的最后一下会
  /// 被这层吃掉，用户会觉得点空了。
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<ScreensaverService>()) {
      return;
    }
    _service = Get.find<ScreensaverService>();
    _visible = _service!.isActive.value;
    if (_visible) {
      _controller.value = 1;
    }
    _activeWorker = ever<bool>(_service!.isActive, _handleActiveChanged);
  }

  @override
  void dispose() {
    _activeWorker?.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleActiveChanged(bool active) {
    if (!mounted) {
      return;
    }
    if (active) {
      setState(() {
        _visible = true;
        _exiting = false;
      });
      // 进场比退场快一点：落下要干脆，抽走可以慢半拍更有"收起来"的感觉。
      _controller.duration = const Duration(milliseconds: 320);
      _controller.forward(from: 0);
      return;
    }
    // 退场：像把整块屏幕往上抽走。
    setState(() => _exiting = true);
    _controller.duration = const Duration(milliseconds: 380);
    _controller.reverse().whenComplete(() {
      if (!mounted) {
        return;
      }
      setState(() {
        _visible = false;
        _exiting = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_service == null) {
      return widget.child;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_visible)
          IgnorePointer(
            ignoring: _exiting,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                // dy 用「离目标的距离」算，不是用进度算。
                //
                // 之前写成 -(value * 1.02)：进场时 value 从 0 到 1，位移反而
                // 从 0 跑到 -1.02，等于刚出现就往上滑走了，和退出一个方向。
                // 正确的是 -(1 - value)：进场从屏幕上方外部（-1.02）落到 0，
                // 退出时 value 归零，又从 0 抽回到 -1.02。
                final dy = -(1 - _controller.value) * 1.02;
                // 进场时快速淡入，免得一块硬边从顶部扫下来；退场时也靠它淡掉。
                final opacity = (_controller.value * 1.6).clamp(0.0, 1.0);
                return Opacity(
                  opacity: opacity,
                  child: FractionalTranslation(
                    translation: Offset(0, dy),
                    child: const ScreensaverOverlay(),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class GlobalBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
  };
}

Future<void> initService() async {
  // 先确定这次读哪份配置文件，再起服务。
  //
  // 这里**不再调用 GetStorage.init()**：配置文件已经由 app_storage 自己
  // 直接读写 JSON 文件（因为 get_storage 的文件名后缀写死成 .gs，没法读
  // `.ge`）。如果还留着它，它会在同一目录另建一份 GetStorage.gs，
  // 和我们的存储层各写各的，设置就会"改了不生效"。
  await resolveAppStorageContainer();

  Get.put(SettingsController(), permanent: true);
  Get.put(AppExitService(), permanent: true);
  Get.put(ScreensaverService(), permanent: true);
  if (PlatformUtils.isDesktop) {
    Get.put(SystemTrayService(), permanent: true);
  }
  Get.lazyPut<WebSocketService>(() => WebSocketService(), fenix: true);
  final windowService = Get.put(WindowService());

  await Future.wait([
    initLogger(),
    Get.putAsync(() async => LocaleService()),
    Get.putAsync(() async => ThemeService()),
    Get.putAsync(() async => AutoStartService(), permanent: true),
    Get.putAsync(() async => AppUpdateService(), permanent: true),
    windowService.ready,
    Get.putAsync(() async => ScriptService(), permanent: true),
  ]);
}
