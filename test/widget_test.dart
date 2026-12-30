// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:agenda/holidays.dart';
import 'package:agenda/models.dart';
import 'package:agenda/reminders.dart';
import 'package:agenda/screens/fitness.dart';
import 'package:agenda/screens/common.dart'
    show trailingEmoji, withTrailingEmoji;
import 'package:agenda/settings.dart';
import 'package:agenda/store.dart';
import 'package:agenda/task_sections.dart';
import 'package:agenda/updates.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servidor em memória partilhado por vários "dispositivos".
class FakeRemote implements Remote {
  final tables = <String, Map<String, Map<String, dynamic>>>{};
  bool offline = false;

  @override
  Future<List<Map<String, dynamic>>> fetchAll(String table) async {
    if (offline) throw Exception('offline');
    fullFetches++;
    return (tables[table] ?? {}).values.map((r) => {...r}).toList();
  }

  int fullFetches = 0;
  int partialFetches = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchSince(
    String table,
    DateTime since,
  ) async {
    if (offline) throw Exception('offline');
    partialFetches++;
    return (tables[table] ?? {}).values
        .where((r) => DateTime.parse(r['updated_at'] as String).isAfter(since))
        .map((r) => {...r})
        .toList();
  }

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows) async {
    if (offline) throw Exception('offline');
    final t = tables.putIfAbsent(table, () => {});
    for (final r in rows) {
      t[r['id'] as String] = {...r};
    }
  }

  @override
  Future<void> purge(String table, DateTime before) async {
    tables[table]?.removeWhere((_, r) {
      final d = r['deleted_at'] as String?;
      return d != null && DateTime.parse(d).isBefore(before);
    });
  }
}

Future<Store> device(Remote? remote) async {
  SharedPreferences.setMockInitialValues({});
  final s = Store(await SharedPreferences.getInstance());
  if (remote != null) {
    s.remote = remote;
    await settle(s);
  }
  return s;
}

/// Espera que as sincronizações em curso terminem.
Future<void> settle(Store s) => s.whenIdle();

Task task(String title) =>
    Task(id: newId(), title: title, updatedAt: DateTime.now().toUtc());

void main() {
  dragTests();
  recurrenceTests();
  taskFlagTests();
  syncEfficiencyTests();
  suggestionTests();
  holidayTests();
  updateTests();
  workspaceTests();
  backupTests();
  doneTaskTests();
  taskLinkTests();
  reminderTests();
  colorMigrationTests();
  fitnessTests();
  test('emoji no fim do nome', () {
    expect(withTrailingEmoji('Ginásio', '💪'), 'Ginásio 💪');
    expect(withTrailingEmoji('Ginásio 💪', '🦵'), 'Ginásio 🦵');
    expect(withTrailingEmoji('Ginásio 💪', null), 'Ginásio');
    expect(trailingEmoji('Jantar Nena ❤️'), '❤️');
    expect(trailingEmoji('ATEC'), isNull);
  });
  test('alterações propagam-se entre dispositivos', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);

    final t = task('Comprar pão');
    pc.saveTask(t);
    pc.saveEvent(
      Event(
        id: newId(),
        title: 'Dentista',
        start: DateTime(2026, 11, 20, 10),
        end: DateTime(2026, 11, 20, 11),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    await settle(pc);
    await phone.sync();

    expect(phone.tasks.single.title, 'Comprar pão');
    expect(phone.eventsOn(DateTime(2026, 11, 20)).single.title, 'Dentista');
    expect(phone.events.single.start, DateTime(2026, 11, 20, 10));

    // Concluir no telemóvel reflete-se no PC.
    phone.toggleTask(phone.tasks.single);
    await settle(phone);
    await pc.sync();
    expect(pc.tasks.single.done, isTrue);

    // Eliminar no PC remove no telemóvel.
    pc.deleteTask(pc.tasks.single);
    await settle(pc);
    await phone.sync();
    expect(phone.tasks, isEmpty);
  });

  test('offline: guarda localmente e envia quando há rede', () async {
    final server = FakeRemote()..offline = true;
    final phone = await device(server);
    phone.saveTask(task('Offline'));
    await settle(phone);
    expect(phone.status, SyncStatus.error);
    expect(phone.pendingChanges, 2); // a tarefa + a coluna "Corridas"
    expect(phone.tasks, hasLength(1));

    server.offline = false;
    await phone.sync();
    expect(phone.status, SyncStatus.synced);
    expect(phone.pendingChanges, 0);
    expect(server.tables['tasks'], hasLength(1));
  });

  test('conflito: ganha a alteração mais recente', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    pc.saveTask(task('Original'));
    await settle(pc);
    await phone.sync();

    server.offline = true;
    phone.saveTask(phone.tasks.single..title = 'Do telemóvel');
    await settle(phone);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    server.offline = false;
    pc.saveTask(pc.tasks.single..title = 'Do PC (mais recente)');
    await settle(pc);

    await phone.sync();
    await pc.sync();
    expect(phone.tasks.single.title, 'Do PC (mais recente)');
    expect(pc.tasks.single.title, 'Do PC (mais recente)');
    expect(phone.pendingChanges, 0);
  });

  test('evento de dia inteiro mantém a data e cobre vários dias', () {
    final e = Event(
      id: newId(),
      title: 'Férias',
      start: DateTime(2026, 8, 1),
      end: DateTime(2026, 8, 3),
      allDay: true,
      updatedAt: DateTime.now().toUtc(),
    );
    final back = Event.fromJson(e.toRemote());
    expect(back.start, DateTime(2026, 8, 1));
    expect(back.end, DateTime(2026, 8, 3));
    expect(back.occursOn(DateTime(2026, 8, 2, 15)), isTrue);
    expect(back.occursOn(DateTime(2026, 8, 4)), isFalse);
    expect(back.occursOn(DateTime(2026, 7, 31)), isFalse);
  });

  test('dados locais sobrevivem a reiniciar a app', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final a = Store(prefs)..saveTask(task('Persistente'));
    await a.flush();
    expect(a.tasks, hasLength(1));
    final b = Store(prefs);
    expect(b.tasks.single.title, 'Persistente');
    expect(b.pendingChanges, 2); // a tarefa + a coluna "Corridas"
  });
}

// Arrastar um evento no calendário: mover ou copiar.
void dragTests() {
  Event sample() => Event(
    id: newId(),
    title: 'Reunião',
    start: DateTime(2026, 11, 30, 10),
    end: DateTime(2026, 11, 30, 11, 30),
    color: 2,
    updatedAt: DateTime.now().toUtc(),
  );

  test('mover evento muda o dia e mantém a hora', () async {
    final s = await device(null);
    final e = sample();
    s.saveEvent(e);
    s.shiftEvent(e, 2);
    expect(s.events.single.id, e.id);
    expect(s.events.single.start, DateTime(2026, 12, 2, 10));
    expect(s.events.single.end, DateTime(2026, 12, 2, 11, 30));
    expect(s.eventsOn(DateTime(2026, 11, 30)), isEmpty);
  });

  test('copiar evento mantém o original', () async {
    final s = await device(null);
    final e = sample();
    s.saveEvent(e);
    s.shiftEvent(e, -3, copy: true);
    expect(s.events, hasLength(2));
    expect(s.eventsOn(DateTime(2026, 11, 30)).single.id, e.id);
    final copy = s.eventsOn(DateTime(2026, 11, 27)).single;
    expect(copy.id, isNot(e.id));
    expect(copy.title, 'Reunião');
    expect(copy.color, 2);
  });
}

// Eventos repetidos.
void recurrenceTests() {
  Event weekly(Recurrence r, {DateTime? start}) => Event(
    id: newId(),
    title: 'Ginásio',
    start: start ?? DateTime(2026, 11, 16, 7, 30), // segunda-feira
    end: (start ?? DateTime(2026, 11, 16, 7, 30)).add(const Duration(hours: 1)),
    recurrence: r,
    updatedAt: DateTime.now().toUtc(),
  );

  test('semanal em dias escolhidos, a cada 2 semanas', () {
    final e = weekly(
      const Recurrence(unit: 'week', interval: 2, weekdays: {1, 3, 5}),
    );
    expect(e.occursOn(DateTime(2026, 11, 16)), isTrue); // seg
    expect(e.occursOn(DateTime(2026, 11, 17)), isFalse); // ter
    expect(e.occursOn(DateTime(2026, 11, 18)), isTrue); // qua
    expect(e.occursOn(DateTime(2026, 11, 20)), isTrue); // sex
    expect(e.occursOn(DateTime(2026, 11, 23)), isFalse); // semana seguinte
    expect(e.occursOn(DateTime(2026, 11, 30)), isTrue); // 2 semanas depois
    expect(e.occursOn(DateTime(2026, 11, 9)), isFalse); // antes do início
  });

  test('termina após N vezes ou numa data', () {
    final byCount = weekly(
      const Recurrence(unit: 'week', weekdays: {1, 3}, count: 3),
    );
    expect(byCount.occursOn(DateTime(2026, 11, 16)), isTrue); // 1.ª
    expect(byCount.occursOn(DateTime(2026, 11, 18)), isTrue); // 2.ª
    expect(byCount.occursOn(DateTime(2026, 11, 23)), isTrue); // 3.ª
    expect(byCount.occursOn(DateTime(2026, 11, 25)), isFalse);

    final byDate = weekly(
      Recurrence(unit: 'day', interval: 2, until: DateTime(2026, 11, 20)),
    );
    expect(byDate.occursOn(DateTime(2026, 11, 18)), isTrue);
    expect(byDate.occursOn(DateTime(2026, 11, 19)), isFalse);
    expect(byDate.occursOn(DateTime(2026, 11, 20)), isTrue);
    expect(byDate.occursOn(DateTime(2026, 11, 22)), isFalse);
  });

  test('mensal e anual', () {
    final monthly = weekly(
      const Recurrence(unit: 'month'),
      start: DateTime(2026, 1, 29, 9),
    );
    expect(monthly.occursOn(DateTime(2026, 3, 29)), isTrue);
    expect(monthly.occursOn(DateTime(2026, 3, 28)), isFalse);
    final yearly = weekly(
      const Recurrence(unit: 'year'),
      start: DateTime(2026, 12, 10),
    );
    expect(yearly.occursOn(DateTime(2028, 12, 10)), isTrue);
    expect(yearly.occursOn(DateTime(2028, 12, 11)), isFalse);
  });

  test('a repetição sobrevive à sincronização', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    pc.saveEvent(
      weekly(const Recurrence(unit: 'week', weekdays: {2, 4}, count: 8)),
    );
    await settle(pc);
    await phone.sync();
    final r = phone.events.single.recurrence!;
    expect(r.unit, 'week');
    expect(r.weekdays, {2, 4});
    expect(r.count, 8);
    expect(phone.eventsOn(DateTime(2026, 11, 19)), hasLength(1)); // quinta
    expect(phone.eventsOn(DateTime(2026, 11, 20)), isEmpty);
  });

  test('mover ou copiar só afeta a ocorrência desse dia', () async {
    final s = await device(null);
    final e = weekly(const Recurrence(unit: 'week', weekdays: {1}));
    s.saveEvent(e);
    // Copiar a ocorrência de 30 nov para 2 dez.
    s.shiftEvent(e, 2, copy: true, from: DateTime(2026, 11, 30));
    expect(s.eventsOn(DateTime(2026, 12, 2)).single.recurrence, isNull);
    expect(s.eventsOn(DateTime(2026, 11, 30)).single.id, e.id);
    // Mover a ocorrência de 23 nov para dia 24.
    s.shiftEvent(e, 1, from: DateTime(2026, 11, 23));
    expect(s.eventsOn(DateTime(2026, 11, 23)), isEmpty);
    final moved = s.eventsOn(DateTime(2026, 11, 24)).single;
    expect(moved.id, isNot(e.id));
    expect(moved.start, DateTime(2026, 11, 24, 7, 30));
    // O resto da série fica igual.
    expect(s.eventsOn(DateTime(2026, 11, 16)).single.id, e.id);
    expect(s.eventsOn(DateTime(2026, 12, 7)).single.id, e.id);
  });

  test('ocorrência retirada sincroniza e conta para o total', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    final e = weekly(const Recurrence(unit: 'week', weekdays: {1}, count: 3));
    pc.saveEvent(e);
    pc.excludeOccurrence(e, DateTime(2026, 11, 23));
    await settle(pc);
    await phone.sync();
    final p = phone.events.single;
    expect(p.occursOn(DateTime(2026, 11, 16)), isTrue);
    expect(p.occursOn(DateTime(2026, 11, 23)), isFalse);
    expect(p.occursOn(DateTime(2026, 11, 30)), isTrue);
    expect(p.occursOn(DateTime(2026, 12, 7)), isFalse);
    expect(p.nextOccurrence(DateTime(2026, 11, 17)), DateTime(2026, 11, 30));
  });

  test('colunas de Eventos: Corridas existe e sincroniza', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    expect(pc.categories.single.id, EventColumn.corridasId);
    final race = Event(
      id: newId(),
      title: 'Meia Maratona dos Descobrimentos',
      start: DateTime(2026, 11, 29, 10),
      end: DateTime(2026, 11, 29, 12),
      category: EventColumn.corridasId,
      updatedAt: DateTime.now().toUtc(),
    );
    pc.saveEvent(race);
    pc.addCategory('Viagens');
    await settle(pc);
    await phone.sync();
    expect(phone.categories.map((c) => c.name), ['Corridas', 'Viagens']);
    expect(phone.events.single.category, EventColumn.corridasId);
    expect(server.tables['categories'], hasLength(2));
  });
}

void taskFlagTests() {
  test('futura, ativa e data de criação sincronizam', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    final created = DateTime.utc(2026, 11, 1, 9);
    final t = Task(
      id: newId(),
      title: 'Renovar passaporte',
      createdAt: created,
      updatedAt: DateTime.now().toUtc(),
    );
    pc.saveTask(t);
    pc.toggleActive(t);
    pc.toggleFuture(t); // marcar futura desmarca ativa
    await settle(pc);
    await phone.sync();
    final p = phone.tasks.single;
    expect(p.future, isTrue);
    expect(p.active, isFalse);
    expect(p.createdAt, created);
    expect(p.due, isNull);
  });
}

void syncEfficiencyTests() {
  test('depois da primeira, a sincronização só pede o que mudou', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    final fullBefore = server.fullFetches;
    pc.saveTask(task('Nova'));
    await settle(pc);
    await phone.sync();
    expect(phone.tasks.single.title, 'Nova');
    expect(server.fullFetches, fullBefore); // nada de descarregar tudo
    expect(server.partialFetches, greaterThan(0));
    // Forçar uma sincronização completa continua a funcionar.
    await phone.sync(full: true);
    expect(server.fullFetches, greaterThan(fullBefore));
  });

  test('várias alterações seguidas dão um só envio', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final before = server.partialFetches + server.fullFetches;
    for (var i = 0; i < 5; i++) {
      pc.saveTask(task('T$i'));
    }
    await settle(pc);
    // Uma sincronização = 8 tabelas.
    expect(server.partialFetches + server.fullFetches - before, 8);
    expect(server.tables['tasks'], hasLength(5));
  });
}

void suggestionTests() {
  test('sugestões de títulos: recentes, sem acentos, sem repetidos', () async {
    final s = await device(null);
    Event ev(String title, DateTime start) => Event(
      id: newId(),
      title: title,
      start: start,
      end: start.add(const Duration(hours: 1)),
      updatedAt: DateTime.now().toUtc(),
    );
    final now = DateTime.now();
    s.saveEvent(ev('Ginásio 💪', now.subtract(const Duration(days: 3))));
    s.saveEvent(ev('Ginásio 💪', now.subtract(const Duration(days: 1))));
    s.saveEvent(ev('Jantar Nena', now.subtract(const Duration(days: 2))));
    s.saveEvent(ev('Reunião Ginásio', now.subtract(const Duration(days: 5))));
    s.saveEvent(ev('Gin muito no futuro', now.add(const Duration(days: 400))));
    s.saveEvent(ev('Ginástica antiga', now.subtract(const Duration(days: 90))));
    final r = s.suggestTitles('gina');
    expect(r.map((e) => e.title), ['Ginásio 💪', 'Reunião Ginásio']);
    expect(r.first.start.day, now.subtract(const Duration(days: 1)).day);
    expect(s.suggestTitles(''), isEmpty);
    expect(s.suggestTitles('jan').single.title, 'Jantar Nena');
  });
}

void holidayTests() {
  test('feriados de Portugal: Páscoa e datas móveis', () {
    expect(easter(2026), DateTime(2026, 4, 5));
    expect(easter(2027), DateTime(2027, 3, 28));
    final h = portugueseHolidays(2026);
    expect(h[DateTime(2026, 4, 3)], 'Sexta-feira Santa');
    expect(h[DateTime(2026, 6, 4)], 'Corpo de Deus');
    expect(h[DateTime(2026, 2, 17)], 'Carnaval');
    expect(h[DateTime(2026, 4, 25)], 'Dia da Liberdade');
    expect(h, hasLength(14));
    // Datas móveis certas em cada ano (Sexta-feira Santa e Corpo de Deus).
    expect(
      portugueseHolidays(2027)[DateTime(2027, 3, 26)],
      'Sexta-feira Santa',
    );
    expect(portugueseHolidays(2027)[DateTime(2027, 5, 27)], 'Corpo de Deus');
    expect(easter(2028), DateTime(2028, 4, 16));
    expect(
      portugueseHolidays(2028)[DateTime(2028, 4, 14)],
      'Sexta-feira Santa',
    );
    expect(portugueseHolidays(2028)[DateTime(2028, 6, 15)], 'Corpo de Deus');
  });

  test('feriado aparece no dia, verde escuro, sem duplicar', () async {
    final s = await device(null);
    final day = DateTime(2026, 12, 8);
    final h = s.eventsOn(day).single;
    expect(h.isHoliday, isTrue);
    expect(h.title, 'Imaculada Conceição');
    expect(h.color, holidayColor);
    expect(s.events, isEmpty); // não é gravado
    // Se já houver um evento com o mesmo nome, aparece só o feriado.
    s.saveEvent(
      Event(
        id: newId(),
        title: 'Dia de Natal',
        start: DateTime(2026, 12, 25),
        end: DateTime(2026, 12, 25),
        allDay: true,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    expect(s.eventsOn(DateTime(2026, 12, 25)).single.isHoliday, isTrue);
  });

  test('eliminar e anular', () async {
    final s = await device(null);
    final e = Event(
      id: newId(),
      title: 'Reunião',
      start: DateTime(2026, 11, 20, 10),
      end: DateTime(2026, 11, 20, 11),
      updatedAt: DateTime.now().toUtc(),
    );
    s.saveEvent(e);
    s.deleteEvent(e);
    expect(s.events, isEmpty);
    s.restoreEvent(e);
    expect(s.events.single.id, e.id);
  });
}

void updateTests() {
  test('comparar versões', () {
    expect(compareVersions('1.0.10', '1.0.9'), greaterThan(0));
    expect(compareVersions('v1.0.14', '1.0.14'), 0);
    expect(compareVersions('1.0.14', '1.1.0'), lessThan(0));
    expect(compareVersions('1.0.15', '1.0.14+14'), greaterThan(0));
  });
}

void workspaceTests() {
  test('páginas do Workspace sincronizam com blocos e tabelas', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    final page = WorkPage(
      id: newId(),
      title: 'Erasmus',
      folder: 'ATEC',
      color: 2,
      blocks: [
        {'id': newId(), 'type': 'h1', 'text': 'Calendário'},
        {
          'id': newId(),
          'type': 'table',
          'rows': [
            ['Turmas', 'Início'],
            ['TEAI + ARMI', '01 Fev'],
          ],
        },
        {'id': newId(), 'type': 'todo', 'text': 'Enviar mail', 'checked': true},
      ],
      updatedAt: DateTime.now().toUtc(),
    );
    pc.savePage(page);
    await settle(pc);
    await phone.sync();
    final p = phone.pages.single;
    expect(p.title, 'Erasmus');
    expect(p.folder, 'ATEC');
    expect((p.blocks[1]['rows'] as List)[1], ['TEAI + ARMI', '01 Fev']);
    expect(p.blocks[2]['checked'], isTrue);
    phone.renameFolder('ATEC', 'ATEC 2026');
    await settle(phone);
    await pc.sync();
    expect(pc.pages.single.folder, 'ATEC 2026');
  });
}

void backupTests() {
  test('cópia de segurança: exportar e repor', () async {
    final s = await device(null);
    final t = task('Pagar seguro');
    s.saveTask(t);
    Event at(String title, DateTime d) => Event(
      id: newId(),
      title: title,
      start: d,
      end: d,
      allDay: true,
      updatedAt: DateTime.now().toUtc(),
    );
    final now = DateTime.now();
    s.saveEvent(at('Recente', now.subtract(const Duration(days: 300))));
    s.saveEvent(at('Muito antigo', DateTime(now.year - 3, 1, 1)));
    s.saveEvent(at('Muito longe', DateTime(now.year + 3, 1, 1)));
    final data = jsonDecode(jsonEncode(s.exportData())) as Map<String, dynamic>;
    s.deleteTask(t);
    expect(s.tasks, isEmpty);
    s.importData(data);
    expect(s.tasks.single.title, 'Pagar seguro');
    final titles = [for (final e in data['events'] as List) e['title']];
    expect(titles, ['Recente']); // só ±2 anos
    expect(s.pendingChanges, greaterThan(0)); // vai para o servidor
  });
}

void doneTaskTests() {
  test('tarefas concluídas são eliminadas ao arrancar', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final a = Store(prefs);
    a.saveTask(task('Feita')..done = true);
    a.saveTask(task('Por fazer'));
    await a.flush();
    final b = Store(prefs);
    expect(b.tasks.map((t) => t.title), ['Por fazer']);
  });
}

void taskLinkTests() {
  test('tarefas: data, ativas, calendário e mudança de dia ligados', () async {
    final s = await device(null);
    final today = DateTime(2026, 11, 23);
    final t = Task(
      id: newId(),
      title: 'Ligar ao Rui',
      due: DateTime(2026, 11, 19),
      updatedAt: DateTime.now().toUtc(),
    );
    s.saveTask(t);
    // Com data: aparece no dia do calendário e nas Ativas.
    expect(s.tasksOn(DateTime(2026, 11, 19)).single.id, t.id);
    expect(taskSections(s.tasks, today).first.$2.single.id, t.id);
    // Mudar a data (como ao arrastar): sai do dia antigo, entra no novo.
    t.due = DateTime(2026, 12, 2);
    s.saveTask(t);
    expect(s.tasksOn(DateTime(2026, 11, 19)), isEmpty);
    expect(s.tasksOn(DateTime(2026, 12, 2)).single.id, t.id);
    expect(isActiveTask(s.tasks.single, today), isTrue);
    // Com data é sempre ativa: marcar como futura não a tira das Ativas.
    expect(s.tasks.single.active, isTrue);
    s.toggleFuture(t);
    final sections = taskSections(s.tasks, today);
    expect(sections.first.$2.single.id, t.id);
    expect(sections.last.$2, isEmpty);
    expect(s.tasks.single.future, isFalse);
    expect(s.tasksOn(DateTime(2026, 12, 2)).single.id, t.id);
    // Eliminada (concluída): desaparece de todo o lado.
    s.deleteTask(t);
    expect(s.tasksOn(DateTime(2026, 12, 2)), isEmpty);
    expect(taskSections(s.tasks, today).every((x) => x.$2.isEmpty), isTrue);
  });
}

void reminderTests() {
  test('lembretes: 30 e 15 min antes; tarefas às 9h30 e 21h30', () async {
    final s = await device(null);
    final now = DateTime(2026, 11, 30, 8);
    s.saveEvent(
      Event(
        id: newId(),
        title: 'Reunião',
        start: DateTime(2026, 12, 1, 10),
        end: DateTime(2026, 12, 1, 11),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    s.saveTask(
      Task(
        id: newId(),
        title: 'Pagar seguro',
        due: DateTime(2026, 12, 1),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    final p = Reminders(s).plan(now);
    final times = [for (final r in p) r.at];
    expect(times, [
      DateTime(2026, 12, 1, 9, 30), // tarefas de manhã
      DateTime(2026, 12, 1, 9, 30), // 30 min antes da reunião
      DateTime(2026, 12, 1, 9, 45), // 15 min antes
      DateTime(2026, 12, 1, 21, 30), // tarefas à noite
    ]);
    expect(p.where((r) => r.channel == 'tasks').first.body, 'Pagar seguro');
  });

  test('lembretes seguem as Definições', () async {
    final s = await device(null);
    s.saveEvent(
      Event(
        id: newId(),
        title: 'Reunião',
        start: DateTime(2026, 12, 1, 10),
        end: DateTime(2026, 12, 1, 11),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    s.saveTask(
      Task(
        id: newId(),
        title: 'Pagar seguro',
        due: DateTime(2026, 12, 1),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    AppSettings.instance = AppSettings.defaults()
      ..leads = [60]
      ..taskTimes = [(8, 0)];
    addTearDown(() => AppSettings.instance = AppSettings.defaults());
    final p = Reminders(s).plan(DateTime(2026, 11, 30, 8));
    expect(
      [for (final r in p) r.at],
      [DateTime(2026, 12, 1, 8), DateTime(2026, 12, 1, 9)],
    );
    expect(p.last.body, 'Começa daqui a 1 h, às 10:00');
    AppSettings.instance.eventReminders = false;
    AppSettings.instance.taskReminders = false;
    expect(Reminders(s).plan(DateTime(2026, 11, 30, 8)), isEmpty);
  });
}

void colorMigrationTests() {
  test('cores por categoria: retiradas e pelo título', () async {
    final s = await device(null);
    Event ev(int color, String title) => Event(
      id: newId(),
      title: title,
      color: color,
      start: DateTime(2026, 12, 10, 9),
      end: DateTime(2026, 12, 10, 10),
      updatedAt: DateTime.now().toUtc(),
    );
    final events = [
      ev(1, 'Jantar Nena ❤️'), // verde → casal
      ev(3, 'ATEC - Aulas'), // fica ATEC
      ev(3, 'IPS - CIC'), // → UNIPS
      ev(7, 'CSN PhD FCT'), // → PhD
      ev(7, 'CSNena'), // fica
      ev(10, 'Bike 🚴'), // → Bike
      ev(8, 'GTA 6'), // verde escuro: Outros (fica)
      ev(11, 'Algo'), // amarelo → aniversários
    ];
    for (final e in events) {
      s.saveEvent(e);
    }
    s.migrateColors(byTitle: true);
    expect([for (final e in events) e.color], [12, 3, 13, 14, 7, 6, 8, 4]);
  });
}

/// Servidor sem as tabelas novas (falta correr o SQL).
class OldServer extends FakeRemote {
  @override
  Future<List<Map<String, dynamic>>> fetchAll(String table) {
    if (const {
      'workouts',
      'training_logs',
      'body_logs',
      'foods',
    }.contains(table)) {
      throw MissingTableException(table);
    }
    return super.fetchAll(table);
  }
}

void fitnessTests() {
  test('planos de treino e registos do corpo sincronizam', () async {
    final server = FakeRemote();
    final pc = await device(server);
    final phone = await device(server);
    pc.saveWorkout(
      Workout(
        id: newId(),
        name: 'Upper Body',
        info: '3 sets / 10 reps',
        exercises: [
          {'name': 'Machine Unilateral Row', 'weight': '60/50 kg'},
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    pc.saveBodyLog(
      BodyLog(
        id: newId(),
        day: DateTime(2026, 12, 1),
        values: {BodyMetric.weight: 85.5},
        meals: {
          'lunch': {'kcal': 700, 'protein': 40},
        },
        exercise: 300,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    pc.saveTrainingLog(
      TrainingLog(
        id: newId(),
        day: DateTime(2026, 12, 1),
        soreness: {Muscle.chest: 2},
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    await settle(pc);
    await phone.sync(full: true);
    expect(phone.trainingLogs.single.soreness, {Muscle.chest: 2});
    final w = phone.workouts.single;
    expect(w.info, '3 sets / 10 reps');
    expect(w.exercises.single['weight'], '60/50 kg');
    final b = phone.bodyLogs.single;
    expect(b.day, DateTime(2026, 12, 1));
    expect(b.value(BodyMetric.weight), 85.5);
    expect(b.value(BodyMetric.calories), 400); // 700 - 300
  });

  testWidgets('editar um plano: mudar peso, retirar e juntar exercício', (
    t,
  ) async {
    await initializeDateFormatting('pt_PT');
    final s = await device(null);
    s.saveWorkout(
      Workout(
        id: newId(),
        name: 'Upper Body',
        exercises: [
          {'name': 'Chest Press', 'weight': '60 kg'},
          {'name': 'Row', 'weight': '40 kg'},
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FitnessPage(store: s)),
      ),
    );
    await t.tap(find.byTooltip('Editar'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, '60 kg'), '65 kg');
    await t.tap(find.byTooltip('Retirar exercício').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Exercício').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(4), 'Plank');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(s.workouts.single.exercises, [
      {'name': 'Chest Press', 'weight': '65 kg'},
      {'name': 'Plank', 'weight': ''},
    ]);
    await t.pump(const Duration(seconds: 1));
  });

  test('um registo por dia: o segundo junta-se ao primeiro', () async {
    final s = await device(null);
    s.saveBodyLog(
      BodyLog(
        id: newId(),
        day: DateTime(2026, 12, 2),
        values: {BodyMetric.weight: 90},
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    s.saveBodyLog(
      BodyLog(
        id: newId(),
        day: DateTime(2026, 12, 2),
        values: {BodyMetric.fat: 30},
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    final b = s.bodyLogs.single;
    expect(b.values, {BodyMetric.weight: 90, BodyMetric.fat: 30});
  });

  test(
    'sem as tabelas novas no servidor, o resto sincroniza sem erro',
    () async {
      final server = OldServer();
      final pc = await device(server);
      pc.saveTask(task('Normal'));
      pc.saveWorkout(
        Workout(id: newId(), name: 'Local', updatedAt: DateTime.now().toUtc()),
      );
      await settle(pc);
      await pc.sync(full: true);
      expect(pc.status, SyncStatus.synced);
      expect(
        pc.missingTables.value,
        containsAll(['workouts', 'body_logs', 'foods']),
      );
      expect(server.tables['tasks'], hasLength(1));
      expect(pc.workouts.single.dirty, isTrue);
    },
  );
}
