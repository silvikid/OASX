import 'package:oasx/modules/home/models/dashboard_task_helpers.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/models/taskitem_model.dart';

/// 屏保上的一行任务。
class ScreensaverTaskRow {
  const ScreensaverTaskRow({
    required this.name,
    required this.timeText,
    required this.type,
    this.scriptName = '',
  });

  /// 任务显示名。
  final String name;

  /// 时间列文本：运行中任务显示"运行中"，其余是 `HH:mm`。
  final String timeText;

  /// 运行中 / 待执行 / 排队，决定状态色点。
  final DashboardTaskType type;

  /// 所属配置，多配置时用来区分同名任务。
  final String scriptName;

  bool get isRunning => type == DashboardTaskType.running;
}

/// 屏保要展示的一屏快照。
class ScreensaverSnapshot {
  const ScreensaverSnapshot({
    required this.running,
    required this.upcoming,
    required this.runningScripts,
    required this.totalScripts,
    required this.offline,
  });

  /// 当前正在执行的任务；几个配置同时在跑时按配置名排序取全部。
  final List<ScreensaverTaskRow> running;

  /// 接下来要执行的任务，按时间升序。
  final List<ScreensaverTaskRow> upcoming;

  /// 处于运行状态的配置名。
  final List<String> runningScripts;

  /// 全部配置数。
  final int totalScripts;

  /// 连不上 OAS（或还没连接）时，屏保只显示时钟，不显示任务。
  final bool offline;

  static const ScreensaverSnapshot empty = ScreensaverSnapshot(
    running: <ScreensaverTaskRow>[],
    upcoming: <ScreensaverTaskRow>[],
    runningScripts: <String>[],
    totalScripts: 0,
    offline: true,
  );
}

/// 从当前**正在运行**的配置里拼出屏保快照。
///
/// 未启动的配置整条跳过：屏保是"挂着看"用的，列一堆没在跑、时间还是
/// 00:00 的配置只是噪声。一个都没启动时 [running] 与 [upcoming] 都为空，
/// 界面显示"当前没有运行中的配置"。
///
/// [maxUpcoming] 控制"接下来几个"；运行中的任务不受这个上限限制。
ScreensaverSnapshot buildScreensaverSnapshot({
  required Map<String, ScriptModel> models,
  required List<String> scriptOrder,
  required bool offline,
  int maxUpcoming = 5,
}) {
  if (offline) {
    return ScreensaverSnapshot.empty;
  }

  final running = <ScreensaverTaskRow>[];
  final upcoming = <ScreensaverTaskRow>[];
  final runningScripts = <String>[];
  final timed = <({ScreensaverTaskRow row, DateTime time})>[];

  for (final name in scriptOrder) {
    final model = models[name];
    if (model == null) {
      continue;
    }
    // 只关心在跑的配置。
    if (model.state.value != ScriptState.running) {
      continue;
    }
    runningScripts.add(name);

    final runningTask = model.runningTask.value;
    final runningName = runningTask.taskName.value.trim();
    if (runningName.isNotEmpty) {
      running.add(
        ScreensaverTaskRow(
          name: runningName,
          timeText: '运行中',
          type: DashboardTaskType.running,
          scriptName: name,
        ),
      );
    }

    void addTimed(TaskItemModel task, DashboardTaskType type) {
      final taskName = task.taskName.value.trim();
      if (taskName.isEmpty) {
        return;
      }
      final time = parseDashboardTaskTime(task.nextRun.value);
      final row = ScreensaverTaskRow(
        name: taskName,
        timeText: time == null ? '--:--' : formatHhMm(time),
        type: type,
        scriptName: name,
      );
      if (time == null) {
        upcoming.insert(0, row);
        return;
      }
      timed.add((row: row, time: time));
    }

    for (final task in model.pendingTaskList) {
      addTimed(task, DashboardTaskType.pending);
    }
    for (final task in model.waitingTaskList) {
      addTimed(task, DashboardTaskType.waiting);
    }
  }

  timed.sort((a, b) => a.time.compareTo(b.time));
  final merged = <ScreensaverTaskRow>[
    ...upcoming,
    ...timed.map((entry) => entry.row),
  ];

  return ScreensaverSnapshot(
    running: running,
    upcoming: merged.take(maxUpcoming).toList(growable: false),
    runningScripts: runningScripts,
    totalScripts: scriptOrder.length,
    offline: false,
  );
}
