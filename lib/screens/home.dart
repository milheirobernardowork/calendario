// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../store.dart';
import 'calendar.dart';

import 'dart:io' show File;

import 'package:url_launcher/url_launcher.dart';

import '../backups.dart';
import '../settings.dart';
import 'common.dart' show newItemRequests, dialogWidth;
import 'settings_page.dart';
import '../home_widget_sync.dart';
import '../updates.dart';
import 'event_edit.dart';
import 'events_page.dart';
import 'fitness.dart';
import 'workspace.dart';
import 'task_edit.dart';
import 'tasks.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    this.userEmail,
    this.onSignOut,
  });

  final Store store;
  final String? userEmail;
  final Future<void> Function()? onSignOut;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = AppSettings.instance.startTab.clamp(0, 4);
  DateTime _selectedDay = dateOnly(DateTime.now());

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    HomeWidgetSync.openTasks.addListener(_openTasks);
    if (HomeWidgetSync.openTasks.value > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goTab(1));
    }
    // Uns segundos depois de abrir, ver se há uma versão nova.
    if (updatesSupported) {
      installedVersion().then((v) {
        if (mounted) setState(() => _version = v);
      });
      Future<void>.delayed(
        const Duration(seconds: 5),
        () => _checkUpdates(silent: true),
      );
    }
  }

  String? _version;

  /// Janela das cópias de segurança: fazer uma agora ou repor uma antiga.
  Future<void> _showBackups() async {
    final backups = Backups.instance;
    if (backups == null) return;
    final dir = await backups.folder();
    var files = await backups.list();
    if (!mounted) return;
    String label(File f) {
      final name = f.uri.pathSegments.last;
      final m = RegExp(r'(\d{4})-(\d{2})-(\d{2})-(\d{2})(\d{2})')
          .firstMatch(name);
      return m == null ? name : '${m[3]}/${m[2]}/${m[1]} às ${m[4]}:${m[5]}';
    }

    await showDialog<void>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, setInner) => AlertDialog(
          title: const Text('Cópias de segurança'),
          content: SizedBox(
            width: dialogWidth(dialog, 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'É feita uma cópia a cada 12 horas enquanto a app está '
                  'aberta (e ao abrir, se a última for mais antiga). '
                  'Guardam-se as 14 mais recentes.',
                ),
                const SizedBox(height: 8),
                SelectableText(
                  dir.path,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(dialog).colorScheme.outline,
                  ),
                ),
                const SizedBox(height: 8),
                if (files.isEmpty) const Text('Ainda não há cópias.'),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final f in files)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.inventory_2_outlined),
                          title: Text(label(f)),
                          trailing: TextButton(
                            child: const Text('Repor'),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: dialog,
                                builder: (c) => AlertDialog(
                                  title: const Text('Repor esta cópia?'),
                                  content: Text(
                                    'Os eventos, tarefas e páginas da cópia de '
                                    '${label(f)} voltam a ficar como estavam '
                                    '(também no servidor). O que foi criado '
                                    'depois mantém-se.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, false),
                                      child: const Text('Cancelar'),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('Repor'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok != true) return;
                              try {
                                await backups.restore(f);
                              } catch (e) {
                                debugPrint('Cópia inválida: $e');
                                if (!dialog.mounted) return;
                                await showDialog<void>(
                                  context: dialog,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Cópia estragada'),
                                    content: const Text(
                                      'Não foi possível ler esta cópia. '
                                      'Nada foi alterado: escolhe outra.',
                                    ),
                                    actions: [
                                      FilledButton(
                                        onPressed: () => Navigator.pop(c),
                                        child: const Text('OK'),
                                      ),
                                    ],
                                  ),
                                );
                                return;
                              }
                              if (dialog.mounted) Navigator.pop(dialog);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Cópia de ${label(f)} reposta.',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Fechar'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.save_alt),
              label: const Text('Fazer cópia agora'),
              onPressed: () async {
                await backups.backupNow();
                final updated = await backups.list();
                setInner(() => files = updated);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Procura uma versão nova no GitHub. Com [silent], só diz alguma coisa
  /// se houver atualização.
  Future<void> _checkUpdates({bool silent = false}) async {
    final r = await checkForUpdate();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (r.hasUpdate) {
      messenger.hideCurrentMaterialBanner();
      messenger.showMaterialBanner(
        MaterialBanner(
          leading: const Icon(Icons.system_update),
          content: Text(
            'Há uma versão nova da WolfCal: ${r.latest}'
            '${r.latestDate == null ? '' : ', criada a ${fmtBuildDate(r.latestDate!)}'}'
            ' (tens a ${r.installed}).',
          ),
          actions: [
            TextButton(
              onPressed: messenger.hideCurrentMaterialBanner,
              child: const Text('Mais tarde'),
            ),
            FilledButton.icon(
              onPressed: () {
                messenger.hideCurrentMaterialBanner();
                launchUrl(r.download!, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.download),
              label: const Text('Descarregar'),
            ),
          ],
        ),
      );
    } else if (!silent) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            r.error != null
                ? 'Não foi possível verificar: ${r.error}.'
                : 'Tens a versão mais recente (${r.installed}'
                      '${buildTime == null ? '' : ', criada a ${fmtBuildDate(buildTime!)}'}).',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    HomeWidgetSync.openTasks.removeListener(_openTasks);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ao voltar à app, ir buscar o que mudou nos outros dispositivos.
    if (state == AppLifecycleState.resumed) store.sync();
    // A app vai para segundo plano ou fechar: gravar já o que falta.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      store.flush();
    }
  }

  /// Atalhos do computador: Ctrl+1…5 muda de separador, Ctrl+N cria.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !HardwareKeyboard.instance.isControlPressed) {
      return false;
    }
    // Só no ecrã principal (não com um editor ou janela por cima).
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return false;
    }
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
    ];
    final i = digits.indexOf(e.logicalKey);
    if (i >= 0) {
      _goTab(i);
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyN) {
      if (_tab >= 3) {
        newItemRequests.request(_tab);
      } else {
        _add();
      }
      return true;
    }
    return false;
  }

  /// O widget de tarefas pediu para abrir a página Tarefas.
  void _openTasks() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    _goTab(1);
  }

  void _goTab(int i) => setState(() {
    _tab = i;
  });

  Future<void> _add() async {
    if (_tab == 0) {
      await openEventEditor(context, store, day: _selectedDay);
    } else if (_tab == 2) {
      final cats = store.categories;
      await openEventEditor(
        context,
        store,
        category: cats.isEmpty ? null : cats.first.id,
      );
    } else {
      await openTaskEditor(context, store);
    }
  }

  Future<void> _confirmSignOut() async {
    final pending = store.pendingChanges;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminar sessão?'),
        content: Text(
          pending > 0
              ? 'Há $pending alteração(ões) ainda não sincronizada(s) que '
                    'serão perdidas.'
              : 'Os dados continuam guardados na tua conta.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Terminar sessão'),
          ),
        ],
      ),
    );
    if (ok == true) await widget.onSignOut?.call();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final body = IndexedStack(
      index: _tab,
      children:
          [
            CalendarPage(
              store: store,
              selectedDay: _selectedDay,
              onDaySelected: (d) => setState(() => _selectedDay = d),
              onSwipeRight: () => _goTab(1),
            ),
            TasksPage(store: store),
            EventsPage(store: store),
            WorkspacePage(store: store),
            FitnessPage(store: store),
          ].indexed.map((p) {
            // As páginas escondidas não se redesenham a cada alteração.
            return TickerMode(enabled: p.$1 == _tab, child: p.$2);
          }).toList(),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_destinations[_tab].label),
        actions: [
          ListenableBuilder(
            listenable: Listenable.merge([
              store,
              store.syncStatus,
              store.missingTables,
            ]),
            builder: (context, _) => _SyncIndicator(store: store),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'update' => _checkUpdates(),
              'backup' => _showBackups(),
              'settings' => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
              ),
              _ => _confirmSignOut(),
            },
            itemBuilder: (context) => [
              if (widget.userEmail != null)
                PopupMenuItem(enabled: false, child: Text(widget.userEmail!)),
              if (updatesSupported) ...[
                PopupMenuItem(
                  enabled: false,
                  child: Text(
                    buildTime == null
                        ? 'Versão ${_version ?? '…'}'
                        : 'Versão ${_version ?? '…'}\n'
                              'criada a ${fmtBuildDate(buildTime!)}',
                  ),
                ),
                const PopupMenuItem(
                  value: 'update',
                  child: Text('Procurar atualizações'),
                ),
                const PopupMenuItem(
                  value: 'backup',
                  child: Text('Cópias de segurança'),
                ),
              ],
              const PopupMenuItem(value: 'settings', child: Text('Definições')),
              if (widget.onSignOut != null)
                const PopupMenuItem(
                  value: 'out',
                  child: Text('Terminar sessão'),
                ),
            ],
          ),
        ],
      ),
      body: wide
          ? Row(
              children: [
                _SideNav(selected: _tab, onSelected: _goTab),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: _goTab,
              // Com 5 separadores, só o escolhido mostra o nome.
              labelBehavior:
                  NavigationDestinationLabelBehavior.onlyShowSelected,
              destinations: [
                for (final d in _destinations)
                  NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: d.label,
                  ),
              ],
            ),
      // No telemóvel, no calendário cria-se um evento tocando num dia.
      // O Workspace tem os seus próprios botões.
      floatingActionButton:
          _tab >= 3 || (_tab == 0 && MediaQuery.sizeOf(context).width < 600)
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: Text(const ['Evento', 'Tarefa', 'Evento'][_tab]),
            ),
    );
  }
}

/// Separadores da app. Os primeiros [_agendaTabs] são da agenda
/// (calendário); os seguintes são pessoais (notas e registos).
const _destinations = [
  (
    label: 'Calendário',
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month,
  ),
  (
    label: 'Tarefas',
    icon: Icons.check_circle_outline,
    selectedIcon: Icons.check_circle,
  ),
  (
    label: 'Eventos',
    icon: Icons.emoji_events_outlined,
    selectedIcon: Icons.emoji_events,
  ),
  (
    label: 'Workspace',
    icon: Icons.article_outlined,
    selectedIcon: Icons.article,
  ),
  (
    label: 'Fitness',
    icon: Icons.fitness_center_outlined,
    selectedIcon: Icons.fitness_center,
  ),
];
const _agendaTabs = 3;

/// Menu lateral (Windows): agenda em cima e, depois de uma separação, a
/// parte pessoal.
class _SideNav extends StatelessWidget {
  const _SideNav({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(int i) {
      final d = _destinations[i];
      final on = i == selected;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onSelected(i),
          child: SizedBox(
            width: 80,
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 56,
                  height: 32,
                  decoration: BoxDecoration(
                    color: on ? scheme.secondaryContainer : null,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    on ? d.selectedIcon : d.icon,
                    color: on
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  d.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: on ? scheme.onSurface : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget section(String name) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        name.toUpperCase(),
        style: TextStyle(
          fontSize: 9,
          letterSpacing: 1.2,
          fontWeight: FontWeight.w700,
          color: scheme.outline,
        ),
      ),
    );

    return Container(
      width: 88,
      color: scheme.surface,
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          section('Agenda'),
          for (var i = 0; i < _agendaTabs; i++) item(i),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            child: Divider(height: 1, color: scheme.outlineVariant),
          ),
          section('Pessoal'),
          for (var i = _agendaTabs; i < _destinations.length; i++) item(i),
        ],
      ),
    );
  }
}

/// Nome das tabelas para o utilizador, e o ficheiro SQL que as cria.
const _tableInfo = {
  'workouts': ('Planos de treino', 'supabase/treinos.sql'),
  'training_logs': ('Treinos feitos', 'supabase/registo_treinos.sql'),
  'body_logs': ('Corpo (pesagens)', 'supabase/corpo.sql'),
  'foods': ('Produtos', 'supabase/produtos.sql'),
};

class _SyncIndicator extends StatelessWidget {
  const _SyncIndicator({required this.store});

  final Store store;

  /// Explica o que falta no servidor e como resolver.
  void _explainMissing(BuildContext context, Set<String> missing) {
    final files = {
      for (final t in missing) _tableInfo[t]?.$2 ?? 'supabase/upgrade.sql',
    };
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.cloud_sync_outlined),
        title: const Text('Falta preparar o servidor'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Estas partes estão guardadas só neste dispositivo, porque '
              'ainda não existem no Supabase:',
            ),
            const SizedBox(height: 8),
            for (final t in missing)
              Text(
                '•  ${_tableInfo[t]?.$1 ?? t}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 12),
            const Text(
              'Para resolver: no Supabase, abre o SQL Editor e corre:',
            ),
            const SizedBox(height: 6),
            for (final f in files)
              SelectableText(
                f,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            const SizedBox(height: 12),
            const Text(
              'Depois disso, tudo o que criaste aqui é enviado sozinho.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialog);
              store.sync(full: true);
            },
            child: const Text('Já corri, tentar de novo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final missing = store.missingTables.value;
    if (missing.isNotEmpty && store.status != SyncStatus.localOnly) {
      final names = [for (final t in missing) _tableInfo[t]?.$1 ?? t];
      return IconButton(
        tooltip:
            'Sincronizado, exceto: ${names.join(', ')}. '
            'Falta correr o SQL no Supabase. Toca para saber mais.',
        icon: const Badge(
          backgroundColor: Color(0xFFE0A000),
          smallSize: 9,
          child: Icon(Icons.cloud_sync_outlined),
        ),
        color: const Color(0xFFE0A000),
        onPressed: () => _explainMissing(context, missing),
      );
    }
    final (icon, tip, color) = switch (store.status) {
      SyncStatus.localOnly => (
        Icons.cloud_off_outlined,
        'Modo local: sem sincronização',
        scheme.outline,
      ),
      SyncStatus.syncing => (Icons.sync, 'A sincronizar…', scheme.primary),
      SyncStatus.synced => (
        Icons.cloud_done_outlined,
        'Sincronizado',
        scheme.primary,
      ),
      SyncStatus.error => (
        Icons.cloud_off,
        'Sem ligação: ${store.pendingChanges} alteração(ões) por enviar. '
            'Toca para tentar de novo.',
        scheme.error,
      ),
    };
    return IconButton(
      tooltip: tip,
      icon: Icon(icon, color: color),
      onPressed: store.status == SyncStatus.localOnly ? null : store.sync,
    );
  }
}
