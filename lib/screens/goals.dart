// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../holidays.dart';
import 'body.dart';
import 'common.dart';

/// Áreas sugeridas (além das que já se usaram).
const _defaultAreas = [
  'Saúde',
  'Desporto',
  'Carreira',
  'Finanças',
  'Aprender',
  'Pessoal',
  'Viagens',
  'Casa',
];

/// Secção Objetivos: objetivos e ideias a longo prazo, e o registo do corpo.
class GoalsPage extends StatefulWidget {
  const GoalsPage({super.key, required this.store});

  final Store store;

  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  int _view = 0;

  @override
  void initState() {
    super.initState();
    newItemRequests.addListener(_onNewRequest);
  }

  @override
  void dispose() {
    newItemRequests.removeListener(_onNewRequest);
    super.dispose();
  }

  void _onNewRequest() {
    if (newItemRequests.tab == 4) _new();
  }

  /// Novo objetivo (vista Objetivos) ou nova pesagem (vista Corpo).
  void _new() {
    if (_view == 1) {
      editBodyLog(context, widget.store);
      return;
    }
    openGoalEditor(
      context,
      widget.store,
      goal: Goal(id: newId(), updatedAt: DateTime.now().toUtc()),
      isNew: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    // No telemóvel, um botão "+" sempre à mão.
    final phone = MediaQuery.sizeOf(context).width < 600;
    final page = _page(context);
    if (!phone) return page;
    return Stack(
      children: [
        page,
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'goals-fab',
            onPressed: _new,
            icon: const Icon(Icons.add),
            label: Text(_view == 1 ? 'Pesagem' : 'Objetivo'),
          ),
        ),
      ],
    );
  }

  Widget _page(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Centered(
          maxWidth: 1200,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.flag_outlined),
                    label: Text('Objetivos'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.monitor_weight_outlined),
                    label: Text('Corpo'),
                  ),
                ],
                selected: {_view},
                onSelectionChanged: (s) => setState(() => _view = s.first),
              ),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _view,
            children: [
              TickerMode(
                enabled: _view == 0,
                child: _GoalsBoard(store: widget.store),
              ),
              TickerMode(
                enabled: _view == 1,
                child: BodyDashboard(store: widget.store),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Valor atual da medida ligada a um objetivo.
double? _current(Store store, Goal g) =>
    g.metric == null ? null : store.latest(g.metric!)?.value;

class _GoalsBoard extends StatelessWidget {
  const _GoalsBoard({required this.store});

  final Store store;

  Goal _new(String title, {bool idea = false}) => Goal(
    id: newId(),
    title: title,
    idea: idea,
    updatedAt: DateTime.now().toUtc(),
  );

  @override
  Widget build(BuildContext context) {
    return StoreListener(
      listenable: store,
      builder: (context) {
        final all = store.goals;
        final open = [
          for (final g in all)
            if (!g.idea && !g.done) g,
        ]..sort(_byDue);
        final ideas = [
          for (final g in all)
            if (g.idea && !g.done) g,
        ];
        final done =
            [
              for (final g in all)
                if (g.done) g,
            ]..sort(
              (a, b) =>
                  (b.doneAt ?? b.updatedAt).compareTo(a.doneAt ?? a.updatedAt),
            );

        final goalsColumn = _Column(
          title: 'Objetivos',
          icon: Icons.flag_outlined,
          hint: 'Novo objetivo…',
          onAdd: (t) =>
              openGoalEditor(context, store, goal: _new(t), isNew: true),
          children: [
            for (final g in open) _GoalCard(store: store, goal: g),
            if (open.isEmpty)
              const _Empty(
                'Ex.: "Correr uma maratona", "Chegar aos 80 kg", '
                '"Poupar 10 000 €".',
              ),
            if (done.isNotEmpty) _Done(store: store, goals: done),
          ],
        );
        final ideasColumn = _Column(
          title: 'Ideias',
          icon: Icons.lightbulb_outline,
          hint: 'Nova ideia…',
          onAdd: (t) => store.saveGoal(_new(t, idea: true)),
          children: [
            for (final g in ideas) _IdeaCard(store: store, goal: g),
            if (ideas.isEmpty)
              const _Empty(
                'Coisas para um dia: projetos, viagens, o que queres '
                'aprender… Quando decidires avançar, passa a objetivo.',
              ),
          ],
        );

        return LayoutBuilder(
          builder: (context, box) {
            final summary = _Summary(store: store, open: open, done: done);
            if (box.maxWidth >= 760) {
              return Centered(
                maxWidth: 1200,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    summary,
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: goalsColumn),
                        const SizedBox(width: 16),
                        Expanded(flex: 2, child: ideasColumn),
                      ],
                    ),
                  ],
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                summary,
                const SizedBox(height: 12),
                goalsColumn,
                const SizedBox(height: 16),
                ideasColumn,
                const SizedBox(height: 60),
              ],
            );
          },
        );
      },
    );
  }

  static int _byDue(Goal a, Goal b) {
    if (a.due == null && b.due == null) {
      return a.createdAt.compareTo(b.createdAt);
    }
    if (a.due == null) return 1;
    if (b.due == null) return -1;
    return a.due!.compareTo(b.due!);
  }
}

/// Faixa de resumo: quantos objetivos, progresso médio, próximo prazo.
class _Summary extends StatelessWidget {
  const _Summary({required this.store, required this.open, required this.done});

  final Store store;
  final List<Goal> open;
  final List<Goal> done;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avg = open.isEmpty
        ? null
        : open
                  .map((g) => g.progressWith(_current(store, g)))
                  .reduce((a, b) => a + b) /
              open.length;
    final next = open.where((g) => g.due != null).firstOrNull;
    final weight = store.latest(BodyMetric.weight);
    // No telemóvel, dois por linha.
    final phone = MediaQuery.sizeOf(context).width < 600;
    final width = phone ? (MediaQuery.sizeOf(context).width - 34) / 2 : 190.0;
    Widget tile(String label, String value, IconData icon) => Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withOpacity(0.6)),
      ),
      child: Row(
        children: [
          Icon(icon, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: scheme.outline),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        tile('Em curso', '${open.length}', Icons.flag_outlined),
        tile(
          'Progresso médio',
          avg == null ? '—' : '${(avg * 100).round()}%',
          Icons.trending_up,
        ),
        tile('Concluídos', '${done.length}', Icons.emoji_events_outlined),
        tile(
          'Próximo prazo',
          next == null ? '—' : '${fmtDateShort(next.due!)} · ${next.title}',
          Icons.event_outlined,
        ),
        if (weight != null)
          tile(
            'Peso (${fmtDateShort(weight.day)})',
            '${fmtNum(weight.value, 1)} kg',
            Icons.monitor_weight_outlined,
          ),
      ],
    );
  }
}

class _Column extends StatefulWidget {
  const _Column({
    required this.title,
    required this.icon,
    required this.hint,
    required this.onAdd,
    required this.children,
  });

  final String title;
  final IconData icon;
  final String hint;
  final ValueChanged<String> onAdd;
  final List<Widget> children;

  @override
  State<_Column> createState() => _ColumnState();
}

class _ColumnState extends State<_Column> {
  final _add = TextEditingController();

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  void _submit() {
    final t = _add.text.trim();
    if (t.isEmpty) return;
    _add.clear();
    widget.onAdd(t);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(widget.icon, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            Text(
              widget.title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _add,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: widget.hint,
            isDense: true,
            prefixIcon: const Icon(Icons.add, size: 20),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 10),
        ...widget.children,
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.outline),
    ),
  );
}

/// "faltam 3 meses", "faltam 12 dias", "passou há 2 dias".
String _timeLeft(DateTime due) {
  final days = daysBetween(DateTime.now(), due);
  if (days == 0) return 'é hoje';
  if (days < 0) return 'passou há ${-days} dia${days == -1 ? '' : 's'}';
  if (days < 60) {
    return 'falta${days == 1 ? '' : 'm'} $days dia${days == 1 ? '' : 's'}';
  }
  final months = (days / 30.4).round();
  if (months < 24) return 'faltam $months meses';
  return 'faltam ${(days / 365.25).toStringAsFixed(1).replaceAll('.', ',')} anos';
}

/// Texto do progresso: passos feitos, ou o caminho da medida.
String _progressText(Store store, Goal g) {
  final m = g.metric;
  if (m != null && g.target != null) {
    final cur = _current(store, g);
    return '${g.baseline == null ? '' : '${fmtNum(g.baseline!, m.decimals)} → '}'
        '${fmtNum(g.target!, m.decimals)} ${m.unit}'
        '${cur == null ? '' : ' · agora ${fmtNum(cur, m.decimals)}'}';
  }
  if (g.steps.isNotEmpty) return '${g.stepsDone} de ${g.steps.length} passos';
  return '';
}

void _goalMenu(BuildContext context, Store store, Goal g, Offset at) async {
  final v = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
    items: [
      PopupMenuItem(
        value: 'done',
        child: Text(g.done ? 'Reabrir' : 'Concluir'),
      ),
      PopupMenuItem(
        value: 'kind',
        child: Text(g.idea ? 'Tornar objetivo' : 'Passar a ideia'),
      ),
      const PopupMenuItem(value: 'delete', child: Text('Eliminar')),
    ],
  );
  if (!context.mounted) return;
  switch (v) {
    case 'done':
      g.done = !g.done;
      g.doneAt = g.done ? DateTime.now().toUtc() : null;
      store.saveGoal(g);
    case 'kind':
      g.idea = !g.idea;
      store.saveGoal(g);
      if (!g.idea) openGoalEditor(context, store, goal: g);
    case 'delete':
      store.deleteGoal(g);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('"${g.title}" eliminado.'),
            action: SnackBarAction(
              label: 'Desfazer',
              onPressed: () => store.restoreGoal(g),
            ),
          ),
        );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.store, required this.goal});

  final Store store;
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = goal;
    final color = eventColor(g.color);
    final p = g.progressWith(_current(store, g));
    final late = g.due != null && g.due!.isBefore(dateOnly(DateTime.now()));
    final info = _progressText(store, g);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openGoalEditor(context, store, goal: g),
          onSecondaryTapDown: (d) =>
              _goalMenu(context, store, g, d.globalPosition),
          onLongPress: () {
            final box = context.findRenderObject() as RenderBox;
            _goalMenu(
              context,
              store,
              g,
              box.localToGlobal(box.size.center(Offset.zero)),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 5)),
            ),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        g.title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${(p * 100).round()}%',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: p >= 1 ? const Color(0xFF2E9E6B) : color,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: p,
                    minHeight: 7,
                    color: color,
                    backgroundColor: color.withOpacity(0.15),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (g.area.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          g.area,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    if (g.due != null)
                      Text(
                        '${fmtDateShort(g.due!)} ${g.due!.year} · '
                        '${_timeLeft(g.due!)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: late ? scheme.error : scheme.outline,
                        ),
                      ),
                    if (info.isNotEmpty)
                      Text(
                        info,
                        style: TextStyle(fontSize: 12, color: scheme.outline),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IdeaCard extends StatelessWidget {
  const _IdeaCard({required this.store, required this.goal});

  final Store store;
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = goal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openGoalEditor(context, store, goal: g),
          onSecondaryTapDown: (d) =>
              _goalMenu(context, store, g, d.globalPosition),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  size: 18,
                  color: eventColor(g.color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (g.notes.isNotEmpty || g.area.isNotEmpty)
                        Text(
                          [
                            if (g.area.isNotEmpty) g.area,
                            if (g.notes.isNotEmpty) g.notes.split('\n').first,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: scheme.outline),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tornar objetivo',
                  icon: const Icon(Icons.flag_outlined, size: 20),
                  onPressed: () {
                    g.idea = false;
                    store.saveGoal(g);
                    openGoalEditor(context, store, goal: g);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Done extends StatefulWidget {
  const _Done({required this.store, required this.goals});

  final Store store;
  final List<Goal> goals;

  @override
  State<_Done> createState() => _DoneState();
}

class _DoneState extends State<_Done> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton.icon(
          style: TextButton.styleFrom(alignment: Alignment.centerLeft),
          icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
          label: Text('Concluídos (${widget.goals.length})'),
          onPressed: () => setState(() => _open = !_open),
        ),
        if (_open)
          for (final g in widget.goals)
            ListTile(
              dense: true,
              leading: const Icon(Icons.emoji_events, color: Color(0xFFFFC400)),
              title: Text(g.title),
              subtitle: g.doneAt == null
                  ? null
                  : Text(
                      'Concluído a ${fmtDateShort(g.doneAt!.toLocal())} '
                      '${g.doneAt!.toLocal().year}',
                      style: TextStyle(color: scheme.outline),
                    ),
              onTap: () => openGoalEditor(context, widget.store, goal: g),
            ),
      ],
    );
  }
}

Future<void> openGoalEditor(
  BuildContext context,
  Store store, {
  required Goal goal,
  bool isNew = false,
}) => Navigator.of(context).push(
  fastRoute((_) => GoalEditScreen(store: store, goal: goal, isNew: isNew)),
);

class GoalEditScreen extends StatefulWidget {
  const GoalEditScreen({
    super.key,
    required this.store,
    required this.goal,
    this.isNew = false,
  });

  final Store store;
  final Goal goal;
  final bool isNew;

  @override
  State<GoalEditScreen> createState() => _GoalEditScreenState();
}

class _GoalEditScreenState extends State<GoalEditScreen> {
  Store get store => widget.store;

  /// Cópia a editar (só passa para o original ao guardar).
  late final Goal _g = Goal.fromJson(widget.goal.toLocal());
  late final _title = TextEditingController(text: _g.title);
  late final _notes = TextEditingController(text: _g.notes);
  late final _area = TextEditingController(text: _g.area);
  late final _target = TextEditingController(
    text: _g.target == null ? '' : fmtNum(_g.target!, 2),
  );
  late final _baseline = TextEditingController(
    text: _g.baseline == null ? '' : fmtNum(_g.baseline!, 2),
  );
  final _newStep = TextEditingController();
  late final _steps = [
    for (final s in _g.steps)
      TextEditingController(text: s['text'] as String? ?? ''),
  ];

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _notes,
      _area,
      _target,
      _baseline,
      _newStep,
      ..._steps,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _valid => _title.text.trim().isNotEmpty;

  void _save() {
    if (!_valid) return;
    _g
      ..title = _title.text.trim()
      ..notes = _notes.text.trim()
      ..area = _area.text.trim()
      ..target = _g.metric == null ? null : parseNum(_target.text)
      ..baseline = _g.metric == null ? null : parseNum(_baseline.text)
      ..steps = [
        for (var i = 0; i < _steps.length; i++)
          if (_steps[i].text.trim().isNotEmpty)
            {
              'text': _steps[i].text.trim(),
              'done': _g.steps[i]['done'] == true,
            },
      ];
    store.saveGoal(_g);
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    if (!await confirmDelete(
      context,
      widget.goal.idea ? 'ideia' : 'objetivo',
    )) {
      return;
    }
    store.deleteGoal(widget.goal);
    if (mounted) Navigator.pop(context);
  }

  void _addStep() {
    final t = _newStep.text.trim();
    if (t.isEmpty) return;
    setState(() {
      _g.steps.add({'text': t, 'done': false});
      _steps.add(TextEditingController(text: t));
      _newStep.clear();
    });
  }

  Future<void> _pickDue() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _g.due ?? DateTime.now().add(const Duration(days: 365)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (d != null) setState(() => _g.due = dateOnly(d));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelLarge;
    final areas = {
      ..._defaultAreas,
      for (final g in store.goals)
        if (g.area.isNotEmpty) g.area,
    }.toList();
    final current = _g.metric == null ? null : store.latest(_g.metric!)?.value;
    final now = dateOnly(DateTime.now());
    final preview = Goal.fromJson(_g.toLocal())
      ..target = parseNum(_target.text)
      ..baseline = parseNum(_baseline.text);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isNew
              ? 'Novo objetivo'
              : _g.idea
              ? 'Ideia'
              : 'Objetivo',
        ),
        actions: [
          if (!widget.isNew)
            IconButton(
              tooltip: 'Eliminar',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _valid ? _save : null,
              child: const Text('Guardar'),
            ),
          ),
        ],
      ),
      body: Centered(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _title,
              autofocus: widget.isNew && _title.text.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.titleLarge,
              decoration: const InputDecoration(hintText: 'Título'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.flag_outlined),
                      label: Text('Objetivo'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.lightbulb_outline),
                      label: Text('Ideia'),
                    ),
                  ],
                  selected: {_g.idea},
                  onSelectionChanged: (s) => setState(() => _g.idea = s.first),
                ),
                FilterChip(
                  label: const Text('Concluído'),
                  avatar: const Icon(Icons.emoji_events_outlined, size: 18),
                  selected: _g.done,
                  onSelected: (v) => setState(() {
                    _g.done = v;
                    _g.doneAt = v ? DateTime.now().toUtc() : null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Área', style: label),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in areas)
                  ChoiceChip(
                    label: Text(a),
                    selected: _area.text == a,
                    onSelected: (v) => setState(() => _area.text = v ? a : ''),
                  ),
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _area,
                    decoration: const InputDecoration(
                      hintText: 'Outra…',
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Cor', style: label),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final i in pickableColors)
                  if (i != holidayColor)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _g.color = i),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: eventColor(i),
                          shape: BoxShape.circle,
                          border: _g.color == i
                              ? Border.all(color: scheme.onSurface, width: 3)
                              : null,
                        ),
                      ),
                    ),
              ],
            ),
            if (!_g.idea) ...[
              const SizedBox(height: 16),
              Text('Prazo', style: label),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.event_outlined, size: 18),
                    label: Text(
                      _g.due == null
                          ? 'Sem prazo'
                          : '${fmtDate(_g.due!)} · ${_timeLeft(_g.due!)}',
                    ),
                    onPressed: _pickDue,
                  ),
                  for (final (name, months) in const [
                    ('3 meses', 3),
                    ('6 meses', 6),
                    ('1 ano', 12),
                    ('3 anos', 36),
                    ('5 anos', 60),
                  ])
                    ActionChip(
                      label: Text(name),
                      onPressed: () => setState(
                        () => _g.due = DateTime(
                          now.year,
                          now.month + months,
                          now.day,
                        ),
                      ),
                    ),
                  if (_g.due != null)
                    IconButton(
                      tooltip: 'Sem prazo',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _g.due = null),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Como medir o progresso', style: label),
              const SizedBox(height: 6),
              DropdownButtonFormField<BodyMetric?>(
                value: _g.metric,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Pelos passos (ou à mão)'),
                  ),
                  for (final m in [
                    ...BodyMetric.shown,
                    if (_g.metric == BodyMetric.calories) BodyMetric.calories,
                  ])
                    DropdownMenuItem(
                      value: m,
                      child: Text('Registo do corpo: ${m.label} (${m.unit})'),
                    ),
                ],
                onChanged: (m) => setState(() {
                  _g.metric = m;
                  final cur = m == null ? null : store.latest(m)?.value;
                  if (cur != null && _baseline.text.isEmpty) {
                    _baseline.text = fmtNum(cur, m!.decimals);
                  }
                }),
              ),
              const SizedBox(height: 10),
              if (_g.metric != null)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _baseline,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Ponto de partida',
                          suffixText: _g.metric!.unit,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _target,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Meta',
                          suffixText: _g.metric!.unit,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      current == null
                          ? 'Sem registos'
                          : 'Agora: ${fmtNum(current, _g.metric!.decimals)}',
                      style: TextStyle(color: scheme.outline),
                    ),
                  ],
                )
              else if (_g.steps.isEmpty)
                Row(
                  children: [
                    const Text('Progresso'),
                    Expanded(
                      child: Slider(
                        value: _g.progress.toDouble(),
                        max: 100,
                        divisions: 20,
                        label: '${_g.progress}%',
                        onChanged: (v) =>
                            setState(() => _g.progress = v.round()),
                      ),
                    ),
                    Text('${_g.progress}%'),
                  ],
                ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: preview.progressWith(current),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                color: eventColor(_g.color),
              ),
            ],
            const SizedBox(height: 20),
            Text(_g.idea ? 'Próximos passos' : 'Passos', style: label),
            const SizedBox(height: 4),
            for (var i = 0; i < _g.steps.length; i++)
              Row(
                children: [
                  Checkbox(
                    value: _g.steps[i]['done'] == true,
                    onChanged: (v) =>
                        setState(() => _g.steps[i]['done'] = v == true),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _steps[i],
                      style: TextStyle(
                        decoration: _g.steps[i]['done'] == true
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remover passo',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() {
                      _g.steps.removeAt(i);
                      _steps.removeAt(i).dispose();
                    }),
                  ),
                ],
              ),
            TextField(
              controller: _newStep,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Adicionar passo…',
                prefixIcon: Icon(Icons.add),
                isDense: true,
              ),
              onSubmitted: (_) => _addStep(),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _notes,
              minLines: 4,
              maxLines: 14,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notas, porquê, como',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (!widget.isNew)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  fmtCreated(_g.createdAt),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11, color: scheme.outline),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
