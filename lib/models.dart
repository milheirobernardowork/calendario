import 'dart:math';

final _rng = Random.secure();

/// Gera um UUID v4.
String newId() {
  final b = List<int>.generate(16, (_) => _rng.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

const _accents = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
  'ñ': 'n',
};

/// Texto para comparar: minúsculas, sem acentos, espaços simples.
String normalizeText(String s) {
  final lower = s.toLowerCase().trim();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    b.write(_accents[ch] ?? ch);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Dias de calendário entre duas datas (ignora horas e mudanças de hora).
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Cores (índices de `eventColors`) que já não se escolhem, e para onde
/// passam os eventos e páginas que as tinham (ver `Store.migrateColors`).
const retiredColors = {1: 12, 10: 7, 11: 4};

/// Índices das cores por categoria (os usados nas migrações).
const colorBike = 6, colorIps = 13, colorPhd = 14;

final _ipsTitle = RegExp(r'^\s*(UN)?IPS\b', caseSensitive: false);
final _phdTitle = RegExp(
  r'\b(PhD|FCT|NOVA|Doutoramento|Doctoral|CSN)\b',
  caseSensitive: false,
);
final _bikeTitle = RegExp(r'bike|bicicleta|🚴', caseSensitive: false);

/// Nova cor de um evento com [color] e [title], quando as categorias
/// passaram a ter cores próprias (ATEC, UNIPS e PhD estavam todos a
/// vermelho; a Bike tinha passado para fúcsia). `null` = fica igual.
int? recolorByTitle(int color, String title) {
  if (color == 3 && _ipsTitle.hasMatch(title)) return colorIps;
  if ((color == 3 || color == 7 || color == 8) && _phdTitle.hasMatch(title)) {
    return colorPhd;
  }
  if ((color == 10 || color == 11) && _bikeTitle.hasMatch(title)) {
    return colorBike;
  }
  return null;
}

/// Regra de repetição de um evento.
class Recurrence {
  const Recurrence({
    required this.unit,
    this.interval = 1,
    this.weekdays = const {},
    this.until,
    this.count,
    this.exdates = const {},
  });

  /// 'day', 'week', 'month' ou 'year'.
  final String unit;

  /// Repete a cada [interval] unidades.
  final int interval;

  /// Só na repetição semanal: dias da semana (1 = segunda … 7 = domingo).
  /// Vazio = o dia da semana em que o evento começa.
  final Set<int> weekdays;

  /// Último dia (inclusive) em que pode haver uma ocorrência.
  final DateTime? until;

  /// Número total de ocorrências.
  final int? count;

  /// Dias em que a ocorrência foi retirada da série (editada à parte,
  /// movida ou eliminada). Continuam a contar para [count].
  final Set<DateTime> exdates;

  static DateTime _monday(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  /// Há uma ocorrência a começar em [d], numa série iniciada em [first]?
  bool matches(DateTime first, DateTime d) {
    if (d.isBefore(first)) return false;
    if (until != null && d.isAfter(until!)) return false;
    final int index;
    switch (unit) {
      case 'day':
        final n = daysBetween(first, d);
        if (n % interval != 0) return false;
        index = n ~/ interval;
      case 'week':
        final days = (weekdays.isEmpty ? {first.weekday} : weekdays).toList()
          ..sort();
        if (!days.contains(d.weekday)) return false;
        final w = daysBetween(_monday(first), _monday(d)) ~/ 7;
        if (w % interval != 0) return false;
        // Dias da primeira semana anteriores ao início não contam.
        final skipped = days.where((x) => x < first.weekday).length;
        index =
            (w ~/ interval) * days.length + days.indexOf(d.weekday) - skipped;
      case 'month':
        if (d.day != first.day) return false;
        final m = (d.year - first.year) * 12 + d.month - first.month;
        if (m % interval != 0) return false;
        index = m ~/ interval;
      case 'year':
        if (d.month != first.month || d.day != first.day) return false;
        final y = d.year - first.year;
        if (y % interval != 0) return false;
        index = y ~/ interval;
      default:
        return false;
    }
    if (count != null && index >= count!) return false;
    return !exdates.contains(d);
  }

  /// A mesma regra com tudo deslocado [days] dias.
  Recurrence shifted(int days) => Recurrence(
    unit: unit,
    interval: interval,
    weekdays: {for (final w in weekdays) (w - 1 + days) % 7 + 1},
    until: until == null
        ? null
        : DateTime(until!.year, until!.month, until!.day + days),
    count: count,
    exdates: {for (final d in exdates) DateTime(d.year, d.month, d.day + days)},
  );

  /// A mesma regra sem a ocorrência de [day].
  Recurrence excluding(DateTime day) => Recurrence(
    unit: unit,
    interval: interval,
    weekdays: weekdays,
    until: until,
    count: count,
    exdates: {...exdates, dateOnly(day)},
  );

  factory Recurrence.fromJson(Map<String, dynamic> j) => Recurrence(
    unit: j['unit'] as String,
    interval: ((j['interval'] as num?)?.toInt() ?? 1).clamp(1, 999),
    weekdays: {
      for (final w in (j['weekdays'] as List? ?? [])) (w as num).toInt(),
    },
    until: j['until'] == null
        ? null
        : dateOnly(DateTime.parse(j['until'] as String)),
    count: (j['count'] as num?)?.toInt(),
    exdates: {
      for (final d in (j['exdates'] as List? ?? []))
        dateOnly(DateTime.parse(d as String)),
    },
  );

  Map<String, dynamic> toJson() => {
    'unit': unit,
    'interval': interval,
    if (weekdays.isNotEmpty) 'weekdays': weekdays.toList()..sort(),
    if (until != null) 'until': _ymd(until!),
    if (count != null) 'count': count,
    if (exdates.isNotEmpty)
      'exdates': [for (final d in exdates.toList()..sort()) _ymd(d)],
  };
}

/// Base comum dos registos sincronizados.
abstract class Record {
  Record({
    required this.id,
    required this.updatedAt,
    this.deletedAt,
    this.dirty = false,
  });

  final String id;

  /// Instante (UTC) da última alteração; em conflito ganha a mais recente.
  DateTime updatedAt;

  /// Eliminação lógica, para que a remoção se propague aos outros dispositivos.
  DateTime? deletedAt;

  /// Tem alterações locais ainda não enviadas para o servidor.
  bool dirty;

  bool get isDeleted => deletedAt != null;

  /// Colunas tal como existem na tabela remota (sem `user_id`).
  Map<String, dynamic> toRemote();

  /// Formato guardado localmente.
  Map<String, dynamic> toLocal() => {...toRemote(), 'dirty': dirty};
}

class Event extends Record {
  Event({
    required super.id,
    required this.title,
    this.notes = '',
    required this.start,
    required this.end,
    this.allDay = false,
    this.color = 0,
    this.recurrence,
    this.category,
    this.createdAt,
    required super.updatedAt,
    super.deletedAt,
    super.dirty,
  });

  String title;
  String notes;

  /// Quando foi criado (`null` nos eventos anteriores a esta informação).
  final DateTime? createdAt;

  /// Hora local. Em eventos de dia inteiro: meia-noite do primeiro dia.
  DateTime start;

  /// Hora local. Em eventos de dia inteiro: meia-noite do último dia (inclusive).
  DateTime end;
  bool allDay;

  /// Índice em `eventColors`.
  int color;

  /// Repetição; `null` = evento único. [start] e [end] descrevem a primeira
  /// ocorrência.
  Recurrence? recurrence;

  /// Coluna da página Eventos onde aparece (id de [EventColumn]); `null` =
  /// evento normal, só no calendário.
  String? category;

  /// Dias de calendário que cada ocorrência ocupa para além do primeiro.
  int get _extraDays {
    var last = dateOnly(end);
    // Um evento que acaba exatamente à meia-noite não ocupa o dia seguinte.
    if (!allDay && end == last && end.isAfter(start)) {
      last = last.subtract(const Duration(days: 1));
    }
    final n = daysBetween(start, last);
    return n < 0 ? 0 : n;
  }

  /// Cada ocorrência ocupa mais do que um dia?
  bool get multiDay => _extraDays > 0;

  /// Dia em que começa a ocorrência que toca em [day] (`null` se nenhuma).
  DateTime? occurrenceStartOn(DateTime day) {
    final d = dateOnly(day);
    for (var k = 0; k <= _extraDays; k++) {
      final s = DateTime(d.year, d.month, d.day - k);
      if (startsOn(s)) return s;
    }
    return null;
  }

  /// Próxima ocorrência a começar em [from] ou depois (até ~3 anos).
  DateTime? nextOccurrence(DateTime from) {
    final f = dateOnly(from);
    if (recurrence == null) {
      final s = dateOnly(start);
      return s.isBefore(f) ? null : s;
    }
    var d = dateOnly(start).isAfter(f) ? dateOnly(start) : f;
    for (var i = 0; i < 1100; i++, d = DateTime(d.year, d.month, d.day + 1)) {
      if (startsOn(d)) return d;
    }
    return null;
  }

  /// Cópia de uma só ocorrência, deslocada para começar em [day], como
  /// evento único com um id novo.
  Event occurrenceAt(DateTime day, {String? id}) {
    final offset = daysBetween(start, day);
    DateTime shift(DateTime t) =>
        DateTime(t.year, t.month, t.day + offset, t.hour, t.minute);
    return Event(
      id: id ?? newId(),
      title: title,
      notes: notes,
      start: shift(start),
      end: shift(end),
      allDay: allDay,
      color: color,
      category: category,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Há uma ocorrência a começar no dia indicado?
  bool startsOn(DateTime day) {
    final d = dateOnly(day);
    final first = dateOnly(start);
    return recurrence == null ? d == first : recurrence!.matches(first, d);
  }

  /// O evento (ou uma das suas ocorrências) toca no dia indicado?
  bool occursOn(DateTime day) {
    final d = dateOnly(day);
    for (var k = 0; k <= _extraDays; k++) {
      if (startsOn(DateTime(d.year, d.month, d.day - k))) return true;
    }
    return false;
  }

  // Eventos de dia inteiro são gravados como meia-noite UTC da data, para
  // não mudarem de dia se o fuso horário do dispositivo mudar.
  static DateTime _decode(String s, bool allDay) {
    final t = DateTime.parse(s);
    if (!allDay) return t.toLocal();
    final u = t.toUtc();
    return DateTime(u.year, u.month, u.day);
  }

  static String _encode(DateTime t, bool allDay) => allDay
      ? DateTime.utc(t.year, t.month, t.day).toIso8601String()
      : t.toUtc().toIso8601String();

  factory Event.fromJson(Map<String, dynamic> j) {
    final allDay = j['all_day'] as bool? ?? false;
    return Event(
      id: j['id'] as String,
      title: j['title'] as String? ?? '',
      notes: j['notes'] as String? ?? '',
      start: _decode(j['start_at'] as String, allDay),
      end: _decode(j['end_at'] as String, allDay),
      allDay: allDay,
      color: (j['color'] as num?)?.toInt() ?? 0,
      recurrence: j['recurrence'] == null
          ? null
          : Recurrence.fromJson(
              Map<String, dynamic>.from(j['recurrence'] as Map),
            ),
      category: j['category'] as String?,
      createdAt: j['created_at'] == null
          ? null
          : DateTime.parse(j['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
      deletedAt: j['deleted_at'] == null
          ? null
          : DateTime.parse(j['deleted_at'] as String).toUtc(),
      dirty: j['dirty'] as bool? ?? false,
    );
  }

  @override
  Map<String, dynamic> toRemote() => {
    'id': id,
    'title': title,
    'notes': notes,
    'start_at': _encode(start, allDay),
    'end_at': _encode(end, allDay),
    'all_day': allDay,
    'color': color,
    'recurrence': recurrence?.toJson(),
    'category': category,
    'created_at': createdAt?.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };
}

class Task extends Record {
  Task({
    required super.id,
    required this.title,
    this.notes = '',
    this.due,
    this.done = false,
    this.active = false,
    this.future = false,
    this.priority = 0,
    DateTime? createdAt,
    required super.updatedAt,
    super.deletedAt,
    super.dirty,
  }) : createdAt = createdAt ?? updatedAt;

  String title;
  String notes;

  /// Quando foi criada (ordena a secção "Por Fazer").
  final DateTime createdAt;

  /// Marcada como "futura": vai para a secção do fim da lista.
  bool future;

  /// Data limite (só a data), opcional.
  DateTime? due;
  bool done;

  /// Marcada como "ativa": aparece no painel lateral do calendário.
  bool active;

  /// 0 = nenhuma, 1 = baixa, 2 = média, 3 = alta.
  int priority;

  factory Task.fromJson(Map<String, dynamic> j) {
    final due = j['due_date'] as String?;
    return Task(
      id: j['id'] as String,
      title: j['title'] as String? ?? '',
      notes: j['notes'] as String? ?? '',
      due: due == null ? null : dateOnly(DateTime.parse(due)),
      done: j['done'] as bool? ?? false,
      active: j['active'] as bool? ?? false,
      future: j['future'] as bool? ?? false,
      createdAt: j['created_at'] == null
          ? null
          : DateTime.parse(j['created_at'] as String).toUtc(),
      priority: (j['priority'] as num?)?.toInt() ?? 0,
      updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
      deletedAt: j['deleted_at'] == null
          ? null
          : DateTime.parse(j['deleted_at'] as String).toUtc(),
      dirty: j['dirty'] as bool? ?? false,
    );
  }

  @override
  Map<String, dynamic> toRemote() => {
    'id': id,
    'title': title,
    'notes': notes,
    'due_date': due == null ? null : _ymd(due!),
    'done': done,
    'active': active,
    'future': future,
    'created_at': createdAt.toIso8601String(),
    'priority': priority,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };
}

/// Coluna da página Eventos (ex.: "Corridas").
class EventColumn extends Record {
  EventColumn({
    required super.id,
    required this.name,
    this.position = 0,
    required super.updatedAt,
    super.deletedAt,
    super.dirty,
  });

  /// Id fixo da coluna "Corridas", criada automaticamente: sendo igual em
  /// todos os dispositivos, nunca fica duplicada.
  static const corridasId = 'c0a1c0a1-0000-4000-8000-00000000c0a1';

  String name;

  /// Ordem das colunas (menor = mais à esquerda).
  int position;

  factory EventColumn.fromJson(Map<String, dynamic> j) => EventColumn(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    position: (j['position'] as num?)?.toInt() ?? 0,
    updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
    deletedAt: j['deleted_at'] == null
        ? null
        : DateTime.parse(j['deleted_at'] as String).toUtc(),
    dirty: j['dirty'] as bool? ?? false,
  );

  @override
  Map<String, dynamic> toRemote() => {
    'id': id,
    'name': name,
    'position': position,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };
}

/// Página do Workspace: notas com títulos, texto, listas, tarefas, tabelas
/// e links, arrumadas em pastas (ex.: "ATEC", "IPS").
class WorkPage extends Record {
  WorkPage({
    required super.id,
    this.title = '',
    this.folder = '',
    this.color = 0,
    this.position = 0,
    List<Map<String, dynamic>>? blocks,
    required super.updatedAt,
    super.deletedAt,
    super.dirty,
  }) : blocks = blocks ?? [];

  String title;

  /// Nome da pasta ('' = sem pasta).
  String folder;

  /// Índice em `eventColors` (a bolinha ao lado do nome).
  int color;
  int position;

  /// Conteúdo: cada bloco é um mapa com `type` (h1, h2, text, bullet, todo,
  /// table, link) e os campos desse tipo (`text`, `checked`, `url`, `rows`).
  List<Map<String, dynamic>> blocks;

  factory WorkPage.fromJson(Map<String, dynamic> j) => WorkPage(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    folder: j['folder'] as String? ?? '',
    color: (j['color'] as num?)?.toInt() ?? 0,
    position: (j['position'] as num?)?.toInt() ?? 0,
    blocks: [
      for (final b in (j['blocks'] as List? ?? const []))
        Map<String, dynamic>.from(b as Map),
    ],
    updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
    deletedAt: j['deleted_at'] == null
        ? null
        : DateTime.parse(j['deleted_at'] as String).toUtc(),
    dirty: j['dirty'] as bool? ?? false,
  );

  @override
  Map<String, dynamic> toRemote() => {
    'id': id,
    'title': title,
    'folder': folder,
    'color': color,
    'position': position,
    'blocks': blocks,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };
}

DateTime? _utc(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toUtc();

double? _num(Object? v) => v is num
    ? v.toDouble()
    : v is String
    ? double.tryParse(v)
    : null;

/// Valores medidos no registo do corpo.
enum BodyMetric {
  weight('Peso', 'kg', 1),
  fat('Gordura', '%', 1),
  muscle('Músculo', 'kg', 1),
  protein('Proteína', '%', 1),
  bone('Massa óssea', 'kg', 2),
  calories('Calorias', 'kcal', 0);

  const BodyMetric(this.label, this.unit, this.decimals);
  final String label;
  final String unit;
  final int decimals;

  /// Subir é bom (+1), é mau (-1) ou depende (0, ex.: o peso).
  int get goodDirection => switch (this) {
    fat => -1,
    muscle || protein || bone => 1,
    _ => 0,
  };

  /// Medidas que aparecem nas pesagens (as calorias já não).
  static final shown = [
    for (final m in values)
      if (m != calories) m,
  ];

  static BodyMetric? byName(String? n) {
    for (final m in values) {
      if (m.name == n) return m;
    }
    return null;
  }
}

/// Refeições da calculadora de calorias, pela ordem do dia.
const mealNames = {
  'breakfast': 'Pequeno-almoço',
  'snack1': 'Lanche da manhã',
  'lunch': 'Almoço',
  'snack2': 'Lanche da tarde',
  'dinner': 'Jantar',
  'extras': 'Extras',
};

/// Um dia do registo do corpo: pesagem e/ou calorias.
class BodyLog extends Record {
  BodyLog({
    required super.id,
    required this.day,
    Map<BodyMetric, double>? values,
    Map<String, Map<String, dynamic>>? meals,
    this.exercise,
    this.note = '',
    required super.updatedAt,
    super.deletedAt,
    super.dirty,
  }) : values = values ?? {},
       meals = meals ?? {};

  DateTime day;

  /// Medições (sem as calorias, que se guardam à parte se houver refeições).
  final Map<BodyMetric, double> values;

  /// Por refeição (chaves de [mealNames]): `kcal`, `protein` (g) e `food`.
  final Map<String, Map<String, dynamic>> meals;

  /// Calorias gastas em exercício.
  double? exercise;
  String note;

  double? _mealSum(String field) {
    double? sum;
    for (final m in meals.values) {
      final v = _num(m[field]);
      if (v != null) sum = (sum ?? 0) + v;
    }
    return sum;
  }

  /// Calorias comidas (soma das refeições).
  double? get eaten => _mealSum('kcal');

  /// Proteína comida, em gramas.
  double? get proteinGrams => _mealSum('protein');

  /// Valor de uma medida. As calorias são as líquidas (comidas − exercício)
  /// quando há refeições; senão, o valor escrito à mão.
  double? value(BodyMetric m) {
    if (m == BodyMetric.calories) {
      final e = eaten;
      if (e != null || exercise != null) return (e ?? 0) - (exercise ?? 0);
    }
    return values[m];
  }

  bool get isEmpty =>
      values.isEmpty && meals.isEmpty && exercise == null && note.isEmpty;

  factory BodyLog.fromJson(Map<String, dynamic> j) => BodyLog(
    id: j['id'] as String,
    day: dateOnly(DateTime.parse(j['day'] as String)),
    values: {
      for (final m in BodyMetric.values)
        if (_num(j[m.name]) != null) m: _num(j[m.name])!,
    },
    meals: {
      for (final e in ((j['meals'] as Map?) ?? const {}).entries)
        e.key as String: Map<String, dynamic>.from(e.value as Map),
    },
    exercise: _num(j['exercise']),
    note: j['note'] as String? ?? '',
    updatedAt: _utc(j['updated_at'])!,
    deletedAt: _utc(j['deleted_at']),
    dirty: j['dirty'] as bool? ?? false,
  );

  @override
  Map<String, dynamic> toRemote() => {
    'id': id,
    'day': _ymd(day),
    for (final m in BodyMetric.values) m.name: values[m],
    'meals': meals,
    'exercise': exercise,
    'note': note,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };
}

/// Objetivo (ou ideia) a longo prazo.
class Goal extends Record {
  Goal({
    required super.id,
    this.title = '',
    this.notes = '',
    this.idea = false,
    this.area = '',
    this.due,
    this.progress = 0,
    this.done = false,
    this.doneAt,
    this.color = 8,
    List<Map<String, dynamic>>? steps,
    this.metric,
    this.target,
    this.baseline,
    DateTime? createdAt,
    required super.updatedAt,
    super.deletedAt,
    super.dirty,
  }) : steps = steps ?? [],
       createdAt = createdAt ?? updatedAt;

  String title;
  String notes;

  /// Ideia (ainda não é um objetivo com prazo e progresso).
  bool idea;

  /// Área da vida (Saúde, Carreira, …), texto livre.
  String area;

  /// Prazo (só a data), opcional.
  DateTime? due;

  /// Progresso manual, 0–100 (quando não há passos nem medida ligada).
  int progress;
  bool done;
  DateTime? doneAt;
  int color;

  /// Passos: cada um com `text` e `done`.
  List<Map<String, dynamic>> steps;

  /// Medida do registo do corpo ligada ao objetivo (ex.: peso até 80 kg).
  BodyMetric? metric;
  double? target;

  /// Valor da medida quando o objetivo foi criado (ponto de partida).
  double? baseline;
  final DateTime createdAt;

  int get stepsDone => steps.where((s) => s['done'] == true).length;

  /// Progresso de 0 a 1. Com medida: quanto do caminho entre o ponto de
  /// partida e a meta já se fez. Com passos: os concluídos. Senão, o manual.
  double progressWith(double? current) {
    if (done) return 1;
    if (metric != null && target != null && baseline != null) {
      final total = target! - baseline!;
      if (current == null) return 0;
      if (total == 0) return 1;
      return ((current - baseline!) / total).clamp(0.0, 1.0);
    }
    if (steps.isNotEmpty) return stepsDone / steps.length;
    return progress.clamp(0, 100) / 100;
  }

  factory Goal.fromJson(Map<String, dynamic> j) {
    final due = j['due_date'] as String?;
    return Goal(
      id: j['id'] as String,
      title: j['title'] as String? ?? '',
      notes: j['notes'] as String? ?? '',
      idea: j['idea'] as bool? ?? false,
      area: j['area'] as String? ?? '',
      due: due == null ? null : dateOnly(DateTime.parse(due)),
      progress: (j['progress'] as num?)?.toInt() ?? 0,
      done: j['done'] as bool? ?? false,
      doneAt: _utc(j['done_at']),
      color: (j['color'] as num?)?.toInt() ?? 8,
      steps: [
        for (final s in (j['steps'] as List? ?? const []))
          Map<String, dynamic>.from(s as Map),
      ],
      metric: BodyMetric.byName(j['metric'] as String?),
      target: _num(j['target']),
      baseline: _num(j['baseline']),
      createdAt: _utc(j['created_at']),
      updatedAt: _utc(j['updated_at'])!,
      deletedAt: _utc(j['deleted_at']),
      dirty: j['dirty'] as bool? ?? false,
    );
  }

  @override
  Map<String, dynamic> toRemote() => {
    'id': id,
    'title': title,
    'notes': notes,
    'idea': idea,
    'area': area,
    'due_date': due == null ? null : _ymd(due!),
    'progress': progress,
    'done': done,
    'done_at': doneAt?.toIso8601String(),
    'color': color,
    'steps': steps,
    'metric': metric?.name,
    'target': target,
    'baseline': baseline,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };
}

/// Produto com informação nutricional (lista de produtos do Corpo).
class Food extends Record {
  Food({
    required super.id,
    this.name = '',
    this.category = '',
    this.kcal,
    this.protein,
    this.carbs,
    this.fat,
    this.price = '',
    required super.updatedAt,
    super.deletedAt,
    super.dirty,
  });

  String name;

  /// Grupo (ex.: "Barras proteína", "Snacks").
  String category;
  double? kcal;
  double? protein;
  double? carbs;
  double? fat;

  /// Preço como foi escrito (ex.: "1€", "0.45€", "« 1€").
  String price;

  /// Calorias por grama de proteína: quanto mais baixo, melhor.
  double? get ratio => kcal == null || protein == null || protein! <= 0
      ? null
      : kcal! / protein!;

  factory Food.fromJson(Map<String, dynamic> j) => Food(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    category: j['category'] as String? ?? '',
    kcal: _num(j['kcal']),
    protein: _num(j['protein']),
    carbs: _num(j['carbs']),
    fat: _num(j['fat']),
    price: j['price'] as String? ?? '',
    updatedAt: _utc(j['updated_at'])!,
    deletedAt: _utc(j['deleted_at']),
    dirty: j['dirty'] as bool? ?? false,
  );

  @override
  Map<String, dynamic> toRemote() => {
    'id': id,
    'name': name,
    'category': category,
    'kcal': kcal,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'price': price,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };
}
