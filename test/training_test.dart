// ignore_for_file: deprecated_member_use
import 'package:agenda/models.dart';
import 'package:agenda/screens/fitness.dart';
import 'package:agenda/store.dart';
import 'package:agenda/training.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime.utc(2026, 12, 1);
final monday = DateTime(2027, 1, 4);

DateTime day(int n) => DateTime(2027, 1, 4 + n);

Workout plan(int position, String name, List<String> exercises) => Workout(
  id: name,
  name: name,
  position: position,
  exercises: [
    for (final e in exercises) {'name': e, 'weight': ''},
  ],
  updatedAt: now,
);

/// Os planos de supabase/treinos.sql.
final plans = [
  plan(0, 'Upper Body', [
    'Machine Chest Press',
    'Machine Bar Pull Down',
    'Machine Unilateral Row',
    'DB Shoulder Press',
    'DB Inclined Chest Press',
    'DB Chest Fly',
    'DB Lateral Raises',
    'DB Bicep Curl',
    'DB Hammer Curl',
    'DB Tricep Extension',
  ]),
  plan(1, 'Lower Body', [
    'DB Deadlift',
    'Machine Hip Thrust',
    'DB Bulgarian Squat',
    'DB Front and Lat Lunges',
    'Machine Leg Press',
    'Machine Leg Curl',
    'Machine Calf Press',
    'Machine Leg Extension',
  ]),
  plan(2, 'Core', [
    'Push Ups',
    'Leg Raises',
    'Plank',
    'Bycicle Crunch',
    'Mountain Climbers',
    'Sit Ups',
  ]),
  plan(3, 'Mobility', [
    'Foot Stretching',
    'Child & Dog Pose',
    'Best Stretch',
    'Hip Stretch',
    'Adductor Stretch',
    'Kickbacks',
    'Quadril Rotation',
    'Hip Elevation',
    'Knee Hugging',
    '90/90',
    'Squat',
  ]),
  plan(4, 'Foot Strength', [
    'Unilat. Balance',
    'Calf Risers',
    'Lunge Calf Raise',
    'Toe Walks',
  ]),
];

TrainingLog did(String name, DateTime day) => TrainingLog(
  id: '$name$day',
  day: day,
  name: name,
  exercises: plans.firstWhere((p) => p.name == name).exercises,
  updatedAt: now,
);

TrainingLog sore(Map<Muscle, int> s, DateTime day) =>
    TrainingLog(id: 'dor$day', day: day, soreness: s, updatedAt: now);

List<String?> names(List<Suggestion> s) => [for (final x in s) x.plan?.name];

void main() {
  test('conhece os músculos de todos os exercícios dos planos', () {
    expect(unknownExercises(plans), isEmpty);
    expect(musclesOf('DB Tricep Extension'), {Muscle.triceps});
    expect(musclesOf('Machine Leg Curl'), {Muscle.hamstrings});
    expect(musclesOf('Machine Calf Press'), {Muscle.calves});
    expect(musclesOf('DB Lateral Raises'), {Muscle.shoulders});
    expect(musclesOf('Elevação de pernas'), {Muscle.core});
    expect(musclesOf('Hip Stretch'), isEmpty);
    expect(musclesOf('Xpto'), isNull);
  });

  test('sem registos: roda os planos, e nunca começa pela mobilidade', () {
    final s = suggestWorkouts(plans, [], monday);
    expect(names(s), ['Upper Body', 'Lower Body', 'Core']);
    expect(s.first.day, monday);
  });

  test('não repete músculos no dia seguinte e diz o que saltar', () {
    final only = [plans[0], plans[2]];
    final s = suggestWorkouts(only, [did('Upper Body', monday)], monday);
    // Hoje já treinou: começa amanhã. As flexões usam o peito de ontem.
    expect(s.first.day, day(1));
    expect(s.first.plan?.name, 'Core');
    expect(s.first.avoid, ['Push Ups']);
    expect(s[1].plan?.name, 'Upper Body');
  });

  test('dores fortes nas pernas adiam o Lower Body', () {
    final legs = sore({Muscle.quads: 3, Muscle.glutes: 3}, monday);
    final s = suggestWorkouts([plans[1], plans[3]], [legs], monday, days: 4);
    expect(names(s), ['Mobility', 'Mobility', 'Mobility', 'Lower Body']);
    // Marcar que já não dói volta a libertar.
    expect(
      names(
        suggestWorkouts([plans[1]], [sore({}, day(1)), legs], day(1), days: 1),
      ),
      ['Lower Body'],
    );
  });

  test('três dias seguidos de treino pedem recuperação', () {
    final logs = [
      did('Core', day(2)),
      did('Lower Body', day(1)),
      did('Upper Body', monday),
    ];
    expect(names(suggestWorkouts(plans, logs, day(3), days: 1)), ['Mobility']);
    expect(
      suggestWorkouts([plans[0]], logs, day(3), days: 1).single.plan,
      isNull,
    );
  });

  testWidgets('registar treino e dores, e ficam guardados', (t) async {
    t.view
      ..physicalSize = const Size(360, 1600)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await initializeDateFormatting('pt_PT');
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final s = Store(prefs);
    s.saveWorkout(plan(0, 'Upper Body', ['Chest Press', 'Row']));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FitnessPage(store: s)),
      ),
    );
    await t.tap(find.text('Registar treino'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(SimpleDialogOption, 'Upper Body'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Retirar exercício').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    // O plano fica como estava.
    expect(s.workouts.single.exercises, hasLength(2));
    expect(find.text('Treinos feitos'), findsOneWidget);
    expect(find.text('Hoje'), findsNothing);

    await t.tap(find.text('Dores'));
    await t.pumpAndSettle();
    await t.tap(find.text('Peito'));
    await t.pump();
    await t.tap(find.text('Peito: leve'));
    await t.pump();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Dores: Peito (média)'), findsOneWidget);

    await s.flush();
    final again = Store(prefs).trainingLogs;
    expect(again, hasLength(2));
    final sore = again.singleWhere((l) => l.soreness != null);
    expect(sore.soreness, {Muscle.chest: 2});
    final done = again.singleWhere((l) => l.soreness == null);
    expect(done.exercises.single['name'], 'Chest Press');
    await t.pump(const Duration(seconds: 1));
  });
}
