// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';

/// Número com vírgula decimal ("88,8").
String fmtNum(double v, int decimals) {
  final s = v.toStringAsFixed(decimals);
  return decimals == 0 ? s : s.replaceAll('.', ',');
}

/// Lê um número escrito com vírgula ou ponto ("88,75", "88.75").
double? parseNum(String s) {
  final t = s.trim().replaceAll(' ', '').replaceAll(',', '.');
  return t.isEmpty ? null : double.tryParse(t);
}

const _good = Color(0xFF2E9E6B);
const _bad = Color(0xFFE0201B);

/// Cor de uma variação: verde se for no bom sentido, vermelho se não.
Color? changeColor(BodyMetric m, double delta) {
  if (m.goodDirection == 0 || delta.abs() < 1e-9) return null;
  return (delta > 0) == (m.goodDirection > 0) ? _good : _bad;
}

String fmtChange(BodyMetric m, double delta) {
  final r = double.parse(delta.toStringAsFixed(m.decimals));
  if (r == 0) return '= 0';
  return '${r > 0 ? '▲ +' : '▼ '}${fmtNum(r, m.decimals)}';
}

/// Períodos do gráfico.
const _periods = {'30 dias': 30, '90 dias': 90, '1 ano': 365, 'Tudo': 0};

/// Estatísticas de uma medida num conjunto de registos (por data).
class MetricStats {
  MetricStats(this.metric, List<BodyLog> logs)
    : points = [
        for (final b in logs)
          if (b.value(metric) != null) (day: b.day, value: b.value(metric)!),
      ];

  final BodyMetric metric;
  final List<({DateTime day, double value})> points;

  bool get isEmpty => points.isEmpty;
  double? get latest => points.isEmpty ? null : points.last.value;
  double? get previous =>
      points.length < 2 ? null : points[points.length - 2].value;
  double? get first => points.isEmpty ? null : points.first.value;
  double? get min =>
      points.isEmpty ? null : points.map((p) => p.value).reduce(math.min);
  double? get max =>
      points.isEmpty ? null : points.map((p) => p.value).reduce(math.max);
  double? get average => points.isEmpty
      ? null
      : points.map((p) => p.value).reduce((a, b) => a + b) / points.length;
}

/// Dashboard do registo do corpo (o Excel de peso, dentro da app).
class BodyDashboard extends StatefulWidget {
  const BodyDashboard({super.key, required this.store});

  final Store store;

  @override
  State<BodyDashboard> createState() => _BodyDashboardState();
}

class _BodyDashboardState extends State<BodyDashboard> {
  BodyMetric _metric = BodyMetric.weight;
  int _days = 90;

  Store get store => widget.store;

  List<BodyLog> _inPeriod(List<BodyLog> all) {
    if (_days == 0) return all;
    final from = dateOnly(DateTime.now()).subtract(Duration(days: _days));
    return all.where((b) => !b.day.isBefore(from)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return StoreListener(
      listenable: store,
      builder: (context) {
        final all = store.bodyLogs;
        final logs = _inPeriod(all);
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final wide = MediaQuery.sizeOf(context).width >= 900;

        final header = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<int>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final e in _periods.entries)
                  ButtonSegment(value: e.value, label: Text(e.key)),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Pesagem'),
              onPressed: () => editBodyLog(context, store),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.content_paste),
              label: const Text('Colar do Excel'),
              onPressed: () => _pasteImport(context),
            ),
          ],
        );

        final cards = Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final m in BodyMetric.values)
              _MetricCard(
                stats: MetricStats(m, logs),
                selected: m == _metric,
                onTap: () => setState(() => _metric = m),
              ),
          ],
        );

        final targets = [
          for (final g in store.goals)
            if (!g.done && !g.idea && g.metric == _metric && g.target != null)
              g,
        ];
        final chart = _Panel(
          title:
              '${_metric.label} (${_metric.unit})'
              '${targets.isEmpty ? '' : '  ·  meta ${fmtNum(targets.first.target!, _metric.decimals)}'}',
          child: SizedBox(
            height: 260,
            child: LineChart(
              points: MetricStats(_metric, logs).points,
              decimals: _metric.decimals,
              color: scheme.primary,
              target: targets.isEmpty ? null : targets.first.target,
            ),
          ),
        );

        final calc = _CaloriesCalculator(store: store);

        final children = <Widget>[
          header,
          const SizedBox(height: 14),
          if (all.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Ainda não há registos. Adiciona uma pesagem ou cola as '
                'linhas do teu Excel.',
                style: text.bodyMedium?.copyWith(color: scheme.outline),
              ),
            ),
          cards,
          const SizedBox(height: 14),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: chart),
                const SizedBox(width: 14),
                Expanded(flex: 2, child: calc),
              ],
            )
          else ...[
            chart,
            const SizedBox(height: 14),
            calc,
          ],
          const SizedBox(height: 14),
          _Panel(
            title: 'Resumo ${_days == 0 ? 'desde o início' : 'do período'}',
            child: _SummaryTable(logs: logs),
          ),
          const SizedBox(height: 14),
          _Panel(
            title: 'Histórico',
            child: _History(store: store, logs: all.reversed.toList()),
          ),
          const SizedBox(height: 40),
        ];
        return ListView(padding: const EdgeInsets.all(16), children: children);
      },
    );
  }

  /// Importa linhas coladas do Excel: data e depois peso, gordura, músculo,
  /// proteína, massa óssea e calorias (as colunas do weight tracker).
  Future<void> _pasteImport(BuildContext context) async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted) return;
    final input = TextEditingController(text: clip?.text ?? '');
    final rows = await showDialog<List<BodyLog>>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Colar do Excel'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Copia as linhas da folha "Log" (Data, Peso, Gordura, '
                'Músculo, Proteína, Massa óssea, Calorias) e cola aqui. '
                'Os dias que já existirem são atualizados.',
              ),
              const SizedBox(height: 10),
              TextField(
                controller: input,
                minLines: 6,
                maxLines: 12,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '30/09/2026\t88,75\t28\t60,75\t18,9\t3,25',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, parseBodyRows(input.text)),
            child: const Text('Importar'),
          ),
        ],
      ),
    );
    input.dispose();
    if (rows == null || !context.mounted) return;
    for (final r in rows) {
      store.saveBodyLog(r);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          rows.isEmpty
              ? 'Não encontrei linhas com data.'
              : '${rows.length} registo(s) importado(s).',
        ),
      ),
    );
  }
}

/// Lê uma data em "2026-09-30", "30/09/2026" ou "30-09-2026".
DateTime? _parseDay(String s) {
  final t = s.trim().split(' ').first;
  var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(t);
  if (m != null) {
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})$').firstMatch(t);
  if (m != null) {
    var y = int.parse(m[3]!);
    if (y < 100) y += 2000;
    return DateTime(y, int.parse(m[2]!), int.parse(m[1]!));
  }
  return null;
}

/// Linhas coladas (separadas por tabulações, `;` ou vários espaços) para
/// registos. Linhas sem data (ex.: cabeçalhos) são ignoradas.
List<BodyLog> parseBodyRows(String text) {
  const order = [
    BodyMetric.weight,
    BodyMetric.fat,
    BodyMetric.muscle,
    BodyMetric.protein,
    BodyMetric.bone,
    BodyMetric.calories,
  ];
  final out = <BodyLog>[];
  for (final line in text.split(RegExp(r'\r?\n'))) {
    final cols = line.split(RegExp(r'\t|;|\s{2,}'));
    if (cols.isEmpty) continue;
    final day = _parseDay(cols.first);
    if (day == null) continue;
    final values = <BodyMetric, double>{};
    for (var i = 0; i < order.length && i + 1 < cols.length; i++) {
      final v = parseNum(cols[i + 1].replaceAll('%', ''));
      if (v != null) values[order[i]] = v;
    }
    if (values.isEmpty) continue;
    out.add(
      BodyLog(
        id: newId(),
        day: day,
        values: values,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }
  return out;
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withOpacity(0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.stats,
    required this.selected,
    required this.onTap,
  });

  final MetricStats stats;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = stats.metric;
    final latest = stats.latest;
    final prev = stats.previous;
    final delta = latest != null && prev != null ? latest - prev : null;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 168,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : scheme.outlineVariant.withOpacity(0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${m.label} (${m.unit})',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                latest == null ? '—' : fmtNum(latest, m.decimals),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                delta == null ? ' ' : fmtChange(m, delta),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: delta == null
                      ? scheme.outline
                      : changeColor(m, delta) ?? scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 26,
                child: LineChart(
                  points: stats.points,
                  decimals: m.decimals,
                  color: selected ? scheme.primary : scheme.outline,
                  spark: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryTable extends StatelessWidget {
  const _SummaryTable({required this.logs});

  final List<BodyLog> logs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const head = [
      'Medida',
      'Último',
      'Anterior',
      'Variação',
      'Primeiro',
      'Desde o início',
      'Mínimo',
      'Máximo',
      'Média',
    ];
    Widget cell(String s, {Color? color, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(
        s,
        style: TextStyle(
          fontSize: 13,
          color: color,
          fontWeight: bold ? FontWeight.w700 : null,
        ),
      ),
    );
    String v(double? x, BodyMetric m) =>
        x == null ? '—' : fmtNum(x, m.decimals);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder(
          horizontalInside: BorderSide(
            color: scheme.outlineVariant.withOpacity(0.5),
          ),
        ),
        children: [
          TableRow(
            children: [
              for (final h in head)
                cell(h, bold: true, color: scheme.onSurfaceVariant),
            ],
          ),
          for (final m in BodyMetric.values)
            () {
              final s = MetricStats(m, logs);
              final d1 = s.latest != null && s.previous != null
                  ? s.latest! - s.previous!
                  : null;
              final d2 = s.latest != null && s.points.length > 1
                  ? s.latest! - s.first!
                  : null;
              return TableRow(
                children: [
                  cell('${m.label} (${m.unit})', bold: true),
                  cell(v(s.latest, m)),
                  cell(v(s.previous, m)),
                  cell(
                    d1 == null ? '—' : fmtChange(m, d1),
                    color: d1 == null ? null : changeColor(m, d1),
                  ),
                  cell(v(s.first, m)),
                  cell(
                    d2 == null ? '—' : fmtChange(m, d2),
                    color: d2 == null ? null : changeColor(m, d2),
                  ),
                  cell(v(s.min, m)),
                  cell(v(s.max, m)),
                  cell(v(s.average, m)),
                ],
              );
            }(),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.store, required this.logs});

  final Store store;
  final List<BodyLog> logs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (logs.isEmpty) {
      return Text('Sem registos.', style: TextStyle(color: scheme.outline));
    }
    Widget cell(String s, {bool bold = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Text(
        s,
        style: TextStyle(
          fontSize: 13,
          color: color,
          fontWeight: bold ? FontWeight.w700 : null,
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder(
          horizontalInside: BorderSide(
            color: scheme.outlineVariant.withOpacity(0.5),
          ),
        ),
        children: [
          TableRow(
            children: [
              cell('Data', bold: true, color: scheme.onSurfaceVariant),
              for (final m in BodyMetric.values)
                cell(m.label, bold: true, color: scheme.onSurfaceVariant),
              cell('Notas', bold: true, color: scheme.onSurfaceVariant),
              const SizedBox(),
            ],
          ),
          for (final b in logs)
            TableRow(
              children: [
                InkWell(
                  onTap: () => editBodyLog(context, store, log: b),
                  child: cell('${fmtDateShort(b.day)} ${b.day.year}'),
                ),
                for (final m in BodyMetric.values)
                  InkWell(
                    onTap: () => editBodyLog(context, store, log: b),
                    child: cell(
                      b.value(m) == null ? '' : fmtNum(b.value(m)!, m.decimals),
                    ),
                  ),
                cell(b.note, color: scheme.outline),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Editar',
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => editBodyLog(context, store, log: b),
                    ),
                    IconButton(
                      tooltip: 'Eliminar',
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        store.deleteBodyLog(b);
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: const Text('Registo eliminado.'),
                              action: SnackBarAction(
                                label: 'Desfazer',
                                onPressed: () => store.restoreBodyLog(b),
                              ),
                            ),
                          );
                      },
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Janela para criar ou editar a pesagem de um dia.
Future<void> editBodyLog(
  BuildContext context,
  Store store, {
  BodyLog? log,
}) async {
  var day = log?.day ?? dateOnly(DateTime.now());
  final measured = [
    for (final m in BodyMetric.values)
      if (m != BodyMetric.calories) m,
  ];
  // Calorias à mão só se o dia não tiver refeições na calculadora.
  final manualCalories = log == null || log.meals.isEmpty;
  final fields = {
    for (final m in [...measured, if (manualCalories) BodyMetric.calories])
      m: TextEditingController(
        text: log?.values[m] == null ? '' : fmtNum(log!.values[m]!, 2),
      ),
  };
  final note = TextEditingController(text: log?.note ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setInner) => AlertDialog(
        title: Text(log == null ? 'Nova pesagem' : 'Editar registo'),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined),
                  title: Text(fmtDate(day)),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: dialog,
                      initialDate: day,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setInner(() => day = dateOnly(d));
                  },
                ),
                for (final e in fields.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: e.value,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: e.key.label,
                        suffixText: e.key.unit,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(
                    labelText: 'Notas',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  if (ok == true) {
    final b =
        log ??
        store.bodyLogOn(day) ??
        BodyLog(id: newId(), day: day, updatedAt: DateTime.now().toUtc());
    b.day = day;
    for (final e in fields.entries) {
      final v = parseNum(e.value.text);
      if (v == null) {
        b.values.remove(e.key);
      } else {
        b.values[e.key] = v;
      }
    }
    b.note = note.text.trim();
    store.saveBodyLog(b);
  }
  for (final c in fields.values) {
    c.dispose();
  }
  note.dispose();
}

/// Calculadora de calorias do dia (como no Excel), gravada no registo do
/// dia escolhido.
class _CaloriesCalculator extends StatefulWidget {
  const _CaloriesCalculator({required this.store});

  final Store store;

  @override
  State<_CaloriesCalculator> createState() => _CaloriesCalculatorState();
}

class _CaloriesCalculatorState extends State<_CaloriesCalculator> {
  DateTime _day = dateOnly(DateTime.now());
  final _c = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String key) => _c[key] ??= TextEditingController();

  void _load() {
    final b = widget.store.bodyLogOn(_day);
    String n(Object? v) {
      final d = v is num ? v.toDouble() : null;
      return d == null ? '' : fmtNum(d, d == d.roundToDouble() ? 0 : 1);
    }

    for (final k in mealNames.keys) {
      final m = b?.meals[k];
      _ctl('$k.kcal').text = n(m?['kcal']);
      _ctl('$k.protein').text = n(m?['protein']);
      _ctl('$k.food').text = (m?['food'] as String?) ?? '';
    }
    _ctl('exercise').text = n(b?.exercise);
  }

  void _save() {
    final store = widget.store;
    final b =
        store.bodyLogOn(_day) ??
        BodyLog(id: newId(), day: _day, updatedAt: DateTime.now().toUtc());
    for (final k in mealNames.keys) {
      final kcal = parseNum(_ctl('$k.kcal').text);
      final protein = parseNum(_ctl('$k.protein').text);
      final food = _ctl('$k.food').text.trim();
      if (kcal == null && protein == null && food.isEmpty) {
        b.meals.remove(k);
      } else {
        b.meals[k] = {
          'kcal': ?kcal,
          'protein': ?protein,
          if (food.isNotEmpty) 'food': food,
        };
      }
    }
    b.exercise = parseNum(_ctl('exercise').text);
    store.saveBodyLog(b);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = widget.store.bodyLogOn(_day);
    final eaten = b?.eaten;
    final protein = b?.proteinGrams;
    final net = b?.value(BodyMetric.calories);
    InputDecoration deco(String hint, {String? suffix}) => InputDecoration(
      hintText: hint,
      suffixText: suffix,
      isDense: true,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    );
    Widget numField(String key, String hint, {String? suffix}) => SizedBox(
      width: 78,
      child: TextField(
        controller: _ctl(key),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 13),
        decoration: deco(hint, suffix: suffix),
        onChanged: (_) => _save(),
      ),
    );

    return _Panel(
      title: 'Calorias do dia',
      trailing: TextButton.icon(
        icon: const Icon(Icons.event_outlined, size: 18),
        label: Text(
          _day == dateOnly(DateTime.now()) ? 'Hoje' : fmtDateShort(_day),
        ),
        onPressed: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: _day,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (d == null) return;
          setState(() => _day = dateOnly(d));
          _load();
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in mealNames.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(e.value, style: const TextStyle(fontSize: 13)),
                  ),
                  numField('${e.key}.kcal', 'kcal'),
                  const SizedBox(width: 6),
                  numField('${e.key}.protein', 'P', suffix: 'g'),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _ctl('${e.key}.food'),
                      style: const TextStyle(fontSize: 13),
                      decoration: deco('O que comeste'),
                      onChanged: (_) => _save(),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              const SizedBox(
                width: 110,
                child: Text('Exercício', style: TextStyle(fontSize: 13)),
              ),
              numField('exercise', 'kcal'),
              const SizedBox(width: 8),
              Text(
                'gastas',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ],
          ),
          const Divider(height: 20),
          Wrap(
            spacing: 18,
            runSpacing: 4,
            children: [
              _Total('Comidas', eaten == null ? '—' : fmtNum(eaten, 0)),
              _Total(
                'Proteína',
                protein == null ? '—' : '${fmtNum(protein, 0)} g',
              ),
              _Total(
                'Total líquido',
                net == null ? '—' : '${fmtNum(net, 0)} kcal',
                strong: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: Theme.of(context).colorScheme.outline,
        ),
      ),
      Text(
        value,
        style: TextStyle(
          fontSize: strong ? 18 : 15,
          fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    ],
  );
}

/// Gráfico de linha simples (valores ao longo do tempo). Com [spark], só a
/// linha (para os cartões). Ao passar o rato ou tocar, mostra o valor.
class LineChart extends StatefulWidget {
  const LineChart({
    super.key,
    required this.points,
    required this.decimals,
    required this.color,
    this.target,
    this.spark = false,
  });

  final List<({DateTime day, double value})> points;
  final int decimals;
  final Color color;
  final double? target;
  final bool spark;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> {
  int? _hover;

  void _pick(Offset p, Size size) {
    final pts = widget.points;
    if (pts.isEmpty) return;
    final geo = _ChartGeometry(widget, size);
    var best = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < pts.length; i++) {
      final d = (geo.x(pts[i].day) - p.dx).abs();
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    if (best != _hover) setState(() => _hover = best);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (widget.points.isEmpty) {
      return widget.spark
          ? const SizedBox()
          : Center(
              child: Text(
                'Sem dados neste período.',
                style: TextStyle(color: scheme.outline),
              ),
            );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final painter = CustomPaint(
          size: size,
          painter: _ChartPainter(
            widget,
            hover: widget.spark ? null : _hover,
            grid: scheme.outlineVariant.withOpacity(0.5),
            label: scheme.onSurfaceVariant,
            surface: scheme.inverseSurface,
            onSurface: scheme.onInverseSurface,
          ),
        );
        if (widget.spark) return painter;
        return MouseRegion(
          onHover: (e) => _pick(e.localPosition, size),
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapDown: (e) => _pick(e.localPosition, size),
            onHorizontalDragUpdate: (e) => _pick(e.localPosition, size),
            child: painter,
          ),
        );
      },
    );
  }
}

class _ChartGeometry {
  _ChartGeometry(LineChart w, Size size) {
    final pts = w.points;
    final values = [for (final p in pts) p.value, ?w.target];
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.08;
    minY = lo - pad;
    maxY = hi + pad;
    t0 = pts.first.day.millisecondsSinceEpoch.toDouble();
    t1 = pts.last.day.millisecondsSinceEpoch.toDouble();
    left = w.spark ? 2 : 44;
    right = size.width - (w.spark ? 2 : 10);
    top = w.spark ? 2 : 8;
    bottom = size.height - (w.spark ? 2 : 22);
  }

  late final double minY, maxY, t0, t1, left, right, top, bottom;

  double x(DateTime d) {
    if (t1 == t0) return (left + right) / 2;
    return left + (d.millisecondsSinceEpoch - t0) / (t1 - t0) * (right - left);
  }

  double y(double v) => bottom - (v - minY) / (maxY - minY) * (bottom - top);
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(
    this.w, {
    required this.hover,
    required this.grid,
    required this.label,
    required this.surface,
    required this.onSurface,
  });

  final LineChart w;
  final int? hover;
  final Color grid, label, surface, onSurface;

  void _text(
    Canvas c,
    String s,
    Offset at, {
    Color? color,
    double size = 10,
    bool alignRight = false,
    bool center = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: size, color: color ?? label),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = at.dx;
    if (alignRight) dx -= tp.width;
    if (center) dx -= tp.width / 2;
    tp.paint(c, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = _ChartGeometry(w, size);
    final pts = w.points;
    if (!w.spark) {
      final gridPaint = Paint()
        ..color = grid
        ..strokeWidth = 1;
      for (var i = 0; i <= 4; i++) {
        final v = g.minY + (g.maxY - g.minY) * i / 4;
        final yy = g.y(v);
        canvas.drawLine(Offset(g.left, yy), Offset(g.right, yy), gridPaint);
        _text(
          canvas,
          fmtNum(v, w.decimals),
          Offset(g.left - 6, yy),
          alignRight: true,
        );
      }
      // Datas: primeira, do meio e última.
      final idx = {0, pts.length ~/ 2, pts.length - 1};
      for (final i in idx) {
        final d = pts[i].day;
        _text(
          canvas,
          '${d.day}/${d.month}/${d.year % 100}',
          Offset(g.x(d), size.height - 8),
          center: true,
        );
      }
      final t = w.target;
      if (t != null) {
        final yy = g.y(t);
        final dash = Paint()
          ..color = const Color(0xFF2E9E6B)
          ..strokeWidth = 1.5;
        for (var xx = g.left; xx < g.right; xx += 8) {
          canvas.drawLine(
            Offset(xx, yy),
            Offset(math.min(xx + 4, g.right), yy),
            dash,
          );
        }
        _text(
          canvas,
          'meta',
          Offset(g.right - 2, yy - 8),
          color: const Color(0xFF2E9E6B),
          alignRight: true,
        );
      }
    }
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = Offset(g.x(pts[i].day), g.y(pts[i].value));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    if (!w.spark && pts.length > 1) {
      final fill = Path.from(path)
        ..lineTo(g.x(pts.last.day), g.bottom)
        ..lineTo(g.x(pts.first.day), g.bottom)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [w.color.withOpacity(0.22), w.color.withOpacity(0.0)],
          ).createShader(Rect.fromLTRB(0, g.top, 0, g.bottom)),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = w.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w.spark ? 1.6 : 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    if (!w.spark || pts.length == 1) {
      final dot = Paint()..color = w.color;
      for (final p in pts) {
        canvas.drawCircle(
          Offset(g.x(p.day), g.y(p.value)),
          w.spark ? 2 : 3,
          dot,
        );
      }
    }
    final h = hover;
    if (h != null && h < pts.length) {
      final p = pts[h];
      final o = Offset(g.x(p.day), g.y(p.value));
      canvas.drawLine(
        Offset(o.dx, g.top),
        Offset(o.dx, g.bottom),
        Paint()..color = grid,
      );
      canvas.drawCircle(o, 5, Paint()..color = w.color);
      final s =
          '${p.day.day}/${p.day.month}/${p.day.year}  ${fmtNum(p.value, w.decimals)}';
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(fontSize: 12, color: onSurface),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      var bx = o.dx - tp.width / 2 - 6;
      bx = bx.clamp(0, size.width - tp.width - 12);
      final by = math.max(0.0, o.dy - tp.height - 18);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, tp.width + 12, tp.height + 8),
          const Radius.circular(6),
        ),
        Paint()..color = surface,
      );
      tp.paint(canvas, Offset(bx + 6, by + 4));
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.hover != hover || old.w != w || old.grid != grid;
}
