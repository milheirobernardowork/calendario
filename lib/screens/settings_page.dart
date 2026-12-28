// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../settings.dart';
import 'common.dart';

/// Nomes dos separadores, pela ordem da app.
const tabNames = ['Calendário', 'Tarefas', 'Eventos', 'Workspace', 'Fitness'];

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Definições')),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final scheme = Theme.of(context).colorScheme;
          final label = Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700);
          Widget section(String t) => Padding(
            padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
            child: Text(t, style: label),
          );
          return Centered(
            maxWidth: 720,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                section('Aspeto'),
                Text('Tema', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto),
                      label: Text('Sistema'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode),
                      label: Text('Claro'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode),
                      label: Text('Escuro'),
                    ),
                  ],
                  selected: {s.theme},
                  onSelectionChanged: (v) => s.theme = v.first,
                ),
                const SizedBox(height: 16),
                Text(
                  'Letra dos eventos no calendário',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                SegmentedButton<double>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 0.9, label: Text('Pequena')),
                    ButtonSegment(value: 1, label: Text('Normal')),
                    ButtonSegment(value: 1.15, label: Text('Grande')),
                  ],
                  selected: {s.eventText},
                  onSelectionChanged: (v) => s.eventText = v.first,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  value: s.startTab,
                  decoration: const InputDecoration(
                    labelText: 'Abrir a app em',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (var i = 0; i < tabNames.length; i++)
                      DropdownMenuItem(value: i, child: Text(tabNames[i])),
                  ],
                  onChanged: (v) => s.startTab = v ?? 0,
                ),
                section('Eventos'),
                Text(
                  'Cor de um evento novo',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final i in pickableColors)
                      ChoiceChip(
                        avatar: CircleAvatar(backgroundColor: eventColor(i)),
                        label: Text(eventColorNames[i]),
                        selected: defaultEventColor == i,
                        onSelected: (_) => s.defaultColor = i,
                      ),
                  ],
                ),
                section('Lembretes'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Avisar antes dos eventos'),
                  subtitle: const Text('Só eventos com hora'),
                  value: s.eventReminders,
                  onChanged: (v) => s.eventReminders = v,
                ),
                if (s.eventReminders)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in AppSettings.leadChoices)
                        FilterChip(
                          label: Text('${fmtLead(m)} antes'),
                          selected: s.leads.contains(m),
                          onSelected: (on) => s.leads = on
                              ? [...s.leads, m]
                              : [
                                  for (final x in s.leads)
                                    if (x != m) x,
                                ],
                        ),
                    ],
                  ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Resumo das tarefas do dia'),
                  subtitle: const Text('Nos dias com tarefas por fazer'),
                  value: s.taskReminders,
                  onChanged: (v) => s.taskReminders = v,
                ),
                if (s.taskReminders)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final t in s.taskTimes)
                        InputChip(
                          avatar: const Icon(Icons.schedule, size: 18),
                          label: Text(fmtHm(t)),
                          onPressed: () async {
                            final p = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay(hour: t.$1, minute: t.$2),
                            );
                            if (p == null) return;
                            s.taskTimes = [
                              for (final x in s.taskTimes)
                                if (x != t) x,
                              (p.hour, p.minute),
                            ];
                          },
                          onDeleted: () => s.taskTimes = [
                            for (final x in s.taskTimes)
                              if (x != t) x,
                          ],
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 18),
                        label: const Text('Hora'),
                        onPressed: () async {
                          final p = await showTimePicker(
                            context: context,
                            initialTime: const TimeOfDay(hour: 13, minute: 0),
                          );
                          if (p != null) {
                            s.taskTimes = [...s.taskTimes, (p.hour, p.minute)];
                          }
                        },
                      ),
                    ],
                  ),
                section('Atalhos no computador'),
                for (final (k, what) in const [
                  ('Ctrl + 1 … 5', 'Mudar de separador'),
                  (
                    'Ctrl + N',
                    'Novo (evento, tarefa, página, plano de treino…)',
                  ),
                  ('N  /  T', 'No calendário: novo evento / ir para hoje'),
                  ('←  /  →', 'No calendário: mês anterior / seguinte'),
                  ('Delete', 'No calendário: eliminar o evento escolhido'),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 130,
                          child: Text(
                            k,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(child: Text(what)),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
