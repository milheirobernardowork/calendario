// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';

/// Workspace: pastas com páginas de notas (títulos, texto, listas, tarefas,
/// tabelas e links). Sincroniza como o resto, pela tabela `pages`.
class WorkspacePage extends StatefulWidget {
  const WorkspacePage({super.key, required this.store});

  final Store store;

  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<WorkspacePage> {
  String? _selected;
  final _collapsed = <String>{};

  Store get store => widget.store;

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
    if (newItemRequests.tab == 3) _newPage();
  }

  void _newPage({String? folder}) {
    final current = store.pageById(_selected);
    final inFolder = folder ?? current?.folder ?? '';
    final siblings = store.pages.where((p) => p.folder == inFolder);
    final page = WorkPage(
      id: newId(),
      title: 'Nova página',
      folder: inFolder,
      color: _freeColor(siblings),
      position: siblings.isEmpty
          ? 0
          : siblings.map((p) => p.position).reduce((a, b) => a > b ? a : b) + 1,
      blocks: [
        {'id': newId(), 'type': 'text', 'text': ''},
      ],
      updatedAt: DateTime.now().toUtc(),
    );
    store.savePage(page);
    setState(() => _selected = page.id);
  }

  /// Uma cor que ainda não esteja nas páginas da pasta (se já estiverem
  /// todas, volta ao início).
  static int _freeColor(Iterable<WorkPage> siblings) {
    final used = {for (final p in siblings) p.color};
    final start = pickableColors.indexOf(defaultEventColor);
    for (var i = 0; i < pickableColors.length; i++) {
      final c = pickableColors[(start + i) % pickableColors.length];
      if (!used.contains(c)) return c;
    }
    return pickableColors[siblings.length % pickableColors.length];
  }

  /// Copia uma página (na mesma pasta, com outra cor).
  void _duplicate(WorkPage p) {
    final siblings = store.pages.where((x) => x.folder == p.folder);
    final copy = WorkPage(
      id: newId(),
      title: '${p.title} (cópia)',
      folder: p.folder,
      color: _freeColor(siblings),
      blocks: [
        for (final b in p.blocks) {...b, 'id': newId()},
      ],
      updatedAt: DateTime.now().toUtc(),
    );
    store.savePage(copy);
    setState(() => _selected = copy.id);
  }

  void _deleteWithUndo(WorkPage p) {
    store.deletePage(p);
    if (_selected == p.id) setState(() => _selected = null);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('"${p.title}" eliminada'),
        persist: false,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Anular',
          onPressed: () => store.restorePage(p),
        ),
      ),
    );
  }

  /// Botão direito (ou toque longo) numa página: copiar ou eliminar.
  Future<void> _pageMenu(WorkPage p, Offset at) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        at & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(
          value: 'copy',
          child: ListTile(
            leading: Icon(Icons.copy_outlined),
            title: Text('Copiar'),
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('Eliminar'),
          ),
        ),
      ],
    );
    if (choice == 'copy') _duplicate(p);
    if (choice == 'delete') _deleteWithUndo(p);
  }

  /// Uma página largada numa pasta passa para essa pasta.
  void _moveToFolder(WorkPage p, String folder) {
    if (p.folder == folder) return;
    p.folder = folder;
    store.savePage(p);
  }

  /// Zona onde se pode largar uma página arrastada.
  Widget _folderTarget(String folder, Widget child) => DragTarget<WorkPage>(
    onWillAcceptWithDetails: (d) => d.data.folder != folder,
    onAcceptWithDetails: (d) => _moveToFolder(d.data, folder),
    builder: (context, candidates, _) => Container(
      decoration: BoxDecoration(
        color: candidates.isEmpty
            ? null
            : Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    ),
  );

  Future<void> _newFolder() async {
    final name = await _askText(context, 'Nova pasta', '', 'Nome da pasta');
    if (name != null) _newPage(folder: name);
  }

  Future<void> _renameFolder(String folder) async {
    final name = await _askText(context, 'Mudar o nome', folder, 'Nome');
    if (name != null && name != folder) store.renameFolder(folder, name);
  }

  Widget _sidebar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final byFolder = <String, List<WorkPage>>{};
    for (final p in store.pages) {
      (byFolder[p.folder] ??= []).add(p);
    }
    Widget pageTile(WorkPage p) {
      final selected = p.id == _selected;
      final tile = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Material(
          color: selected ? scheme.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _selected = p.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 9, 8, 9),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: eventColor(p.color),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      p.title.trim().isEmpty ? 'Sem título' : p.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final menu = GestureDetector(
        onSecondaryTapDown: (d) => _pageMenu(p, d.globalPosition),
        child: tile,
      );
      // Arrastar para outra pasta (no telemóvel, com toque longo).
      return LongPressDraggable<WorkPage>(
        data: p,
        delay: const Duration(milliseconds: 250),
        feedback: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(p.title),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: tile),
        child: menu,
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Largar uma página no título tira-a da pasta.
        _folderTarget(
          '',
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Workspace',
                    style: theme.textTheme.titleLarge!.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Nova pasta',
                  icon: const Icon(Icons.create_new_folder_outlined),
                  onPressed: _newFolder,
                ),
                IconButton(
                  tooltip: 'Nova página',
                  icon: const Icon(Icons.add),
                  onPressed: _newPage,
                ),
              ],
            ),
          ),
        ),
        if (byFolder.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Cria uma pasta (ex.: ATEC) e páginas dentro dela para '
              'guardar notas, tabelas e links.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.outline),
            ),
          ),
        // Páginas sem pasta primeiro, depois cada pasta.
        for (final p in byFolder[''] ?? const <WorkPage>[]) pageTile(p),
        for (final entry in byFolder.entries)
          if (entry.key.isNotEmpty) ...[
            // Largar aqui uma página move-a para esta pasta.
            _folderTarget(
              entry.key,
              InkWell(
                onTap: () => setState(() {
                  _collapsed.contains(entry.key)
                      ? _collapsed.remove(entry.key)
                      : _collapsed.add(entry.key);
                }),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 4, 4),
                  child: Row(
                    children: [
                      Icon(
                        _collapsed.contains(entry.key)
                            ? Icons.chevron_right
                            : Icons.expand_more,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          entry.key,
                          style: theme.textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        iconSize: 18,
                        tooltip: 'Pasta',
                        onSelected: (v) => v == 'new'
                            ? _newPage(folder: entry.key)
                            : _renameFolder(entry.key),
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'new',
                            child: Text('Nova página'),
                          ),
                          PopupMenuItem(
                            value: 'rename',
                            child: Text('Mudar o nome'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!_collapsed.contains(entry.key))
              for (final p in entry.value) pageTile(p),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return StoreListener(
      listenable: store,
      builder: (context) => LayoutBuilder(
        builder: (context, box) {
          final page = store.pageById(_selected);
          final editor = page == null
              ? null
              : _PageEditor(
                  key: ValueKey(page.id),
                  store: store,
                  page: page,
                  folders: {
                    for (final p in store.pages)
                      if (p.folder.isNotEmpty) p.folder,
                  }.toList()..sort(),
                  onBack: box.maxWidth < 840
                      ? () => setState(() => _selected = null)
                      : null,
                  onDeleted: () => setState(() => _selected = null),
                );
          if (box.maxWidth < 840) {
            // Telemóvel: a lista de páginas ou a página aberta.
            return editor ?? _sidebar(context);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 270, child: _sidebar(context)),
              const VerticalDivider(width: 1),
              Expanded(
                child: editor != null
                    // Em monitores largos, o texto não estica até ao fim.
                    ? Centered(maxWidth: 1150, child: editor)
                    : Center(
                        child: Text(
                          'Escolhe ou cria uma página',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<String?> _askText(
  BuildContext context,
  String title,
  String initial,
  String hint,
) {
  final text = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) {
      void done() {
        final v = text.text.trim();
        Navigator.pop(context, v.isEmpty ? null : v);
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: text,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(onPressed: done, child: const Text('Guardar')),
        ],
      );
    },
  );
}

// ------------------------------------------------------------------ editor

const _blockTypes = {
  'h1': 'Título',
  'h2': 'Subtítulo',
  'text': 'Texto',
  'todo': 'Tarefa',
  'table': 'Tabela',
  'link': 'Link',
};

const _blockIcons = {
  'h1': Icons.title,
  'h2': Icons.text_fields,
  'text': Icons.notes,
  'todo': Icons.check_box_outlined,
  'table': Icons.table_chart_outlined,
  'link': Icons.link,
};

/// Um bloco em edição: os dados e os campos de texto que lhe pertencem.
class _Block {
  _Block(Map<String, dynamic> data)
    : id = data['id'] as String? ?? newId(),
      type = data['type'] as String? ?? 'text',
      checked = data['checked'] as bool? ?? false,
      text = TextEditingController(text: data['text'] as String? ?? ''),
      url = TextEditingController(text: data['url'] as String? ?? '') {
    // Os antigos blocos "Lista" passam a texto com marcadores.
    if (type == 'bullet') {
      type = 'text';
      if (!text.text.startsWith(_bullet)) text.text = '$_bullet${text.text}';
    }
    final rows = data['rows'] as List?;
    cells = [
      for (final r
          in rows ??
              const [
                ['', ''],
                ['', ''],
              ])
        [for (final c in r as List) TextEditingController(text: '$c')],
    ];
    style = Map<String, dynamic>.from(data['style'] as Map? ?? const {});
    final savedStyles = data['cellStyles'] as List?;
    final savedSpans = data['spans'] as List?;
    bool sameShape(List? l) =>
        l != null &&
        l.length == cells.length &&
        [for (var r = 0; r < cells.length; r++) (l[r] as List).length]
            .every((n) => n == columns);
    cellStyles = [
      for (var r = 0; r < cells.length; r++)
        [
          for (var c = 0; c < columns; c++)
            sameShape(savedStyles)
                ? Map<String, dynamic>.from(
                    (savedStyles![r] as List)[c] as Map? ?? const {},
                  )
                : <String, dynamic>{},
        ],
    ];
    spans = [
      for (var r = 0; r < cells.length; r++)
        [
          for (var c = 0; c < columns; c++)
            sameShape(savedSpans)
                ? ((savedSpans![r] as List)[c] as num).toInt()
                : 1,
        ],
    ];
    final saved = data['widths'] as List?;
    widths = [
      for (var i = 0; i < columns; i++)
        saved != null && i < saved.length
            ? (saved[i] as num).toDouble()
            : defaultWidth,
    ];
  }

  static const defaultWidth = 180.0;

  /// Largura de cada coluna da tabela (em píxeis).
  late List<double> widths;

  /// Formatação do bloco: `b` negrito, `i` itálico, `a` alinhamento
  /// (left, center, right).
  late Map<String, dynamic> style;

  /// Formatação de cada célula da tabela (como [style]).
  late List<List<Map<String, dynamic>>> cellStyles;

  /// Quantas colunas ocupa cada célula: 1 normal, 2+ juntada com as da
  /// direita, 0 escondida (faz parte de uma célula juntada).
  late List<List<int>> spans;

  /// Desfaz a junção da célula que cobre a coluna [col] da linha [r].
  void unmergeAt(int r, int col) {
    var start = col;
    while (start > 0 && spans[r][start] == 0) {
      start--;
    }
    final n = spans[r][start];
    for (var k = start; k < start + n && k < columns; k++) {
      spans[r][k] = 1;
    }
  }

  final String id;
  String type;
  bool checked;
  final TextEditingController text;
  final TextEditingController url;
  late List<List<TextEditingController>> cells;

  int get columns => cells.isEmpty ? 0 : cells.first.length;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    if (type != 'table') 'text': text.text,
    if (type == 'todo') 'checked': checked,
    if (type == 'link') 'url': url.text.trim(),
    if (type == 'table')
      'rows': [
        for (final r in cells) [for (final c in r) c.text],
      ],
    if (type == 'table') 'widths': widths,
    if (type == 'table') 'cellStyles': cellStyles,
    if (type == 'table') 'spans': spans,
    if (type != 'table' && style.isNotEmpty) 'style': style,
  };

  void dispose() {
    text.dispose();
    url.dispose();
    for (final r in cells) {
      for (final c in r) {
        c.dispose();
      }
    }
  }
}

class _PageEditor extends StatefulWidget {
  const _PageEditor({
    super.key,
    required this.store,
    required this.page,
    required this.folders,
    required this.onDeleted,
    this.onBack,
  });

  final Store store;
  final WorkPage page;
  final List<String> folders;
  final VoidCallback onDeleted;
  final VoidCallback? onBack;

  @override
  State<_PageEditor> createState() => _PageEditorState();
}

class _PageEditorState extends State<_PageEditor> {
  late final _title = TextEditingController(text: widget.page.title);
  late final List<_Block> _blocks = [
    for (final b in widget.page.blocks) _Block(b),
  ];
  Timer? _saveTimer;

  /// Bloco (ou célula de tabela) onde está o cursor: é a ele que a barra de
  /// formatação se aplica.
  ({_Block block, int? r, int? c})? _target;

  /// Campo de texto do alvo (bloco ou célula).
  TextEditingController? get _targetController {
    final t = _target;
    if (t == null || !_blocks.contains(t.block)) return null;
    if (t.r == null) return t.block.text;
    if (t.r! >= t.block.cells.length || t.c! >= t.block.columns) return null;
    return t.block.cells[t.r!][t.c!];
  }

  /// Põe (ou tira) marcadores em todas as linhas do texto do alvo.
  void _toggleList() {
    final c = _targetController;
    if (c == null) return;
    final lines = c.text.split('\n');
    final on = _isList(c.text);
    c.text = [
      for (final l in lines)
        on
            ? (l.startsWith(_bullet) ? l.substring(_bullet.length) : l)
            : (l.startsWith(_bullet) ? l : '$_bullet$l'),
    ].join('\n');
    c.selection = TextSelection.collapsed(offset: c.text.length);
    setState(() {});
  }

  Map<String, dynamic>? get _targetStyle {
    final t = _target;
    if (t == null || !_blocks.contains(t.block)) return null;
    if (t.r == null) return t.block.style;
    if (t.r! >= t.block.cells.length || t.c! >= t.block.columns) return null;
    return t.block.cellStyles[t.r!][t.c!];
  }

  void _toggleStyle(String key) {
    final st = _targetStyle;
    if (st == null) return;
    st[key] == true ? st.remove(key) : st[key] = true;
    _structureChanged();
  }

  void _setAlign(String align) {
    final st = _targetStyle;
    if (st == null) return;
    align == 'left' ? st.remove('a') : st['a'] = align;
    _structureChanged();
  }

  /// Junta a célula com a que está à direita (o texto passa para a da
  /// esquerda).
  void _mergeRight(_Block b, int r, int c) {
    final span = b.spans[r][c];
    final next = c + span;
    if (next >= b.columns) return;
    final nextSpan = b.spans[r][next];
    final moved = b.cells[r][next].text.trim();
    if (moved.isNotEmpty) {
      final mine = b.cells[r][c].text.trim();
      b.cells[r][c].text = mine.isEmpty ? moved : '$mine $moved';
      b.cells[r][next].text = '';
    }
    b.spans[r][c] = span + nextSpan;
    for (var k = next; k < next + nextSpan; k++) {
      b.spans[r][k] = 0;
    }
    _structureChanged();
  }

  void _split(_Block b, int r, int c) {
    b.unmergeAt(r, c);
    _structureChanged();
  }

  /// Barra de formatação (negrito, itálico, alinhamento e, numa tabela,
  /// juntar / separar células).
  Widget _formatBar(BuildContext context) {
    final st = _targetStyle;
    final enabled = st != null;
    final t = _target;
    final cell = enabled && t!.r != null ? t : null;
    Widget toggle(IconData icon, String tip, bool on, VoidCallback f) =>
        IconButton(
          tooltip: tip,
          isSelected: on,
          icon: Icon(icon),
          style: IconButton.styleFrom(visualDensity: VisualDensity.compact),
          onPressed: enabled ? f : null,
        );
    final align = st?['a'] as String? ?? 'left';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          toggle(
            Icons.format_bold,
            'Negrito',
            st?['b'] == true,
            () => _toggleStyle('b'),
          ),
          toggle(
            Icons.format_italic,
            'Itálico',
            st?['i'] == true,
            () => _toggleStyle('i'),
          ),
          toggle(
            Icons.format_list_bulleted,
            'Lista',
            _isList(_targetController?.text ?? ''),
            _toggleList,
          ),
          const SizedBox(width: 8),
          toggle(
            Icons.format_align_left,
            'Alinhar à esquerda',
            align == 'left',
            () => _setAlign('left'),
          ),
          toggle(
            Icons.format_align_center,
            'Centrar',
            align == 'center',
            () => _setAlign('center'),
          ),
          toggle(
            Icons.format_align_right,
            'Alinhar à direita',
            align == 'right',
            () => _setAlign('right'),
          ),
          if (cell != null) ...[
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed:
                  cell.c! + cell.block.spans[cell.r!][cell.c!] <
                      cell.block.columns
                  ? () => _mergeRight(cell.block, cell.r!, cell.c!)
                  : null,
              icon: const Icon(Icons.call_merge, size: 18),
              label: const Text('Juntar à direita'),
            ),
            TextButton.icon(
              onPressed: cell.block.spans[cell.r!][cell.c!] > 1
                  ? () => _split(cell.block, cell.r!, cell.c!)
                  : null,
              icon: const Icon(Icons.call_split, size: 18),
              label: const Text('Separar'),
            ),
          ],
          if (!enabled)
            Text(
              '  Clica num texto ou numa célula para o formatar',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _title.addListener(_changed);
    for (final b in _blocks) {
      _listen(b);
    }
    _saved = _current;
    // A app fechou ou foi minimizada: gravar já o que se escreveu.
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        if (s != AppLifecycleState.resumed) _saveNow();
      },
      onExitRequested: () async {
        await _saveNow();
        return AppExitResponse.exit;
      },
    );
  }

  late final AppLifecycleListener _lifecycle;

  Future<void> _saveNow() {
    _save();
    return widget.store.flush();
  }

  /// A página mudou noutro dispositivo: mostra a versão nova, a não ser que
  /// haja aqui texto ainda por gravar.
  @override
  void didUpdateWidget(_PageEditor old) {
    super.didUpdateWidget(old);
    final p = widget.page;
    if (identical(p, old.page) || !p.updatedAt.isAfter(old.page.updatedAt)) {
      return;
    }
    // shortcut: aqui a página inteira de cá ganha à de lá, juntar bloco a
    // bloco se alguma vez se editar a mesma página nos dois ao mesmo tempo.
    if (_current != _saved) return;
    final gone = [..._blocks];
    _blocks
      ..clear()
      ..addAll([for (final b in p.blocks) _Block(b)]);
    _blocks.forEach(_listen);
    _target = null;
    _title.text = p.title;
    _saved = _current;
    // Os campos antigos ainda estão no ecrã até este desenho acabar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final b in gone) {
        b.dispose();
      }
    });
  }

  void _listen(_Block b) {
    b.text.addListener(_changed);
    b.url.addListener(_changed);
    for (final r in b.cells) {
      for (final c in r) {
        c.addListener(_changed);
      }
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Ao sair da página, grava logo o que faltar.
    if (_saveTimer?.isActive ?? false) _save();
    _saveTimer?.cancel();
    _title.dispose();
    for (final b in _blocks) {
      b.dispose();
    }
    super.dispose();
  }

  /// Grava 1,5 s depois de parar de escrever (e não a cada tecla).
  void _changed() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 1500), _save);
  }

  /// Conteúdo tal como foi gravado da última vez. Mover o cursor ou
  /// clicar num campo também avisa os ouvintes, mas não muda nada: nesses
  /// casos não se grava nem se envia a página.
  late String _saved;

  /// O que está agora nos campos, no mesmo formato de [_saved].
  String get _current =>
      _snapshot(_title.text.trim(), [for (final b in _blocks) b.toJson()]);

  static String _snapshot(String title, List<Map<String, dynamic>> blocks) =>
      jsonEncode({'t': title, 'b': blocks});

  void _save() {
    final title = _title.text.trim();
    final blocks = [for (final b in _blocks) b.toJson()];
    final now = _snapshot(title, blocks);
    if (now == _saved) return;
    _saved = now;
    final p = widget.page;
    p.title = title;
    p.blocks = blocks;
    widget.store.savePage(p);
  }

  void _structureChanged() {
    setState(() {});
    _changed();
  }

  void _add(String type, {int? at}) {
    final b = _Block({'type': type});
    _listen(b);
    setState(() => _blocks.insert(at ?? _blocks.length, b));
    _changed();
  }

  /// Copia um bloco para logo a seguir.
  void _copyBlock(_Block b) {
    final copy = _Block({...b.toJson(), 'id': newId()});
    _listen(copy);
    setState(() => _blocks.insert(_blocks.indexOf(b) + 1, copy));
    _changed();
  }

  Future<void> _blockMenu(_Block b, Offset at) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        at & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(value: 'copy', child: Text('Copiar bloco')),
        PopupMenuItem(
          value: 'delete',
          child: Text(
            'Eliminar',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
    );
    if (choice == 'copy') _copyBlock(b);
    if (choice == 'delete') _remove(b);
  }

  void _remove(_Block b) {
    setState(() => _blocks.remove(b));
    b.dispose();
    _changed();
  }

  Future<void> _deletePage() async {
    if (!await confirmDelete(context, 'a página "${widget.page.title}"')) {
      return;
    }
    _saveTimer?.cancel();
    widget.store.deletePage(widget.page);
    widget.onDeleted();
  }

  Future<void> _chooseFolder() async {
    final value = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Mover para a pasta')),
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('Sem pasta'),
              onTap: () => Navigator.pop(context, ''),
            ),
            for (final f in widget.folders)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(f),
                onTap: () => Navigator.pop(context, f),
              ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('Nova pasta…'),
              onTap: () => Navigator.pop(context, '\u0000new'),
            ),
          ],
        ),
      ),
    );
    if (value == null || !mounted) return;
    var folder = value;
    if (value == '\u0000new') {
      final name = await _askText(context, 'Nova pasta', '', 'Nome da pasta');
      if (name == null) return;
      folder = name;
    }
    widget.page.folder = folder;
    widget.store.savePage(widget.page);
    setState(() {});
  }

  Widget _colorDot() => PopupMenuButton<int>(
    tooltip: 'Cor',
    onSelected: (i) {
      widget.page.color = i;
      widget.store.savePage(widget.page);
      setState(() {});
    },
    itemBuilder: (context) => [
      for (final i in pickableColors)
        PopupMenuItem(
          value: i,
          child: Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: eventColors[i],
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Text(eventColorNames[i]),
            ],
          ),
        ),
    ],
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: eventColor(widget.page.color),
          shape: BoxShape.circle,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final folder = widget.page.folder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              if (widget.onBack != null)
                IconButton(
                  tooltip: 'Páginas',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () {
                    if (_saveTimer?.isActive ?? false) _save();
                    widget.onBack!();
                  },
                ),
              _colorDot(),
              Expanded(
                child: TextField(
                  controller: _title,
                  style: theme.textTheme.titleLarge!.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Título da página',
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _chooseFolder,
                icon: const Icon(Icons.folder_outlined, size: 18),
                label: Text(folder.isEmpty ? 'Sem pasta' : folder),
              ),
              IconButton(
                tooltip: 'Eliminar página',
                icon: Icon(Icons.delete_outline, color: scheme.error),
                onPressed: _deletePage,
              ),
            ],
          ),
        ),
        _formatBar(context),
        const Divider(height: 8),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 4, 16, 24),
            buildDefaultDragHandles: false,
            itemCount: _blocks.length,
            onReorder: (from, to) {
              setState(() {
                final b = _blocks.removeAt(from);
                _blocks.insert(to > from ? to - 1 : to, b);
              });
              _changed();
            },
            footer: _addBar(context),
            itemBuilder: (context, i) => _blockRow(context, i),
          ),
        ),
      ],
    );
  }

  Widget _addBar(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(36, 12, 0, 0),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in _blockTypes.entries)
          ActionChip(
            avatar: Icon(_blockIcons[t.key], size: 18),
            label: Text(t.value),
            onPressed: () => _add(t.key),
          ),
      ],
    ),
  );

  Widget _blockRow(BuildContext context, int i) {
    final b = _blocks[i];
    final scheme = Theme.of(context).colorScheme;
    return Row(
      key: ValueKey(b.id),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Botão direito na pega: copiar ou eliminar o bloco.
        GestureDetector(
          onSecondaryTapDown: (d) => _blockMenu(b, d.globalPosition),
          child: ReorderableDragStartListener(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(top: 10, right: 4),
              child: Icon(
                Icons.drag_indicator,
                size: 18,
                color: scheme.outlineVariant,
              ),
            ),
          ),
        ),
        Expanded(child: _blockBody(context, b)),
        PopupMenuButton<String>(
          tooltip: 'Bloco',
          iconSize: 18,
          icon: Icon(Icons.more_horiz, color: scheme.outline),
          onSelected: (v) {
            if (v == 'delete') {
              _remove(b);
            } else if (v == 'copy') {
              _copyBlock(b);
            } else if (v.startsWith('add:')) {
              _add(v.substring(4), at: _blocks.indexOf(b) + 1);
            } else {
              b.type = v;
              _structureChanged();
            }
          },
          itemBuilder: (context) => [
            for (final t in _blockTypes.entries)
              if (t.key != b.type && t.key != 'table' && b.type != 'table')
                PopupMenuItem(
                  value: t.key,
                  child: Text('Transformar em ${t.value.toLowerCase()}'),
                ),
            const PopupMenuItem(
              value: 'add:text',
              child: Text('Novo bloco por baixo'),
            ),
            const PopupMenuItem(value: 'copy', child: Text('Copiar bloco')),
            PopupMenuItem(
              value: 'delete',
              child: Text('Eliminar', style: TextStyle(color: scheme.error)),
            ),
          ],
        ),
      ],
    );
  }

  /// Campo de texto de um bloco. Com [block], aplica-lhe a formatação
  /// (negrito, itálico, alinhamento) e, ao ganhar o cursor, passa a ser o
  /// alvo da barra de formatação.
  Widget _field(
    TextEditingController c, {
    TextStyle? style,
    String hint = 'Escreve aqui…',
    _Block? block,
  }) {
    final st = block?.style ?? const <String, dynamic>{};
    final field = TextField(
      controller: c,
      maxLines: null,
      inputFormatters: block == null ? null : const [_BulletFormatter()],
      style: _styled(style, st),
      textAlign: _alignOf(st),
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration.collapsed(hintText: hint).copyWith(
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        isDense: true,
      ),
    );
    if (block == null) return field;
    return Focus(
      onFocusChange: (has) {
        if (has) setState(() => _target = (block: block, r: null, c: null));
      },
      child: field,
    );
  }

  Widget _blockBody(BuildContext context, _Block b) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    switch (b.type) {
      case 'h1':
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _field(
            b.text,
            block: b,
            hint: 'Título',
            style: theme.textTheme.headlineSmall!.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      case 'h2':
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: _field(
            b.text,
            block: b,
            hint: 'Subtítulo',
            style: theme.textTheme.titleLarge!.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      case 'todo':
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: b.checked,
              visualDensity: VisualDensity.compact,
              onChanged: (v) {
                b.checked = v ?? false;
                _structureChanged();
              },
            ),
            Expanded(
              child: _field(
                b.text,
                block: b,
                hint: 'Tarefa',
                style: b.checked
                    ? TextStyle(
                        decoration: TextDecoration.lineThrough,
                        color: scheme.outline,
                      )
                    : null,
              ),
            ),
          ],
        );
      case 'link':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Abrir',
                icon: Icon(Icons.open_in_new, color: scheme.primary),
                onPressed: () {
                  var u = b.url.text.trim();
                  if (u.isEmpty) return;
                  if (!u.contains('://')) u = 'https://$u';
                  launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
                },
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _field(
                      b.text,
                      block: b,
                      hint: 'Nome do link',
                      style: TextStyle(
                        color: scheme.primary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                    _field(
                      b.url,
                      hint: 'https://…',
                      style: TextStyle(fontSize: 12, color: scheme.outline),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case 'table':
        return _table(context, b);
      default:
        return _field(b.text, block: b);
    }
  }

  Widget _table(BuildContext context, _Block b) {
    final scheme = Theme.of(context).colorScheme;
    TextEditingController cell() =>
        TextEditingController()..addListener(_changed);

    void insertRow(int at) {
      b.cells.insert(at, [for (var i = 0; i < b.columns; i++) cell()]);
      b.cellStyles.insert(at, [for (var i = 0; i < b.columns; i++) {}]);
      b.spans.insert(at, [for (var i = 0; i < b.columns; i++) 1]);
      _structureChanged();
    }

    void deleteRow(int r) {
      if (b.cells.length <= 1) return;
      for (final c in b.cells.removeAt(r)) {
        c.dispose();
      }
      b.cellStyles.removeAt(r);
      b.spans.removeAt(r);
      _target = null;
      _structureChanged();
    }

    void insertColumn(int at) {
      for (var r = 0; r < b.cells.length; r++) {
        // Uma junção que atravesse o sítio da coluna nova é desfeita.
        if (at < b.columns && b.spans[r][at] == 0) b.unmergeAt(r, at);
        b.cells[r].insert(at, cell());
        b.cellStyles[r].insert(at, {});
        b.spans[r].insert(at, 1);
      }
      b.widths.insert(at, _Block.defaultWidth);
      _structureChanged();
    }

    void deleteColumn(int col) {
      if (b.columns <= 1) return;
      for (var r = 0; r < b.cells.length; r++) {
        if (b.spans[r][col] != 1) b.unmergeAt(r, col);
        b.cells[r].removeAt(col).dispose();
        b.cellStyles[r].removeAt(col);
        b.spans[r].removeAt(col);
      }
      b.widths.removeAt(col);
      _target = null;
      _structureChanged();
    }

    /// Botão direito numa célula: inserir, eliminar, juntar ou separar.
    Future<void> cellMenu(int r, int col, Offset at) async {
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      final span = b.spans[r][col];
      final choice = await showMenu<String>(
        context: context,
        position: RelativeRect.fromRect(
          at & const Size(1, 1),
          Offset.zero & overlay.size,
        ),
        items: [
          const PopupMenuItem(
            value: 'row-above',
            child: Text('Inserir linha acima'),
          ),
          const PopupMenuItem(
            value: 'row-below',
            child: Text('Inserir linha abaixo'),
          ),
          const PopupMenuItem(
            value: 'row-delete',
            child: Text('Eliminar linha'),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'col-left',
            child: Text('Inserir coluna à esquerda'),
          ),
          const PopupMenuItem(
            value: 'col-right',
            child: Text('Inserir coluna à direita'),
          ),
          const PopupMenuItem(
            value: 'col-delete',
            child: Text('Eliminar coluna'),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: 'merge',
            enabled: col + span < b.columns,
            child: const Text('Juntar com a célula à direita'),
          ),
          PopupMenuItem(
            value: 'split',
            enabled: span > 1,
            child: const Text('Separar células'),
          ),
        ],
      );
      switch (choice) {
        case 'row-above':
          insertRow(r);
        case 'row-below':
          insertRow(r + 1);
        case 'row-delete':
          deleteRow(r);
        case 'col-left':
          insertColumn(col);
        case 'col-right':
          insertColumn(col + span);
        case 'col-delete':
          deleteColumn(col);
        case 'merge':
          _mergeRight(b, r, col);
        case 'split':
          _split(b, r, col);
      }
    }

    /// Escolher que linha ou coluna eliminar (útil no telemóvel).
    Future<void> deleteDialog() async {
      String label(String text, String fallback) =>
          text.trim().isEmpty ? fallback : text.trim();
      final choice = await showDialog<(bool, int)>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: const Text('Eliminar'),
          children: [
            for (var r = 0; r < b.cells.length; r++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, (true, r)),
                child: Text(
                  'Linha ${r + 1}: ${label(b.cells[r].first.text, '(vazia)')}',
                ),
              ),
            const Divider(),
            for (var c = 0; c < b.columns; c++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, (false, c)),
                child: Text(
                  'Coluna ${c + 1}: ${label(b.cells.first[c].text, '(sem título)')}',
                ),
              ),
          ],
        ),
      );
      if (choice == null) return;
      choice.$1 ? deleteRow(choice.$2) : deleteColumn(choice.$2);
    }

    Widget cellBox(int r, int col) {
      final span = b.spans[r][col];
      var width = 0.0;
      for (var k = col; k < col + span; k++) {
        width += b.widths[k];
      }
      final last = col + span >= b.columns;
      final st = b.cellStyles[r][col];
      final selected =
          _target?.block == b && _target?.r == r && _target?.c == col;
      return Container(
        width: width,
        decoration: BoxDecoration(
          // A primeira linha é o cabeçalho.
          color: selected
              ? scheme.primary.withValues(alpha: 0.08)
              : r == 0
              ? scheme.surfaceContainerHigh
              : null,
          border: Border(
            right: last
                ? BorderSide.none
                : BorderSide(color: scheme.outlineVariant),
            bottom: r == b.cells.length - 1
                ? BorderSide.none
                : BorderSide(color: scheme.outlineVariant),
          ),
        ),
        child: Stack(
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (e.kind == PointerDeviceKind.mouse &&
                    e.buttons & kSecondaryMouseButton != 0) {
                  cellMenu(r, col, e.position);
                }
              },
              child: Focus(
                onFocusChange: (has) {
                  if (has) {
                    setState(() => _target = (block: b, r: r, c: col));
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: TextField(
                    controller: b.cells[r][col],
                    maxLines: null,
                    inputFormatters: const [_BulletFormatter()],
                    // O botão direito abre o menu da tabela.
                    contextMenuBuilder: null,
                    textAlign: _alignOf(st),
                    style: _styled(
                      TextStyle(
                        fontWeight: r == 0 ? FontWeight.w600 : FontWeight.w400,
                      ),
                      st,
                    ),
                    decoration: const InputDecoration.collapsed(hintText: '')
                        .copyWith(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          isDense: true,
                        ),
                  ),
                ),
              ),
            ),
            // Arrastar a borda direita muda a largura da (última) coluna.
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: 10,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) => setState(() {
                    final k = col + span - 1;
                    b.widths[k] = (b.widths[k] + d.delta.dx).clamp(60.0, 800.0);
                  }),
                  onHorizontalDragEnd: (_) => _changed(),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var r = 0; r < b.cells.length; r++)
                    IntrinsicHeight(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var col = 0; col < b.columns; col++)
                            if (b.spans[r][col] > 0) cellBox(r, col),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => insertRow(b.cells.length),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Linha'),
              ),
              TextButton.icon(
                onPressed: () => insertColumn(b.columns),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Coluna'),
              ),
              TextButton.icon(
                onPressed: deleteDialog,
                icon: const Icon(Icons.remove, size: 16),
                label: const Text('Eliminar linha ou coluna…'),
              ),
              Text(
                '  Botão direito numa célula para mais opções · arrasta a '
                'borda de uma coluna para mudar a largura',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Aplica negrito / itálico de [st] ao estilo [base].
TextStyle _styled(TextStyle? base, Map<String, dynamic> st) {
  final b = base ?? const TextStyle();
  return b.copyWith(
    fontWeight: st['b'] == true ? FontWeight.w700 : b.fontWeight,
    fontStyle: st['i'] == true ? FontStyle.italic : b.fontStyle,
  );
}

TextAlign _alignOf(Map<String, dynamic> st) => switch (st['a']) {
  'center' => TextAlign.center,
  'right' => TextAlign.right,
  _ => TextAlign.left,
};

/// Marcador de lista no início de uma linha.
const _bullet = '• ';

/// O texto todo é uma lista (todas as linhas com texto têm marcador)?
bool _isList(String text) {
  final lines = text.split('\n').where((l) => l.trim().isNotEmpty);
  return lines.isNotEmpty && lines.every((l) => l.startsWith(_bullet));
}

/// Numa lista, Enter começa a linha seguinte com marcador; Enter numa
/// linha vazia com marcador termina a lista.
class _BulletFormatter extends TextInputFormatter {
  const _BulletFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final pos = newValue.selection.baseOffset;
    if (newValue.text.length != oldValue.text.length + 1 ||
        pos <= 0 ||
        newValue.text[pos - 1] != '\n') {
      return newValue;
    }
    final before = newValue.text.substring(0, pos - 1);
    final lineStart = before.lastIndexOf('\n') + 1;
    final line = before.substring(lineStart);
    if (!line.startsWith(_bullet)) return newValue;
    if (line.trim() == _bullet.trim()) {
      // Marcador sem texto: sai da lista.
      final text =
          newValue.text.substring(0, lineStart) + newValue.text.substring(pos);
      return TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: lineStart),
      );
    }
    final text =
        newValue.text.substring(0, pos) +
        _bullet +
        newValue.text.substring(pos);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: pos + _bullet.length),
    );
  }
}
