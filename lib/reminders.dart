import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'holidays.dart';
import 'models.dart';
import 'settings.dart';
import 'store.dart';

/// Lembretes: 30 e 15 minutos antes de cada evento com hora, e às 9h30 e
/// 21h30 dos dias com tarefas.
///
/// São agendados no sistema (Android / Windows), por isso aparecem mesmo
/// com a app fechada. Sempre que os dados mudam, refaz-se a lista para os
/// próximos [_horizon] dias.
class Reminders {
  Reminders(this.store);

  final Store store;
  final _plugin = FlutterLocalNotificationsPlugin();
  Timer? _debounce;
  var _exact = false;

  /// Avisos antes de cada evento (nas Definições; por omissão 30 e 15 min).
  static List<Duration> get _leads => AppSettings.instance.eventReminders
      ? [for (final m in AppSettings.instance.leads) Duration(minutes: m)]
      : const [];

  /// Horas dos avisos das tarefas do dia (por omissão 9h30 e 21h30).
  static List<(int, int)> get _taskTimes => AppSettings.instance.taskReminders
      ? AppSettings.instance.taskTimes
      : const [];
  static const _horizon = 30; // dias
  static const _max = 300; // o Android aceita até 500 alarmes por app

  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isWindows);

  Future<void> init() async {
    if (!supported) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          windows: WindowsInitializationSettings(
            appName: 'WolfCal',
            appUserModelId: 'WolfCal.WolfCal',
            guid: '5f3b8d4e-2c1a-4e7b-9a6d-0c8e1f2b3a47',
          ),
        ),
      );
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        await android.requestNotificationsPermission();
        _exact = await android.canScheduleExactNotifications() ?? false;
      }
      store.addListener(_soon);
      AppSettings.instance.addListener(_soon);
      _soon();
    } catch (e) {
      debugPrint('Notificações indisponíveis: $e');
    }
  }

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _reschedule);
  }

  /// Lembretes a agendar: 30 e 15 minutos antes de cada evento com hora,
  /// e às 9h30 e 21h30 dos dias com tarefas por fazer.
  @visibleForTesting
  List<({DateTime at, String title, String body, String channel})> plan(
    DateTime now,
  ) {
    final today = dateOnly(now);
    final out = <({DateTime at, String title, String body, String channel})>[];
    String hm(DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
    for (var i = 0; i < _horizon; i++) {
      final day = DateTime(today.year, today.month, today.day + i);
      for (final e in store.eventsOn(day)) {
        if (e.allDay || e.isHoliday || !e.startsOn(day)) continue;
        final start = DateTime(
          day.year,
          day.month,
          day.day,
          e.start.hour,
          e.start.minute,
        );
        for (final lead in _leads) {
          final at = start.subtract(lead);
          if (at.isAfter(now)) {
            out.add((
              at: at,
              title: e.title,
              body:
                  'Começa daqui a ${fmtLead(lead.inMinutes)}, às ${hm(start)}',
              channel: 'events',
            ));
          }
        }
      }
      // Tarefas do dia: um resumo de manhã e outro à noite.
      final tasks = store.tasksOn(day);
      if (tasks.isNotEmpty) {
        final names = tasks.map((t) => t.title).join(', ');
        final title = tasks.length == 1
            ? 'Tarefa para hoje'
            : '${tasks.length} tarefas para hoje';
        for (final (h, m) in _taskTimes) {
          final at = DateTime(day.year, day.month, day.day, h, m);
          if (at.isAfter(now)) {
            out.add((at: at, title: title, body: names, channel: 'tasks'));
          }
        }
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  bool _busy = false;
  bool _again = false;

  /// Uma marcação de cada vez: duas ao mesmo tempo misturavam avisos
  /// antigos com os novos.
  Future<void> _reschedule() async {
    _again = true;
    if (_busy) return;
    _busy = true;
    while (_again) {
      _again = false;
      await _scheduleAll();
    }
    _busy = false;
  }

  Future<void> _scheduleAll() async {
    try {
      await _plugin.cancelAll();
      var id = 0;
      for (final r in plan(DateTime.now()).take(_max)) {
        final tasks = r.channel == 'tasks';
        await _plugin.zonedSchedule(
          id: id++,
          title: r.title,
          body: r.body,
          scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              tasks ? 'tarefas' : 'lembretes',
              tasks ? 'Tarefas do dia' : 'Lembretes de eventos',
              channelDescription: tasks
                  ? 'Resumo das tarefas desse dia'
                  : 'Antes de cada evento',
              importance: Importance.high,
              priority: Priority.high,
            ),
            windows: const WindowsNotificationDetails(),
          ),
          androidScheduleMode: _exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Falha ao agendar lembretes: $e');
    }
  }
}
