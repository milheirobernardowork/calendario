// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'tasks.dart' show completeTask;

Future<void> openTaskEditor(
  BuildContext context,
  Store store, {
  Task? task,
  DateTime? due,
}) {
  return Navigator.of(
    context,
  ).push(fastRoute((_) => TaskEditScreen(store: store, task: task, due: due)));
}

class TaskEditScreen extends StatefulWidget {
  const TaskEditScreen({super.key, required this.store, this.task, this.due});

  final Store store;
  final Task? task;

  /// Data limite inicial de uma tarefa nova.
  final DateTime? due;

  @override
  State<TaskEditScreen> createState() => _TaskEditScreenState();
}

class _TaskEditScreenState extends State<TaskEditScreen> {
  late final _title = TextEditingController(text: widget.task?.title ?? '');
  late final _notes = TextEditingController(text: widget.task?.notes ?? '');
  late DateTime? _due = widget.task != null ? widget.task!.due : widget.due;
  late int _priority = widget.task?.priority ?? 0;
  late final bool _done = widget.task?.done ?? false;
  late bool _active = (widget.task?.active ?? false) || _due != null;
  late bool _future = widget.task?.future ?? false;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _valid => _title.text.trim().isNotEmpty;

  Future<void> _pickDue() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _due ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (d != null) {
      setState(() {
        _due = dateOnly(d);
        // Com data, a tarefa é ativa.
        _active = true;
        _future = false;
      });
    }
  }

  void _save() {
    if (!_valid) return;
    widget.store.saveTask(
      Task(
        id: widget.task?.id ?? newId(),
        title: _title.text.trim(),
        notes: _notes.text.trim(),
        due: _due,
        done: _done,
        active: _active,
        future: _future,
        priority: _priority,
        createdAt: widget.task?.createdAt,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    Navigator.pop(context);
  }

  /// Concluir = sai da lista (é o mesmo que eliminar, com "Anular").
  Future<void> _complete() async {
    final nav = Navigator.of(context);
    final before = widget.store.tasks.length;
    await completeTask(context, widget.store, widget.task!);
    if (widget.store.tasks.length < before) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null ? 'Nova tarefa' : 'Editar tarefa'),
        actions: [
          if (widget.task != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Concluir'),
                onPressed: _complete,
              ),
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
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _title,
              autofocus: widget.task == null,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.titleLarge,
              decoration: const InputDecoration(hintText: 'Título'),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.bolt),
              title: const Text('Ativa'),
              subtitle: Text(
                _due != null
                    ? 'Tem data, por isso é sempre ativa'
                    : 'Aparece no painel lateral do calendário',
              ),
              value: _active || _due != null,
              onChanged: _due != null
                  ? null
                  : (v) => setState(() {
                      _active = v;
                      if (v) _future = false;
                    }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.schedule),
              title: const Text('Futura'),
              subtitle: const Text(
                'Vai para a secção "Futuras", no fim da lista',
              ),
              value: _future && _due == null,
              onChanged: _due != null
                  ? null
                  : (v) => setState(() {
                      _future = v;
                      if (v) _active = false;
                    }),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(_due == null ? 'Sem data limite' : fmtDate(_due!)),
              onTap: _pickDue,
              trailing: _due == null
                  ? null
                  : IconButton(
                      tooltip: 'Remover data',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _due = null),
                    ),
            ),
            const SizedBox(height: 8),
            Text('Prioridade', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (var i = 0; i < priorityNames.length; i++)
                  ButtonSegment(value: i, label: Text(priorityNames[i])),
              ],
              selected: {_priority},
              onSelectionChanged: (s) => setState(() => _priority = s.first),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _notes,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notas',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            // Quando foi criada (discreto).
            if (widget.task != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  fmtCreated(widget.task!.createdAt, feminine: true),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
