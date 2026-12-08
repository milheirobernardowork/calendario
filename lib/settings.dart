// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Definições da app, guardadas neste dispositivo.
class AppSettings extends ChangeNotifier {
  AppSettings(this._prefs) {
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _theme = ThemeMode.values.byName(j['theme'] as String? ?? 'system');
      _defaultColor = (j['color'] as num?)?.toInt() ?? _defaultColor;
      // Até à versão 2 a predefinida era "Eventos meus"; passou a "Outros".
      if (j['v'] == null && _defaultColor == 7) _defaultColor = 8;
      _eventReminders = j['eventReminders'] as bool? ?? true;
      _leads = [
        for (final m in (j['leads'] as List? ?? _defaultLeads))
          (m as num).toInt(),
      ];
      _taskReminders = j['taskReminders'] as bool? ?? true;
      _taskTimes = [
        for (final t in (j['taskTimes'] as List? ?? const []))
          ((t as List)[0] as int, t[1] as int),
      ];
      if (j['taskTimes'] == null) _taskTimes = [..._defaultTaskTimes];
      _startTab = (j['startTab'] as num?)?.toInt() ?? 0;
      _eventText = (j['eventText'] as num?)?.toDouble() ?? 1;
    } catch (e) {
      debugPrint('Definições inválidas: $e');
    }
  }

  /// Sem gravar (testes, e antes de a app arrancar).
  AppSettings.defaults() : _prefs = null;

  static AppSettings instance = AppSettings.defaults();

  static const _key = 'settings';
  static const _defaultLeads = [30, 15];
  static const _defaultTaskTimes = [(9, 30), (21, 30)];

  /// Minutos antes de um evento que se podem escolher.
  static const leadChoices = [5, 10, 15, 30, 60, 120, 1440];

  final SharedPreferences? _prefs;

  ThemeMode _theme = ThemeMode.system;
  int _defaultColor = 8;
  bool _eventReminders = true;
  List<int> _leads = [..._defaultLeads];
  bool _taskReminders = true;
  List<(int, int)> _taskTimes = [..._defaultTaskTimes];
  int _startTab = 0;
  double _eventText = 1;

  /// Claro, escuro ou como o sistema.
  ThemeMode get theme => _theme;
  set theme(ThemeMode v) => _set(() => _theme = v);

  /// Cor (categoria) de um evento novo.
  int get defaultColor => _defaultColor;
  set defaultColor(int v) => _set(() => _defaultColor = v);

  bool get eventReminders => _eventReminders;
  set eventReminders(bool v) => _set(() => _eventReminders = v);

  /// Minutos antes de cada evento em que se avisa (do maior para o menor).
  List<int> get leads => _leads;
  set leads(List<int> v) =>
      _set(() => _leads = [...v]..sort((a, b) => b.compareTo(a)));

  bool get taskReminders => _taskReminders;
  set taskReminders(bool v) => _set(() => _taskReminders = v);

  /// Horas (hora, minuto) do resumo das tarefas do dia.
  List<(int, int)> get taskTimes => _taskTimes;
  set taskTimes(List<(int, int)> v) => _set(
    () =>
        _taskTimes = [...v]
          ..sort((a, b) => (a.$1 * 60 + a.$2).compareTo(b.$1 * 60 + b.$2)),
  );

  /// Separador que abre ao iniciar a app.
  int get startTab => _startTab;
  set startTab(int v) => _set(() => _startTab = v);

  /// Tamanho da letra dos eventos no calendário (1 = normal).
  double get eventText => _eventText;
  set eventText(double v) => _set(() => _eventText = v);

  void _set(VoidCallback change) {
    change();
    notifyListeners();
    _prefs?.setString(
      _key,
      jsonEncode({
        'v': 2,
        'theme': _theme.name,
        'color': _defaultColor,
        'eventReminders': _eventReminders,
        'leads': _leads,
        'taskReminders': _taskReminders,
        'taskTimes': [
          for (final (h, m) in _taskTimes) [h, m],
        ],
        'startTab': _startTab,
        'eventText': _eventText,
      }),
    );
  }
}

/// "30 min", "1 h", "2 h", "1 dia".
String fmtLead(int minutes) {
  if (minutes >= 1440 && minutes % 1440 == 0) {
    final d = minutes ~/ 1440;
    return d == 1 ? '1 dia' : '$d dias';
  }
  if (minutes >= 60 && minutes % 60 == 0) return '${minutes ~/ 60} h';
  return '$minutes min';
}

String fmtHm((int, int) t) =>
    '${t.$1.toString().padLeft(2, '0')}:${t.$2.toString().padLeft(2, '0')}';
