// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../settings.dart';

const locale = 'pt_PT';

/// Uma cor por categoria. O índice é o que fica gravado no evento:
/// acrescentar sempre no fim e nunca reaproveitar um índice retirado.
const eventColors = <Color>[
  Color(0xFFF57C00), // 0 Corridas (laranja)
  Color(0xFF2E9E6B), // 1 (retirada: verde)
  Color(0xFF6C4FD1), // 2 BHOUT (roxo da marca)
  Color(0xFF009FE3), // 3 ATEC (azul da marca)
  Color(0xFFF2B600), // 4 Aniversários (dourado)
  Color(0xFF5C6B7A), // 5 Ginásio (cinzento)
  Color(0xFF7CB342), // 6 Bike (verde lima)
  Color(0xFFE53935), // 7 Eventos meus (vermelho)
  Color(0xFF0B8043), // 8 Outros (verde escuro, a predefinida)
  Color(0xFFC9BEF0), // 9 Férias e feriados (lilás)
  Color(0xFFE4007C), // 10 (retirada: fúcsia)
  Color(0xFFFFC400), // 11 (retirada: amarelo)
  Color(0xFF7B1E3A), // 12 Nena (bordeaux)
  Color(0xFF00796B), // 13 UNIPS / IPS (turquesa escuro)
  Color(0xFF0B2E6F), // 14 PhD / FCT NOVA (azul-marinho)
];

/// Nome da categoria de cada cor (aparece ao escolher a cor).
const eventColorNames = [
  'Corridas',
  'Verde',
  'BHOUT',
  'ATEC',
  'Aniversários',
  'Ginásio',
  'Bike',
  'Eventos meus (jantares, consultas)',
  'Outros',
  'Férias e feriados',
  'Fúcsia',
  'Amarelo',
  '❤️ Nena',
  'UNIPS / IPS',
  'PhD / FCT NOVA',
];

/// Grupos de cores: cada grupo é uma família de cor (trabalho = azuis,
/// desporto = roxos), para se perceber logo a que parte da vida pertence.
const colorGroups = [
  ('Pessoal', [8, 7, 12, 4, 9]),
  ('Trabalho', [3, 13, 14]),
  ('Desporto', [2, 0, 5, 6]),
];

/// Cor de um evento novo (nas Definições; por omissão "Outros").
int get defaultEventColor {
  final c = AppSettings.instance.defaultColor;
  return pickableColors.contains(c) ? c : 8;
}

/// Índices das cores que aparecem para escolher, por grupo.
final pickableColors = [for (final (_, colors) in colorGroups) ...colors];

Color eventColor(int i) => eventColors[i.clamp(0, eventColors.length - 1)];

const priorityNames = ['Nenhuma', 'Baixa', 'Média', 'Alta'];

Color? priorityColor(int p) => switch (p) {
  3 => const Color(0xFFE0201B),
  2 => const Color(0xFFE0703A),
  1 => const Color(0xFF3F6FD9),
  _ => null,
};

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String fmtTime(DateTime d) => DateFormat.Hm(locale).format(d);
String fmtDate(DateTime d) =>
    _cap(DateFormat('EEE, d MMM y', locale).format(d));
String fmtDateShort(DateTime d) => DateFormat('d MMM', locale).format(d);
String fmtMonth(DateTime d) =>
    _cap(DateFormat("MMMM 'de' y", locale).format(d));
String fmtWeekday(DateTime d) =>
    DateFormat.E(locale).format(d).substring(0, 3).toLowerCase();

/// "Criado a 01/12/2026 às 14:32" (hora local).
String fmtCreated(DateTime when, {bool feminine = false}) {
  final d = when.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${feminine ? 'Criada' : 'Criado'} a ${two(d.day)}/${two(d.month)}/'
      '${d.year} às ${two(d.hour)}:${two(d.minute)}';
}

String fmtDayLong(DateTime d) =>
    _cap(DateFormat("EEEE, d 'de' MMMM", locale).format(d));

/// Botões grandes, usados ao mexer em eventos.
final bigButton = ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(104, 52)),
  textStyle: const WidgetStatePropertyAll(
    TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
  ),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22)),
);

/// Cor de texto legível sobre [background].
Color onColor(Color background) => background.computeLuminance() > 0.45
    ? const Color(0xFF1B2230)
    : Colors.white;

/// Escala da letra dos eventos no calendário: segue o tamanho de letra do
/// sistema (até 30% maior, para caber no bloco) e a escolha das Definições.
TextScaler eventTextScaler(BuildContext context) {
  final system = MediaQuery.textScalerOf(context).scale(10) / 10;
  final f = system.clamp(1.0, 1.3) * AppSettings.instance.eventText;
  return TextScaler.linear(f);
}

/// Bloco de um evento dentro de um dia (grelha do mês e painel da semana).
class EventChipBox extends StatelessWidget {
  const EventChipBox({
    super.key,
    required this.event,
    required this.day,
    required this.compact,
    this.highlight = false,
    this.lines = 1,
  });

  /// Altura ocupada por cada bloco (24 + margens).
  static const extent = 26.0;

  /// Linhas do nome (2 quando sobra espaço no dia).
  final int lines;

  /// Altura de um bloco com o nome em duas linhas: só o que o texto precisa,
  /// com as mesmas margens de um bloco normal.
  static double twoLineHeight(BuildContext context, bool compact) {
    final font = eventTextScaler(context).scale(compact ? 9 : 12);
    final h = (font * 1.1 * 2 + 5).ceilToDouble();
    return h < 24 ? 24 : h;
  }

  static String _label(Event event, DateTime day, bool compact) =>
      !compact && !event.allDay && event.startsOn(day)
      ? '${fmtTime(event.start)} ${event.title}'
      : event.title;

  static TextStyle _style(Color color, bool compact, bool highlight) =>
      TextStyle(
        // No telemóvel, letra mais pequena para caber mais do nome.
        fontSize: compact ? 9 : 12,
        letterSpacing: compact ? -0.2 : null,
        height: 1.1,
        color: onColor(color),
        decoration: TextDecoration.none,
        fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
      );

  /// O nome cabe numa linha num bloco com [width] de largura?
  static bool fitsOneLine(
    BuildContext context,
    Event event,
    DateTime day, {
    required bool compact,
    required double width,
  }) {
    final room = width - 4 - (compact ? 6 : 12);
    final tp = TextPainter(
      text: TextSpan(
        text: _label(event, day, compact),
        style: _style(Colors.black, compact, false),
      ),
      textScaler: eventTextScaler(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final fits = tp.width <= room;
    tp.dispose();
    return fits;
  }

  final Event event;
  final DateTime day;

  /// Células estreitas: letra menor e sem hora.
  final bool compact;

  /// Realça o evento (o que está a ser editado).
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = eventColor(event.color);
    return Container(
      height: lines > 1 ? twoLineHeight(context, compact) : 24,
      margin: const EdgeInsets.fromLTRB(2, 1, 2, 1),
      foregroundDecoration: highlight
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: scheme.onSurface, width: 2),
            )
          : null,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 6),
      alignment: Alignment.centerLeft,
      child: Text(
        _label(event, day, compact),
        maxLines: lines,
        softWrap: lines > 1,
        overflow: TextOverflow.clip,
        textScaler: eventTextScaler(context),
        style: _style(color, compact, highlight),
      ),
    );
  }
}

/// Centra o conteúdo e limita a largura em ecrãs grandes (Windows).
class Centered extends StatelessWidget {
  const Centered({super.key, required this.child, this.maxWidth = 640});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

Future<bool> confirmDelete(BuildContext context, String what) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Eliminar $what?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Abre um ecrã com uma transição curta (aparece logo ao clicar).
Route<T> fastRoute<T>(WidgetBuilder builder) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 120),
  reverseTransitionDuration: const Duration(milliseconds: 100),
  pageBuilder: (context, _, _) => builder(context),
  transitionsBuilder: (context, animation, _, child) =>
      FadeTransition(opacity: animation, child: child),
);

/// Como [ListenableBuilder], mas não redesenha enquanto a página está
/// escondida (separador não visível, ou por baixo de outro ecrã). Quando
/// volta a aparecer, redesenha uma vez se algo mudou entretanto.
class StoreListener extends StatefulWidget {
  const StoreListener({
    super.key,
    required this.listenable,
    required this.builder,
  });

  final Listenable listenable;
  final WidgetBuilder builder;

  @override
  State<StoreListener> createState() => _StoreListenerState();
}

class _StoreListenerState extends State<StoreListener> {
  bool _stale = false;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(StoreListener old) {
    super.didUpdateWidget(old);
    if (old.listenable != widget.listenable) {
      old.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    if (_visible && _stale) _stale = false; // o build seguinte já atualiza
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (_visible) {
      setState(() {});
    } else {
      _stale = true;
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Pedidos de "novo" (Ctrl+N) para separadores que têm os seus próprios
/// botões (Workspace e Objetivos).
class NewItemRequests extends ChangeNotifier {
  int tab = -1;

  void request(int t) {
    tab = t;
    notifyListeners();
  }
}

final newItemRequests = NewItemRequests();

/// Fundo vermelho com caixote do lixo, ao deslizar um item para o apagar.
class SwipeDeleteBackground extends StatelessWidget {
  const SwipeDeleteBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 20),
      color: scheme.errorContainer,
      child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
    );
  }
}

/// Largura de uma janela: [base] no portátil, mais larga em monitores
/// grandes, e nunca mais do que o ecrã do telemóvel.
double dialogWidth(BuildContext context, double base) {
  final w = MediaQuery.sizeOf(context).width;
  if (w >= 1600) return base * 1.3;
  if (w >= 1200) return base * 1.15;
  return base.clamp(0, w - 48);
}

/// Emojis que se podem pôr no fim do nome de um evento.
const eventEmojis = [
  '❤️',
  '🎉',
  '🍽️',
  '🩺',
  '✈️',
  '🎓',
  '💼',
  '📚',
  '🏃',
  '🥊',
  '💪',
  '🦵',
  '🚴',
  '🏊',
  '⚽',
  '🐴',
  '🎬',
  '🎮',
];

/// Emojis sugeridos primeiro para cada categoria (cor).
const categoryEmojis = {
  0: ['🏃'],
  2: ['🥊'],
  5: ['💪', '🦵', '🏊'],
  6: ['🚴'],
  4: ['🎉'],
  12: ['❤️'],
  7: ['🍽️', '🩺'],
  3: ['💼'],
  13: ['🎓', '📚'],
  14: ['🎓', '📚'],
};

/// O emoji (da lista) com que o nome acaba, se houver.
String? trailingEmoji(String title) {
  final t = title.trimRight();
  for (final e in eventEmojis) {
    if (t.endsWith(e)) return e;
  }
  return null;
}

/// O nome com [emoji] no fim (troca o que lá estiver; `null` tira-o).
String withTrailingEmoji(String title, String? emoji) {
  var t = title.trimRight();
  final old = trailingEmoji(t);
  if (old != null) t = t.substring(0, t.length - old.length).trimRight();
  if (emoji == null) return t;
  return t.isEmpty ? emoji : '$t $emoji';
}
