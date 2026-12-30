import 'models.dart';

/// Recomendação de treinos por regras: que músculos cada exercício usa,
/// quanto tempo precisam de descanso e onde há dores.

/// Palavras do nome do exercício (sem acentos) e os músculos que usa. Ganha
/// a primeira linha que servir; uma lista vazia é mobilidade, sem carga.
/// shortcut: só conhece estas palavras (a página avisa das que faltam),
/// deixar escolher os músculos no plano se faltarem muitas.
final _rules = <(RegExp, Set<Muscle>)>[
  for (final (words, muscles) in const [
    (
      r'stretch|along|\bpose\b|rotation|rotac|hugging|hip elevation|90/90|mobil',
      <Muscle>{},
    ),
    (r'calf|calves|gemeo|\btoes?\b|balance|equilibrio', {Muscle.calves}),
    (r'leg curl|hamstring|isquio|flexora', {Muscle.hamstrings}),
    (
      r'deadlift|peso morto|romanian|good morning',
      {Muscle.hamstrings, Muscle.glutes},
    ),
    (r'leg extension|extensora', {Muscle.quads}),
    (
      r'leg press|prensa|squat|agacha|lunge|afundo|step up',
      {Muscle.quads, Muscle.glutes},
    ),
    (r'leg raise|elevacao de pernas', {Muscle.core}),
    (
      r'crunch|sit ?up|plank|prancha|abdom|climber|russian twist|hollow',
      {Muscle.core},
    ),
    (r'tricep|\bdips?\b|push ?down', {Muscle.triceps}),
    (r'hip thrust|glut|kickback|abduc', {Muscle.glutes}),
    (r'bicep|curl|rosca', {Muscle.biceps}),
    (r'lateral|front raise|face pull|reverse fly', {Muscle.shoulders}),
    (
      r'shoulder|ombro|militar|overhead press',
      {Muscle.shoulders, Muscle.triceps},
    ),
    (r'\bfly\b|flyes|crossover|peck', {Muscle.chest}),
    (
      r'chest|peito|supino|bench press|push ?up|flex[ao]',
      {Muscle.chest, Muscle.triceps},
    ),
    (
      r'\brows?\b|remada|pull ?down|pull ?up|chin ?up|puxada|costas',
      {Muscle.back, Muscle.biceps},
    ),
    (
      r'\bcorrida|\brun(ning)?\b',
      {Muscle.quads, Muscle.hamstrings, Muscle.calves},
    ),
  ])
    (RegExp(words), muscles),
];

/// Músculos de um exercício; vazio se for mobilidade, `null` se não se sabe.
Set<Muscle>? musclesOf(String exercise) {
  final name = normalizeText(exercise);
  for (final (words, muscles) in _rules) {
    if (words.hasMatch(name)) return muscles;
  }
  return null;
}

List<String> _names(List<Map<String, dynamic>> exercises) => [
  for (final e in exercises) e['name'] as String? ?? '',
];

/// Sobretudo mobilidade: não cansa os músculos.
bool _isLight(List<String> exercises) =>
    exercises.where((e) => musclesOf(e)?.isEmpty ?? false).length * 2 >
    exercises.length;

Set<Muscle> _worked(List<String> exercises) =>
    _isLight(exercises) ? {} : {for (final e in exercises) ...?musclesOf(e)};

/// Exercícios dos planos que não se sabe que músculos usam.
List<String> unknownExercises(List<Workout> plans) => {
  for (final p in plans)
    for (final e in _names(p.exercises))
      if (musclesOf(e) == null) e,
}.toList();

/// Dores que ainda contam em [day], da última vez que foram marcadas: uma
/// dor leve conta nesse dia, uma média dois dias e uma forte três.
Map<Muscle, int> soreOn(List<TrainingLog> logs, DateTime day) {
  for (final l in logs) {
    final sore = l.soreness;
    if (sore == null || l.day.isAfter(day)) continue;
    final age = daysBetween(l.day, day);
    return {
      for (final e in sore.entries)
        if (age < e.value) e.key: e.value,
    };
  }
  return {};
}

/// O treino recomendado para um dia. Sem [plan], é dia de descanso.
class Suggestion {
  const Suggestion(this.day, this.plan, this.reason, [this.avoid = const []]);

  final DateTime day;
  final Workout? plan;
  final String reason;

  /// Exercícios do plano a saltar nesse dia.
  final List<String> avoid;
}

/// Recomenda os próximos [days] dias, a partir de hoje (ou de amanhã, se
/// hoje já houve treino). [logs] vem do mais recente para o mais antigo.
List<Suggestion> suggestWorkouts(
  List<Workout> plans,
  List<TrainingLog> logs,
  DateTime today, {
  int days = 3,
}) {
  today = dateOnly(today);
  final lastWorked = <Muscle, DateTime>{};
  final lastDone = <String, DateTime>{};
  final loaded = <DateTime>{};
  var trainedToday = false;

  void done(String name, List<String> exercises, DateTime day) {
    void latest<K>(Map<K, DateTime> map, K key) {
      final old = map[key];
      if (old == null || day.isAfter(old)) map[key] = day;
    }

    latest(lastDone, normalizeText(name));
    if (_isLight(exercises)) return;
    loaded.add(day);
    for (final m in _worked(exercises)) {
      latest(lastWorked, m);
    }
  }

  for (final l in logs) {
    if (l.soreness != null || l.day.isAfter(today)) continue;
    final names = _names(l.exercises);
    done(l.name, names.isEmpty ? [l.name] : names, l.day);
    trainedToday |= l.day == today;
  }

  final out = <Suggestion>[];
  for (var i = 0; i < days; i++) {
    final day = DateTime(
      today.year,
      today.month,
      today.day + i + (trainedToday ? 1 : 0),
    );
    final sore = soreOn(logs, day);
    bool resting(Muscle m) {
      final last = lastWorked[m];
      return sore.containsKey(m) ||
          last != null && daysBetween(last, day) < m.restDays;
    }

    List<String> blocked(Workout p) => [
      for (final e in _names(p.exercises))
        if (musclesOf(e)?.any(resting) ?? false) e,
    ];

    // O que não se faz há mais tempo primeiro; o que nunca se fez, antes.
    List<Workout> oldestFirst(Iterable<Workout> list) {
      final never = DateTime(0);
      DateTime when(Workout p) => lastDone[normalizeText(p.name)] ?? never;
      return list.toList()..sort((a, b) {
        final c = when(a).compareTo(when(b));
        return c != 0 ? c : a.position - b.position;
      });
    }

    final threeInARow = [
      1,
      2,
      3,
    ].every((n) => loaded.contains(DateTime(day.year, day.month, day.day - n)));
    // Serve se só for preciso saltar até um terço dos exercícios.
    final ready = threeInARow
        ? <Workout>[]
        : oldestFirst(
            plans.where(
              (p) =>
                  _worked(_names(p.exercises)).isNotEmpty &&
                  blocked(p).length * 3 <= p.exercises.length,
            ),
          );
    if (ready.isNotEmpty) {
      final plan = ready.first;
      final last = lastDone[normalizeText(plan.name)];
      final avoid = blocked(plan);
      final ago = last == null ? 0 : daysBetween(last, day);
      out.add(
        Suggestion(
          day,
          plan,
          last == null
              ? 'Ainda não registaste este plano.'
              : 'Último há $ago ${ago == 1 ? 'dia' : 'dias'}.',
          avoid,
        ),
      );
      done(plan.name, [
        for (final e in _names(plan.exercises))
          if (!avoid.contains(e)) e,
      ], day);
    } else {
      final light = oldestFirst(
        plans.where((p) => _isLight(_names(p.exercises))),
      ).firstOrNull;
      out.add(
        Suggestion(
          day,
          light,
          threeInARow
              ? 'Três dias seguidos de treino: recupera.'
              : 'Os músculos dos outros planos ainda estão a recuperar.',
        ),
      );
      if (light != null) done(light.name, _names(light.exercises), day);
    }
  }
  return out;
}
