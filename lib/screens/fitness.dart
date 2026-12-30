// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../training.dart';
import 'body.dart';
import 'common.dart';
import 'foods.dart';

/// Secção Fitness: planos de treino, registo do corpo e nutrição.
class FitnessPage extends StatefulWidget {
  const FitnessPage({super.key, required this.store});

  final Store store;

  @override
  State<FitnessPage> createState() => _FitnessPageState();
}

class _FitnessPageState extends State<FitnessPage> {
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

  /// Novo plano, pesagem ou produto, conforme a vista.
  void _new() => switch (_view) {
    1 => editBodyLog(context, widget.store),
    2 => editFood(context, widget.store),
    _ => editWorkout(context, widget.store),
  };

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
            heroTag: 'fitness-fab',
            onPressed: _new,
            icon: const Icon(Icons.add),
            label: Text(const ['Plano', 'Pesagem', 'Produto'][_view]),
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
                    icon: Icon(Icons.fitness_center_outlined),
                    label: Text('Treino'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.monitor_weight_outlined),
                    label: Text('Corpo'),
                  ),
                  ButtonSegment(
                    value: 2,
                    icon: Icon(Icons.restaurant_outlined),
                    label: Text('Nutrição'),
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
                child: _Workouts(store: widget.store),
              ),
              TickerMode(
                enabled: _view == 1,
                child: BodyDashboard(store: widget.store),
              ),
              TickerMode(
                enabled: _view == 2,
                child: StoreListener(
                  listenable: widget.store,
                  builder: (context) => Centered(
                    maxWidth: 1200,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 76),
                      children: [FoodList(store: widget.store)],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Os planos de treino, em cartões lado a lado (um por linha no telemóvel).
class _Workouts extends StatelessWidget {
  const _Workouts({required this.store});

  final Store store;

  void _delete(BuildContext context, Workout w) {
    store.deleteWorkout(w);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('"${w.name}" eliminado.'),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () => store.restoreWorkout(w),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final phone = MediaQuery.sizeOf(context).width < 600;
    return StoreListener(
      listenable: store,
      builder: (context) {
        final workouts = store.workouts;
        return Centered(
          maxWidth: 1200,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _NextWorkouts(store: store),
              const SizedBox(height: 14),
              // No telemóvel há o botão "+ Plano" em baixo.
              if (!phone)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Plano'),
                    onPressed: () => editWorkout(context, store),
                  ),
                ),
              if (workouts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'Ainda não há planos de treino.',
                    style: TextStyle(color: scheme.outline),
                  ),
                ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final w in workouts)
                    SizedBox(
                      width: phone ? double.infinity : 360,
                      child: _card(context, w),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _TrainingHistory(store: store),
              const SizedBox(height: 60),
            ],
          ),
        );
      },
    );
  }

  Widget _card(BuildContext context, Workout w) {
    final scheme = Theme.of(context).colorScheme;
    return Panel(
      title: w.name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Editar',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => editWorkout(context, store, workout: w),
          ),
          IconButton(
            tooltip: 'Eliminar',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, w),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (w.info.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                w.info,
                style: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          for (final e in w.exercises)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(e['name'] as String? ?? '')),
                  const SizedBox(width: 12),
                  Text(
                    e['weight'] as String? ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

typedef _Exercises = ({
  String name,
  String info,
  DateTime? day,
  List<Map<String, dynamic>> exercises,
});

/// Janela com um nome, um texto e uma lista de exercícios: serve para os
/// planos e, com [day], para os treinos feitos.
Future<_Exercises?> _exercisesDialog(
  BuildContext context, {
  required String title,
  required String nameLabel,
  required String infoLabel,
  required String infoHint,
  String initialName = '',
  String initialInfo = '',
  DateTime? day,
  List<Map<String, dynamic>> exercises = const [{}],
}) async {
  // Sem dispose: a janela ainda os usa enquanto se fecha.
  final name = TextEditingController(text: initialName);
  final info = TextEditingController(text: initialInfo);
  ({TextEditingController name, TextEditingController weight}) row([
    Map<String, dynamic> e = const {},
  ]) => (
    name: TextEditingController(text: e['name'] as String? ?? ''),
    weight: TextEditingController(text: e['weight'] as String? ?? ''),
  );

  final rows = [for (final e in exercises) row(e)];

  InputDecoration field(String label, [String? hint]) => InputDecoration(
    labelText: label,
    hintText: hint,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    border: const OutlineInputBorder(),
  );

  final ok = await showDialog<bool>(
    context: context,
    // Um toque fora da janela não perde o que se escreveu.
    barrierDismissible: false,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setInner) => AlertDialog(
        // Margem pequena, para os nomes caberem no telemóvel.
        insetPadding: const EdgeInsets.all(16),
        contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        title: Text(title),
        content: SizedBox(
          width: dialogWidth(dialog, 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (day != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(fmtDate(day!)),
                    onTap: () async {
                      final today = DateTime.now();
                      final d = await showDatePicker(
                        context: dialog,
                        initialDate: day!.isAfter(today) ? today : day,
                        firstDate: DateTime(2000),
                        lastDate: today,
                      );
                      if (d != null) setInner(() => day = dateOnly(d));
                    },
                  ),
                const SizedBox(height: 6),
                TextField(
                  controller: name,
                  autofocus: initialName.isEmpty,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setInner(() {}),
                  decoration: field(nameLabel, 'Ex.: Upper Body'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: info,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: field(infoLabel, infoHint),
                ),
                const SizedBox(height: 14),
                for (final r in rows)
                  Padding(
                    key: ObjectKey(r.name),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: r.name,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: field('Exercício'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 92,
                          child: TextField(
                            controller: r.weight,
                            textInputAction: TextInputAction.next,
                            decoration: field('Peso'),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Retirar exercício',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setInner(() => rows.remove(r)),
                        ),
                      ],
                    ),
                  ),
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Exercício'),
                  onPressed: () => setInner(() => rows.add(row())),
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
            onPressed: name.text.trim().isEmpty
                ? null
                : () => Navigator.pop(dialog, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  return (
    name: name.text.trim(),
    info: info.text.trim(),
    day: day,
    exercises: [
      for (final r in rows)
        if (r.name.text.trim().isNotEmpty)
          {'name': r.name.text.trim(), 'weight': r.weight.text.trim()},
    ],
  );
}

/// Janela para criar ou editar um plano de treino.
Future<void> editWorkout(
  BuildContext context,
  Store store, {
  Workout? workout,
}) async {
  final r = await _exercisesDialog(
    context,
    title: workout == null ? 'Novo plano' : 'Editar plano',
    nameLabel: 'Plano',
    infoLabel: 'Séries',
    infoHint: 'Ex.: 3 sets / 10 reps',
    initialName: workout?.name ?? '',
    initialInfo: workout?.info ?? '',
    exercises: workout?.exercises ?? const [{}],
  );
  if (r == null) return;
  final all = store.workouts;
  final w =
      workout ??
      Workout(
        id: newId(),
        position: all.isEmpty ? 0 : all.last.position + 1,
        updatedAt: DateTime.now().toUtc(),
      );
  w
    ..name = r.name
    ..info = r.info
    ..exercises = r.exercises;
  store.saveWorkout(w);
}

/// Regista um treino feito: a partir de [plan], em branco, ou para corrigir
/// um já registado ([log]).
Future<void> editTraining(
  BuildContext context,
  Store store, {
  Workout? plan,
  TrainingLog? log,
}) async {
  final r = await _exercisesDialog(
    context,
    title: log == null ? 'Registar treino' : 'Editar treino',
    nameLabel: 'Treino',
    infoLabel: 'Notas',
    infoHint: 'Ex.: senti-me cansado',
    initialName: log?.name ?? plan?.name ?? '',
    initialInfo: log?.note ?? '',
    day: log?.day ?? dateOnly(DateTime.now()),
    exercises: log?.exercises ?? plan?.exercises ?? const [{}],
  );
  if (r == null) return;
  final l =
      log ??
      TrainingLog(id: newId(), day: r.day!, updatedAt: DateTime.now().toUtc());
  l
    ..day = r.day!
    ..name = r.name
    ..note = r.info
    ..exercises = r.exercises;
  store.saveTrainingLog(l);
}

/// Escolhe o plano que se fez (ou outro treino) e abre o registo.
Future<void> _pickTraining(BuildContext context, Store store) async {
  final plans = store.workouts;
  final i = await showDialog<int>(
    context: context,
    builder: (dialog) => SimpleDialog(
      title: const Text('Que treino fizeste?'),
      children: [
        for (final (i, p) in plans.indexed)
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            onPressed: () => Navigator.pop(dialog, i),
            child: Text(p.name),
          ),
        SimpleDialogOption(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          onPressed: () => Navigator.pop(dialog, -1),
          child: const Text('Outro treino'),
        ),
      ],
    ),
  );
  if (i == null || !context.mounted) return;
  await editTraining(context, store, plan: i < 0 ? null : plans[i]);
}

const _soreLabels = ['', 'leve', 'média', 'forte'];

/// Marca os músculos doridos hoje.
Future<void> editSoreness(BuildContext context, Store store) async {
  final today = dateOnly(DateTime.now());
  final sore = {...soreOn(store.trainingLogs, today)};
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setInner) => AlertDialog(
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Músculos doridos hoje'),
        content: SizedBox(
          width: dialogWidth(dialog, 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Toca para marcar: leve, média, forte, sem dor.'),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in Muscle.values)
                      FilterChip(
                        showCheckmark: false,
                        selected: sore.containsKey(m),
                        selectedColor: Theme.of(dialog)
                            .colorScheme
                            .errorContainer,
                        label: Text(
                          sore.containsKey(m)
                              ? '${m.label}: ${_soreLabels[sore[m]!]}'
                              : m.label,
                        ),
                        onSelected: (_) => setInner(() {
                          final next = ((sore[m] ?? 0) + 1) % 4;
                          next == 0 ? sore.remove(m) : sore[m] = next;
                        }),
                      ),
                  ],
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
  if (ok != true) return;
  final l =
      store.trainingLogs
          .where((l) => l.soreness != null && l.day == today)
          .firstOrNull ??
      TrainingLog(id: newId(), day: today, updatedAt: DateTime.now().toUtc());
  store.saveTrainingLog(l..soreness = sore);
}

/// O que treinar nos próximos dias, com os botões para registar.
class _NextWorkouts extends StatelessWidget {
  const _NextWorkouts({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant, fontSize: 13);
    final today = dateOnly(DateTime.now());
    final plans = store.workouts;
    final logs = store.trainingLogs;
    final sore = soreOn(logs, today);
    final unknown = unknownExercises(plans);
    return Panel(
      title: 'Próximos treinos',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (plans.isEmpty)
            Text('Cria um plano para teres recomendações.', style: muted)
          else
            for (final s in suggestWorkouts(plans, logs, today))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 76,
                      child: Text(switch (daysBetween(today, s.day)) {
                        0 => 'Hoje',
                        1 => 'Amanhã',
                        _ => fmtDateShort(s.day),
                      }, style: TextStyle(color: scheme.primary)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.plan?.name ?? 'Descanso',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(s.reason, style: muted),
                          if (s.avoid.isNotEmpty)
                            Text(
                              'Salta: ${s.avoid.join(', ')}.',
                              style: muted.copyWith(color: scheme.error),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          if (sore.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Dores: ${[for (final e in sore.entries) '${e.key.label} (${_soreLabels[e.value]})'].join(', ')}.',
              ),
            ),
          if (unknown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Não sei que músculos usam: ${unknown.join(', ')}. '
                'Não entram nas contas.',
                style: muted,
              ),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Registar treino'),
                onPressed: () => _pickTraining(context, store),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.healing_outlined),
                label: const Text('Dores'),
                onPressed: () => editSoreness(context, store),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Os últimos treinos feitos.
class _TrainingHistory extends StatelessWidget {
  const _TrainingHistory({required this.store});

  final Store store;

  void _delete(BuildContext context, TrainingLog l) {
    store.deleteTrainingLog(l);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('"${l.name}" eliminado.'),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () => store.restoreTrainingLog(l),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // shortcut: só os últimos 20, juntar "ver mais" se fizerem falta.
    final logs = store.trainingLogs.where((l) => l.soreness == null).take(20);
    if (logs.isEmpty) return const SizedBox.shrink();
    return Panel(
      title: 'Treinos feitos',
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final l in logs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.name),
                subtitle: Text(
                  [
                    fmtDate(l.day),
                    if (l.exercises.length == 1)
                      '1 exercício'
                    else if (l.exercises.isNotEmpty)
                      '${l.exercises.length} exercícios',
                    if (l.note.isNotEmpty) l.note,
                  ].join(' · '),
                ),
                onTap: () => editTraining(context, store, log: l),
                trailing: IconButton(
                  tooltip: 'Eliminar treino',
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () => _delete(context, l),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
