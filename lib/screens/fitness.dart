// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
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

/// Janela para criar ou editar um plano de treino.
Future<void> editWorkout(
  BuildContext context,
  Store store, {
  Workout? workout,
}) async {
  // Sem dispose: a janela ainda os usa enquanto se fecha.
  final name = TextEditingController(text: workout?.name ?? '');
  final info = TextEditingController(text: workout?.info ?? '');
  ({TextEditingController name, TextEditingController weight}) row([
    Map<String, dynamic> e = const {},
  ]) => (
    name: TextEditingController(text: e['name'] as String? ?? ''),
    weight: TextEditingController(text: e['weight'] as String? ?? ''),
  );

  final rows = [
    if (workout == null) row() else for (final e in workout.exercises) row(e),
  ];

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
        title: Text(workout == null ? 'Novo plano' : 'Editar plano'),
        content: SizedBox(
          width: dialogWidth(dialog, 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                TextField(
                  controller: name,
                  autofocus: workout == null,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setInner(() {}),
                  decoration: field('Plano', 'Ex.: Upper Body'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: info,
                  textInputAction: TextInputAction.next,
                  decoration: field('Séries', 'Ex.: 3 sets / 10 reps'),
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
  if (ok == true) {
    final all = store.workouts;
    final w =
        workout ??
        Workout(
          id: newId(),
          position: all.isEmpty ? 0 : all.last.position + 1,
          updatedAt: DateTime.now().toUtc(),
        );
    w
      ..name = name.text.trim()
      ..info = info.text.trim()
      ..exercises = [
        for (final r in rows)
          if (r.name.text.trim().isNotEmpty)
            {'name': r.name.text.trim(), 'weight': r.weight.text.trim()},
      ];
    store.saveWorkout(w);
  }
}
