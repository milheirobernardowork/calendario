// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'body.dart';
import 'common.dart';

/// Colunas da tabela de produtos: título e como se ordena.
enum _Col {
  name('Produto'),
  ratio('kcal/prot.'),
  kcal('kcal'),
  protein('Proteína'),
  carbs('Hidratos'),
  fat('Gordura'),
  price('Preço');

  const _Col(this.label);
  final String label;

  Comparable<Object>? key(Food f) => switch (this) {
    name => normalizeText(f.name),
    ratio => f.ratio,
    kcal => f.kcal,
    protein => f.protein,
    carbs => f.carbs,
    fat => f.fat,
    price => _priceValue(f.price),
  };
}

/// "0.45€" → 0.45; "« 1€" → 1.
double? _priceValue(String p) {
  final m = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(p);
  return m == null ? null : double.tryParse(m[1]!.replaceAll(',', '.'));
}

/// Cor da relação kcal/proteína: verde é boa fonte de proteína.
Color? _ratioColor(double? r) {
  if (r == null) return null;
  if (r <= 8) return const Color(0xFF2E9E6B);
  if (r <= 15) return const Color(0xFFE0A000);
  return const Color(0xFFE0201B);
}

/// Lista de produtos com a informação nutricional, por grupo.
class FoodList extends StatefulWidget {
  const FoodList({super.key, required this.store});

  final Store store;

  @override
  State<FoodList> createState() => _FoodListState();
}

class _FoodListState extends State<FoodList> {
  _Col _sort = _Col.name;

  /// Grupo escolhido nos botões (`null` = todos).
  String? _group;
  bool _asc = true;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _delete(BuildContext context, Food f) {
    widget.store.deleteFood(f);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('"${f.name}" eliminado.'),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () => widget.store.restoreFood(f),
          ),
        ),
      );
  }

  /// No telemóvel: cartões por grupo, deslizar para eliminar.
  Widget _phoneList(
    BuildContext context,
    List<String> names,
    Map<String, List<Food>> groups,
    String Function(double?) n,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Ordenar por', style: TextStyle(color: scheme.outline)),
            const SizedBox(width: 8),
            DropdownButton<_Col>(
              value: _sort,
              underline: const SizedBox(),
              items: [
                for (final c in _Col.values)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (c) => c == null ? null : _sortBy(c),
            ),
            IconButton(
              tooltip: _asc ? 'Crescente' : 'Decrescente',
              icon: Icon(_asc ? Icons.arrow_upward : Icons.arrow_downward),
              onPressed: () => setState(() => _asc = !_asc),
            ),
          ],
        ),
        for (final g in names) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(
              g.isEmpty ? 'SEM GRUPO' : g.toUpperCase(),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
          for (final f in groups[g]!)
            Dismissible(
              key: ValueKey(f.id),
              direction: DismissDirection.endToStart,
              background: const SwipeDeleteBackground(),
              onDismissed: (_) => _delete(context, f),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(f.name),
                subtitle: Text(
                  [
                    if (f.kcal != null) '${n(f.kcal)} kcal',
                    if (f.protein != null) 'P ${n(f.protein)} g',
                    if (f.carbs != null) 'H ${n(f.carbs)} g',
                    if (f.fat != null) 'G ${n(f.fat)} g',
                    if (f.price.isNotEmpty) f.price,
                  ].join(' · '),
                ),
                trailing: f.ratio == null
                    ? null
                    : Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _ratioColor(f.ratio)!.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          fmtNum(f.ratio!, 1),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _ratioColor(f.ratio),
                          ),
                        ),
                      ),
                onTap: () => editFood(context, widget.store, food: f),
              ),
            ),
        ],
      ],
    );
  }

  void _sortBy(_Col c) => setState(() {
    if (_sort == c) {
      _asc = !_asc;
    } else {
      _sort = c;
      // Proteína: do que tem mais para o que tem menos.
      _asc = c != _Col.protein;
    }
  });

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final scheme = Theme.of(context).colorScheme;
    final q = normalizeText(_search.text);
    final foods = [
      for (final f in store.foods)
        if (q.isEmpty ||
            normalizeText(f.name).contains(q) ||
            normalizeText(f.category).contains(q))
          f,
    ];
    // Por grupo; dentro de cada grupo, pela coluna escolhida (os vazios
    // ficam no fim).
    final groups = <String, List<Food>>{};
    for (final f in foods) {
      (groups[f.category.trim()] ??= []).add(f);
    }
    for (final list in groups.values) {
      list.sort((a, b) {
        final ka = _sort.key(a), kb = _sort.key(b);
        if (ka == null && kb == null) return 0;
        if (ka == null) return 1;
        if (kb == null) return -1;
        final c = ka.compareTo(kb);
        return _asc ? c : -c;
      });
    }
    int byName(String a, String b) {
      if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
      return normalizeText(a).compareTo(normalizeText(b));
    }

    // Botões dos grupos (todos os que existem, mesmo sem resultados da
    // pesquisa).
    final allGroups = {for (final f in store.foods) f.category.trim()}.toList()
      ..sort(byName);
    if (_group != null && !allGroups.contains(_group)) _group = null;
    final names = [
      for (final g in groups.keys.toList()..sort(byName))
        if (_group == null || g == _group) g,
    ];
    final groupButtons = allGroups.length < 2
        ? const SizedBox()
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text('Todos (${store.foods.length})'),
                  selected: _group == null,
                  onSelected: (_) => setState(() => _group = null),
                ),
                for (final g in allGroups)
                  ChoiceChip(
                    label: Text(
                      '${g.isEmpty ? 'Sem grupo' : g} '
                      '(${store.foods.where((f) => f.category.trim() == g).length})',
                    ),
                    selected: _group == g,
                    onSelected: (_) =>
                        setState(() => _group = _group == g ? null : g),
                  ),
              ],
            ),
          );

    String n(double? v) => v == null
        ? ''
        : fmtNum(v, v == v.roundToDouble() ? 0 : (v * 10 % 1 == 0 ? 1 : 2));
    Widget cell(
      String s, {
      Color? color,
      bool bold = false,
      double size = 13,
      bool right = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Text(
        s,
        textAlign: right ? TextAlign.right : null,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w700 : null,
        ),
      ),
    );

    Widget header(_Col c) => InkWell(
      onTap: () => _sortBy(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              c.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _sort == c ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            if (_sort == c)
              Icon(
                _asc ? Icons.arrow_upward : Icons.arrow_downward,
                size: 14,
                color: scheme.primary,
              ),
          ],
        ),
      ),
    );

    final rows = <TableRow>[
      TableRow(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        children: [for (final c in _Col.values) header(c), const SizedBox()],
      ),
    ];
    for (final g in names) {
      rows.add(
        TableRow(
          children: [
            cell(
              g.isEmpty ? 'SEM GRUPO' : g.toUpperCase(),
              bold: true,
              size: 15,
            ),
            for (var i = 1; i <= _Col.values.length; i++) const SizedBox(),
          ],
        ),
      );
      for (final f in groups[g]!) {
        void edit() => editFood(context, store, food: f);
        Widget tap(Widget w) => InkWell(onTap: edit, child: w);
        final r = f.ratio;
        rows.add(
          TableRow(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: scheme.outlineVariant.withOpacity(0.4)),
              ),
            ),
            children: [
              tap(cell(f.name)),
              tap(
                cell(
                  r == null ? '–' : fmtNum(r, 1),
                  color: _ratioColor(r),
                  bold: r != null,
                ),
              ),
              tap(cell(n(f.kcal))),
              tap(cell(n(f.protein))),
              tap(cell(n(f.carbs))),
              tap(cell(n(f.fat))),
              tap(cell(f.price)),
              IconButton(
                tooltip: 'Eliminar',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(context, f),
              ),
            ],
          ),
        );
      }
    }

    return Panel(
      title: 'Produtos',
      // No telemóvel há o botão "+ Produto" em baixo.
      trailing: MediaQuery.sizeOf(context).width < 600
          ? null
          : FilledButton.tonalIcon(
              icon: const Icon(Icons.add),
              label: const Text('Produto'),
              onPressed: () => editFood(context, store),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: SizedBox(
                  width: 260,
                  child: TextField(
                    controller: _search,
                    decoration: const InputDecoration(
                      hintText: 'Procurar produto…',
                      prefixIcon: Icon(Icons.search, size: 20),
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 600) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Valores por unidade ou por 100 g/ml (como no nome). '
                    'kcal/prot. = calorias por grama de proteína: '
                    'quanto mais baixo, melhor.',
                    style: TextStyle(fontSize: 11, color: scheme.outline),
                  ),
                ),
              ],
            ],
          ),
          groupButtons,
          const SizedBox(height: 8),
          if (store.foods.isNotEmpty && MediaQuery.sizeOf(context).width < 600)
            _phoneList(context, names, groups, n)
          else if (store.foods.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Ainda não há produtos.',
                style: TextStyle(color: scheme.outline),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: rows,
              ),
            ),
        ],
      ),
    );
  }
}

/// Janela para criar ou editar um produto.
Future<void> editFood(BuildContext context, Store store, {Food? food}) async {
  String n(double? v) =>
      v == null ? '' : fmtNum(v, v == v.roundToDouble() ? 0 : 2);
  // Sem dispose: a janela ainda os usa enquanto se fecha.
  final name = TextEditingController(text: food?.name ?? '');
  final group = TextEditingController(text: food?.category ?? '');
  final kcal = TextEditingController(text: n(food?.kcal));
  final protein = TextEditingController(text: n(food?.protein));
  final carbs = TextEditingController(text: n(food?.carbs));
  final fat = TextEditingController(text: n(food?.fat));
  final price = TextEditingController(text: food?.price ?? '');
  final groups = {
    for (final f in store.foods)
      if (f.category.trim().isNotEmpty) f.category.trim(),
  }.toList()..sort();

  Widget numField(
    TextEditingController c,
    String label,
    String unit,
    VoidCallback changed,
  ) => Expanded(
    child: TextField(
      controller: c,
      textInputAction: TextInputAction.next,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => changed(),
      decoration: InputDecoration(
        labelText: label,
        suffixText: unit,
        errorText: badNum(c.text) ? 'Número inválido' : null,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  bool valid() =>
      name.text.trim().isNotEmpty &&
      ![kcal, protein, carbs, fat].any((c) => badNum(c.text));

  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setInner) {
        final k = parseNum(kcal.text), p = parseNum(protein.text);
        final ratio = k != null && p != null && p > 0 ? k / p : null;
        void changed() => setInner(() {});
        return AlertDialog(
          title: Text(food == null ? 'Novo produto' : 'Editar produto'),
          content: SizedBox(
            width: dialogWidth(dialog, 460),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: name,
                    autofocus: food == null,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => changed(),
                    decoration: const InputDecoration(
                      labelText: 'Produto',
                      hintText: 'Ex.: ALDI High Protein Bar (60g)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: group,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => changed(),
                    decoration: const InputDecoration(
                      labelText: 'Grupo',
                      hintText: 'Ex.: Barras proteína',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  if (groups.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final g in groups)
                          ChoiceChip(
                            label: Text(g),
                            visualDensity: VisualDensity.compact,
                            selected: group.text.trim() == g,
                            onSelected: (_) => setInner(() => group.text = g),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      numField(kcal, 'Calorias', 'kcal', changed),
                      const SizedBox(width: 8),
                      numField(protein, 'Proteína', 'g', changed),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      numField(carbs, 'Hidratos', 'g', changed),
                      const SizedBox(width: 8),
                      numField(fat, 'Gordura', 'g', changed),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: price,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      if (valid()) Navigator.pop(dialog, true);
                    },
                    decoration: const InputDecoration(
                      labelText: 'Preço',
                      hintText: 'Ex.: 1€',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    ratio == null
                        ? 'kcal/proteína: –'
                        : 'kcal/proteína: ${fmtNum(ratio, 1)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _ratioColor(ratio),
                    ),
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
              onPressed: valid() ? () => Navigator.pop(dialog, true) : null,
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    ),
  );
  if (ok == true) {
    final f = food ?? Food(id: newId(), updatedAt: DateTime.now().toUtc());
    f
      ..name = name.text.trim()
      ..category = group.text.trim()
      ..kcal = parseNum(kcal.text)
      ..protein = parseNum(protein.text)
      ..carbs = parseNum(carbs.text)
      ..fat = parseNum(fat.text)
      ..price = price.text.trim();
    store.saveFood(f);
  }
}
