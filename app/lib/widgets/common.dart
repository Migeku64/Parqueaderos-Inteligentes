import 'dart:async';

import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/realtime.dart';
import '../core/session.dart';
import '../core/theme.dart';

/// Aviso para recargar los datos de todas las pantallas abiertas (F5 o Ctrl+R).
final refreshAll = ValueNotifier<int>(0);

void requestRefresh() => refreshAll.value++;

/// F5 o Ctrl+R en el teclado: recarga los datos de la pantalla, como en un navegador.
/// Se registra una sola vez en main.dart y funciona sin importar qué elemento tenga el foco.
bool refreshKeyHandler(KeyEvent e) {
  if (e is! KeyDownEvent) return false;
  final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
  if (e.logicalKey == LogicalKeyboardKey.f5 || (ctrl && e.logicalKey == LogicalKeyboardKey.keyR)) {
    requestRefresh();
    return true;
  }
  return false;
}

/// Flechas arriba y abajo (y Re Pág / Av Pág) desplazan la pantalla que se está viendo,
/// como la barra de desplazamiento, sin mover la selección del menú de la izquierda.
/// En un campo de texto las flechas siguen moviendo el cursor.
///
/// Funciona en dos partes: [ArrowScrollAction] y [PageScrollAction] reemplazan lo que hacen
/// las flechas cuando algún elemento de la pantalla tiene el foco (se registran en main.dart),
/// y [scrollKeyHandler] cubre el caso en que nada tiene el foco.
bool scrollKeyHandler(KeyEvent e) {
  if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
  // Si algo tiene el foco, la tecla llega a las acciones de abajo; aquí no se hace nada para no repetir
  final focus = FocusManager.instance.primaryFocus;
  if (focus != null && focus != FocusManager.instance.rootScope) return false;
  final kb = HardwareKeyboard.instance;
  if (kb.isControlPressed || kb.isAltPressed || kb.isMetaPressed || kb.isShiftPressed) return false;
  final key = e.logicalKey;
  final down = key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.pageDown;
  final up = key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.pageUp;
  if (!down && !up) return false;
  final page = key == LogicalKeyboardKey.pageDown || key == LogicalKeyboardKey.pageUp;
  return scrollVisible(down ? 1.0 : -1.0, page: page);
}

/// Flecha arriba o abajo: desplaza la pantalla visible. Si no hay nada que desplazar (por ejemplo,
/// en un menú corto), hace lo normal: pasar al elemento de arriba o de abajo.
class ArrowScrollAction extends DirectionalFocusAction {
  @override
  void invoke(DirectionalFocusIntent intent) {
    final vertical = intent.direction == TraversalDirection.up || intent.direction == TraversalDirection.down;
    final focused = FocusManager.instance.primaryFocus?.context;
    final inText = focused != null && focused.findAncestorStateOfType<EditableTextState>() != null;
    if (vertical && !inText && scrollVisible(intent.direction == TraversalDirection.down ? 1.0 : -1.0)) return;
    super.invoke(intent);
  }
}

/// Re Pág / Av Pág: bajan o suben una pantalla completa de la lista visible.
class PageScrollAction extends Action<ScrollIntent> {
  @override
  void invoke(ScrollIntent intent) {
    if (intent.direction == AxisDirection.down) {
      scrollVisible(1.0, page: intent.type == ScrollIncrementType.page);
    } else if (intent.direction == AxisDirection.up) {
      scrollVisible(-1.0, page: intent.type == ScrollIncrementType.page);
    }
  }
}

/// Desplaza la lista visible hacia abajo (1) o hacia arriba (-1). Devuelve false si no hay ninguna.
bool scrollVisible(double sign, {bool page = false}) {
  final target = _visibleScrollable();
  if (target == null) return false;
  final pos = target.position;
  final step = page ? pos.viewportDimension * 0.85 : 80.0;
  final to = (pos.pixels + sign * step).clamp(pos.minScrollExtent, pos.maxScrollExtent).toDouble();
  if (to != pos.pixels) {
    pos.animateTo(to, duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
  }
  return true;
}

/// La lista vertical más grande que se ve en pantalla (no una tapada por otra ventana o un diálogo).
ScrollableState? _visibleScrollable() {
  final root = WidgetsBinding.instance.rootElement;
  if (root == null) return null;
  ScrollableState? best;
  var bestArea = 0.0;
  void visit(Element el) {
    if (el is StatefulElement && el.state is ScrollableState) {
      final s = el.state as ScrollableState;
      final pos = s.position;
      final box = el.findRenderObject();
      if (pos.hasContentDimensions &&
          pos.axis == Axis.vertical &&
          pos.maxScrollExtent > pos.minScrollExtent &&
          box is RenderBox &&
          box.attached &&
          box.hasSize) {
        final area = box.size.width * box.size.height;
        if (area > bestArea && _isOnTop(box)) {
          best = s;
          bestArea = area;
        }
      }
    }
    el.visitChildren(visit);
  }

  root.visitChildren(visit);
  return best;
}

/// Si el centro de la lista se puede tocar, es la que está a la vista.
bool _isOnTop(RenderBox box) {
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view == null) return false;
  final center = box.localToGlobal(box.size.center(Offset.zero));
  final result = HitTestResult();
  WidgetsBinding.instance.hitTestInView(result, center, view.viewId);
  return result.path.any((entry) => identical(entry.target, box));
}

/// Carga datos de la API y muestra cargando / error / contenido.
/// Se recarga automáticamente cuando llega alguno de los eventos [reloadOn] por WebSocket
/// y cuando se presiona F5 o Ctrl+R.
class Loader<T> extends StatefulWidget {
  const Loader({
    super.key,
    required this.load,
    required this.builder,
    this.reloadOn = const {},
  });

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final Set<String> reloadOn;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  StreamSubscription<RtEvent>? _sub;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _reload();
    refreshAll.addListener(_reload);
    if (widget.reloadOn.isNotEmpty) {
      _sub = session.realtime.events.listen((e) {
        if (widget.reloadOn.contains(e.event)) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 300), _reload);
        }
      });
    }
  }

  @override
  void dispose() {
    refreshAll.removeListener(_reload);
    _sub?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    setState(() => _loading = _data == null);
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
      return ErrorView(message: _error.toString(), onRetry: _reload);
    }
    return widget.builder(context, _data as T, _reload);
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: AppColors.grey),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
            ],
          ],
        ),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.message, this.icon = Icons.inbox_outlined});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.grey),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}

/// Encabezado de cada pantalla (título + acciones), consistente en todas las plataformas.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(subtitle!, style: const TextStyle(color: AppColors.muted)),
          ),
      ],
    );
    // En el celular los botones van debajo del título para que no se amontonen
    final narrow = MediaQuery.of(context).size.width < 600;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: narrow && actions.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                texts,
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            )
          : Row(children: [Expanded(child: texts), ...actions]),
    );
  }
}

class StatCard extends StatefulWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color = AppColors.blue,
    this.footnote,
    this.onTap,
    this.tooltip,
    this.compact = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? footnote;

  /// Si se indica, la tarjeta se puede tocar (por ejemplo, para abrir el mapa)
  final VoidCallback? onTap;
  final String? tooltip;

  /// Versión para celular: ícono arriba y textos debajo
  final bool compact;

  @override
  State<StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<StatCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final active = _hover && w.onTap != null;
    const duration = Duration(milliseconds: 180);
    final radius = BorderRadius.circular(AppRadius.card);

    Widget card = AnimatedScale(
      scale: active ? 1.03 : 1,
      duration: duration,
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOut,
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: radius,
          border: Border.all(color: active ? w.color : Colors.transparent, width: 2),
          boxShadow: active
              ? [BoxShadow(color: w.color.withAlpha(70), blurRadius: 16, offset: const Offset(0, 6))]
              : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: w.onTap,
            onHover: w.onTap == null ? null : (h) => setState(() => _hover = h),
            hoverColor: Colors.transparent,
            splashColor: w.color.withAlpha(40),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: w.compact
                  ? _compact(w)
                  : Row(
                children: [
                  AnimatedContainer(
                    duration: duration,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: w.color.withAlpha(active ? 60 : 30), shape: BoxShape.circle),
                    child: Icon(w.icon, color: w.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    // FittedBox reduce el texto si la tarjeta es pequeña, así nunca se desborda
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(w.value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                          Text(w.label, style: const TextStyle(color: AppColors.muted)),
                          if (w.footnote != null)
                            Text(w.footnote!, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        ],
                      ),
                    ),
                  ),
                  if (w.onTap != null)
                    AnimatedSlide(
                      offset: active ? const Offset(0.2, 0) : Offset.zero,
                      duration: duration,
                      child: Icon(Icons.chevron_right, color: active ? w.color : AppColors.muted),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (w.tooltip != null) {
      card = Tooltip(message: w.tooltip!, waitDuration: const Duration(milliseconds: 500), child: card);
    }
    return card;
  }

  /// Versión para celular: ícono arriba y número, nombre y detalle debajo, siempre del mismo tamaño.
  Widget _compact(StatCard w) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(color: w.color.withAlpha(30), shape: BoxShape.circle),
              child: Icon(w.icon, color: w.color, size: 22),
            ),
            const Spacer(),
            if (w.onTap != null) const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(w.value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 2),
        Text(w.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
        if (w.footnote != null)
          Text(w.footnote!,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ],
    );
  }
}

/// Tarjeta blanca de sección.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, required this.child, this.trailing, this.padding = 16, this.onTap});

  final String? title;
  final Widget child;
  final Widget? trailing;
  final double padding;

  /// Si se indica, toda la tarjeta se puede tocar (por ejemplo, para abrir la sección relacionada)
  /// y muestra una flecha junto al título.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(title!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                    if (trailing != null) trailing!,
                    if (trailing == null && onTap != null) const Icon(Icons.chevron_right, color: AppColors.muted),
                  ],
                ),
              ),
            child,
          ],
        ),
    );
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      clipBehavior: onTap == null ? Clip.none : Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = AppColors.blue, this.soft});

  final String text;
  final Color color;
  final Color? soft;

  @override
  Widget build(BuildContext context) {
    // En modo oscuro el azul institucional casi no se ve sobre el fondo: se usa el azul claro
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = dark && color == AppColors.blue ? DarkColors.primary : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: soft ?? c.withAlpha(dark ? 40 : 28),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

/// Placa con estilo de placa colombiana (fondo amarillo).
class PlateBadge extends StatelessWidget {
  const PlateBadge(this.plate, {super.key, this.big = false});

  final String plate;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final p = plate.length == 6 ? '${plate.substring(0, 3)} ${plate.substring(3)}' : plate;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: big ? 18 : 8, vertical: big ? 8 : 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFFD43B),
        borderRadius: BorderRadius.circular(big ? 14 : 8),
        border: Border.all(color: Colors.black87, width: big ? 2 : 1),
      ),
      child: Text(
        p,
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: big ? 28 : 13,
          letterSpacing: big ? 3 : 1,
          color: Colors.black,
        ),
      ),
    );
  }
}

InputDecoration inputDeco(String label, {IconData? icon, String? hint, String? helper}) => InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      prefixIcon: icon == null ? null : Icon(icon),
      // bordes ovalados, relleno y colores vienen del tema (claro u oscuro)
      isDense: true,
    );

/// Selector desplegable con etiqueta (evita APIs que cambian entre versiones de Flutter).
class LabeledDropdown<T> extends StatelessWidget {
  const LabeledDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: inputDeco(label),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: true,
          items: items.entries.map((e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value))).toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.red : null,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.tile)),
    ));
}

/// Ejecuta una acción contra la API mostrando el error (si lo hay) en un SnackBar.
Future<T?> runAction<T>(BuildContext context, Future<T> Function() action, {String? success}) async {
  try {
    final r = await action();
    if (success != null && context.mounted) showSnack(context, success);
    return r;
  } on ApiException catch (e) {
    if (context.mounted) showSnack(context, e.message, error: true);
  } catch (e) {
    if (context.mounted) showSnack(context, e.toString(), error: true);
  }
  return null;
}

Future<bool> confirm(BuildContext context, String title, String message,
    {String ok = 'Aceptar', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.red) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Ancho a partir del cual se usa el diseño de escritorio (Windows / tablets).
bool isWide(BuildContext context) => MediaQuery.of(context).size.width >= 900;

/// Limita el ancho del contenido en pantallas grandes.
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.width = 1100});

  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width), child: child),
    );
  }
}
