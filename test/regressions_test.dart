// ignore_for_file: deprecated_member_use
import 'package:agenda/models.dart';
import 'package:agenda/screens/body.dart';
import 'package:agenda/screens/event_edit.dart';
import 'package:agenda/screens/fitness.dart';
import 'package:agenda/screens/week_panel.dart';
import 'package:agenda/screens/workspace.dart';
import 'package:agenda/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Erros encontrados na revisão do código: não podem voltar.
Future<Store> open(WidgetTester t) async {
  t.view
    ..physicalSize = const Size(1400, 1600)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await initializeDateFormatting('pt_PT');
  SharedPreferences.setMockInitialValues({});
  return Store(await SharedPreferences.getInstance());
}

Future<void> show(WidgetTester t, Widget w) async {
  await t.pumpWidget(
    MaterialApp(
      locale: const Locale('pt', 'PT'),
      supportedLocales: const [Locale('pt', 'PT')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: w),
    ),
  );
  await t.pumpAndSettle();
}

DateTime now() => DateTime.now().toUtc();

WorkPage page(String text) => WorkPage(
  id: 'p1',
  title: 'Notas',
  blocks: [
    {'id': 'b1', 'type': 'text', 'text': text},
  ],
  updatedAt: now(),
);

void main() {
  testWidgets('página aberta mostra o que mudou noutro dispositivo', (t) async {
    final s = await open(t);
    s.savePage(page('velho'));
    await show(t, WorkspacePage(store: s));
    await t.tap(find.text('Notas'));
    await t.pumpAndSettle();
    // Pôr o cursor no texto não conta como alteração.
    await t.tap(find.text('velho'));
    await t.pump();

    // Como na sincronização: chega um objeto novo.
    s.importData({
      'pages': [page('do telemóvel').toRemote()],
    });
    await t.pumpAndSettle();
    expect(find.text('velho'), findsNothing);
    await t.enterText(find.text('do telemóvel'), 'do telemóvel e do PC');
    await t.pump(const Duration(seconds: 2));
    expect(s.pages.single.blocks.single['text'], 'do telemóvel e do PC');

    // Texto por gravar não é apagado pelo que chega.
    await t.enterText(find.text('do telemóvel e do PC'), 'a escrever');
    s.importData({
      'pages': [page('outra').toRemote()],
    });
    await t.pump();
    expect(find.text('a escrever'), findsOneWidget);
    // Minimizar grava logo.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(s.pages.single.blocks.single['text'], 'a escrever');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('mudar a pasta de uma página fica gravado', (t) async {
    final s = await open(t);
    s.savePage(page('x')..folder = 'ATEC');
    final before = s.pages.single.updatedAt;
    await show(t, WorkspacePage(store: s));
    await t.tap(find.text('Notas'));
    await t.pumpAndSettle();
    await t.tap(find.text('ATEC').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Sem pasta'));
    await t.pumpAndSettle();
    expect(s.pages.single.folder, '');
    expect(s.pages.single.updatedAt.isAfter(before), isTrue);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('segunda pesagem do dia junta-se, e número errado não grava', (
    t,
  ) async {
    final s = await open(t);
    s.saveBodyLog(
      BodyLog(
        id: newId(),
        day: dateOnly(DateTime.now()),
        values: {BodyMetric.weight: 88, BodyMetric.fat: 27},
        note: 'jejum',
        updatedAt: now(),
      ),
    );
    await show(
      t,
      Builder(
        builder: (c) => TextButton(
          onPressed: () => editBodyLog(c, s),
          child: const Text('abrir'),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '87kg');
    await t.pump();
    expect(find.text('Número inválido'), findsOneWidget);
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(s.bodyLogs.single.values[BodyMetric.weight], 88);
    await t.enterText(find.byType(TextField).first, '87');
    await t.pump();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    final b = s.bodyLogs.single;
    expect(b.values, {BodyMetric.weight: 87, BodyMetric.fat: 27});
    expect(b.note, 'jejum');
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('série que acaba antes de começar não se pode guardar', (
    t,
  ) async {
    final s = await open(t);
    final e = Event(
      id: newId(),
      title: 'Aula',
      start: DateTime(2027, 1, 20, 9),
      end: DateTime(2027, 1, 20, 10),
      recurrence: Recurrence(unit: 'week', until: DateTime(2027, 1, 10)),
      updatedAt: now(),
    );
    await show(t, EventEditScreen(store: s, event: e));
    expect(find.textContaining('não tem nenhum dia'), findsOneWidget);
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(s.events, isEmpty);
  });

  // Só apanha o erro num fuso com mudança da hora (TZ=Europe/Lisbon).
  testWidgets('mudar o dia mantém a duração na mudança da hora', (t) async {
    final s = await open(t);
    final e = Event(
      id: newId(),
      title: 'Viagem',
      start: DateTime(2027, 10, 25),
      end: DateTime(2027, 10, 27),
      allDay: true,
      updatedAt: now(),
    );
    s.saveEvent(e);
    await show(t, EventEditScreen(store: s, event: e));
    await t.tap(find.text('30').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(s.events.single.start, DateTime(2027, 10, 30));
    expect(s.events.single.end, DateTime(2027, 11, 1));
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('cópia estragada não altera nada', (t) async {
    final s = await open(t);
    s.savePage(page('atual'));
    expect(
      () => s.importData({
        'pages': [page('da cópia').toRemote()],
        'foods': ['lixo'],
      }),
      throwsA(anything),
    );
    expect(s.pages.single.blocks.single['text'], 'atual');
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('Nutrição mostra os produtos', (t) async {
    final s = await open(t);
    s.saveFood(Food(id: newId(), name: 'Soja', updatedAt: now()));
    await show(t, FitnessPage(store: s));
    await t.tap(find.text('Nutrição'));
    await t.pumpAndSettle();
    expect(find.text('Soja'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('no telemóvel: botões do evento numa linha e sem a semana', (
    t,
  ) async {
    final s = await open(t);
    final e = Event(
      id: newId(),
      title: 'Aula',
      start: DateTime(2027, 1, 20, 9),
      end: DateTime(2027, 1, 20, 10),
      updatedAt: now(),
    );
    await show(t, EventEditScreen(store: s, event: e));
    expect(find.byType(WeekPanel), findsOneWidget);

    t.view.physicalSize = const Size(320, 700);
    await t.pumpAndSettle();
    expect(find.byType(WeekPanel), findsNothing);
    final y = t.getCenter(find.text('Eliminar')).dy;
    expect(t.getCenter(find.text('Cancelar')).dy, y);
    expect(t.getCenter(find.text('Guardar')).dy, y);
  });
}
